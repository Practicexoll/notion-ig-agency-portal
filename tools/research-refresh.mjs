#!/usr/bin/env node
// Automatic market-research refresh for the agency portal.
// Runs on GitHub Actions (or anywhere with Node 18+), no AI agent needed.
// Sources: Reddit (OAuth if configured, RSS otherwise), Google News RSS,
// and Brave web search if a key is set (covers public Quora/Facebook pages).
// Writes competitorStudy/sourceFeed/weeklyRanking into Supabase portal_state.
//
// Env: SUPABASE_URL, SUPABASE_SECRET_KEY (or SUPABASE_SERVICE_ROLE_KEY),
//      REDDIT_CLIENT_ID, REDDIT_CLIENT_SECRET (optional),
//      BRAVE_API_KEY (optional)
// Usage: node tools/research-refresh.mjs [--mode daily|weekly] [--dry-run]

const args = process.argv.slice(2);
const MODE = (args[args.indexOf("--mode") + 1] || "daily").toLowerCase();
const DRY = args.includes("--dry-run");
const SUPABASE_URL = (process.env.SUPABASE_URL || "").replace(/\/$/, "");
const SUPABASE_KEY = process.env.SUPABASE_SECRET_KEY || process.env.SUPABASE_SERVICE_ROLE_KEY || "";

const UA = "notion-ig-agency-portal-research/1.0 (agency market research)";
const sleep = ms => new Promise(r => setTimeout(r, ms));
const today = () => new Date().toISOString().slice(0, 10);

async function getJSON(url, opts = {}) {
  const r = await fetch(url, { ...opts, headers: { "User-Agent": UA, ...(opts.headers || {}) } });
  if (!r.ok) throw new Error(`${r.status} ${url}`);
  return r.json();
}
async function getText(url) {
  const r = await fetch(url, { headers: { "User-Agent": UA } });
  if (!r.ok) throw new Error(`${r.status} ${url}`);
  return r.text();
}
const strip = s => String(s || "").replace(/<[^>]+>/g, " ").replace(/&amp;/g, "&")
  .replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/\s+/g, " ").trim();

function parseRSS(xml, source) {
  const items = [];
  for (const m of xml.matchAll(/<entry>([\s\S]*?)<\/entry>/g)) {  // Atom (Reddit)
    const b = m[1];
    const title = strip((b.match(/<title[^>]*>([\s\S]*?)<\/title>/) || [])[1]);
    const link = (b.match(/<link[^>]*href="([^"]+)"/) || [])[1] || "";
    if (!title || !link) continue;
    const updated = (b.match(/<updated>([^<]+)<\/updated>/) || [])[1];
    items.push({ source, question: title, url: link.replace(/&amp;/g, "&"),
      date: updated ? updated.slice(0, 10) : today(), engagement: "",
      summary: strip((b.match(/<content[^>]*>([\s\S]*?)<\/content>/) || [])[1]).slice(0, 220) });
  }
  for (const m of xml.matchAll(/<item>([\s\S]*?)<\/item>/g)) {
    const b = m[1];
    const pick = tag => strip((b.match(new RegExp(`<${tag}[^>]*>([\\s\\S]*?)</${tag}>`)) || [])[1]
      ?.replace(/<!\[CDATA\[|\]\]>/g, ""));
    const title = pick("title"), link = pick("link");
    if (!title || !link) continue;
    const date = pick("pubDate") ? new Date(pick("pubDate")).toISOString().slice(0, 10) : today();
    items.push({ source, question: title, url: link, date, engagement: "", summary: pick("description").slice(0, 220) });
  }
  return items;
}

let redditToken = null;
async function redditSearch(query) {
  const id = process.env.REDDIT_CLIENT_ID, secret = process.env.REDDIT_CLIENT_SECRET;
  if (id && secret) {
    if (!redditToken) {
      const r = await fetch("https://www.reddit.com/api/v1/access_token", {
        method: "POST",
        headers: { "User-Agent": UA, "Content-Type": "application/x-www-form-urlencoded",
          Authorization: "Basic " + Buffer.from(`${id}:${secret}`).toString("base64") },
        body: "grant_type=client_credentials" });
      if (!r.ok) throw new Error("reddit auth " + r.status);
      redditToken = (await r.json()).access_token;
    }
    const data = await getJSON(
      `https://oauth.reddit.com/search?q=${encodeURIComponent(query)}&sort=new&limit=10&t=month`,
      { headers: { Authorization: "Bearer " + redditToken } });
    return (data.data?.children || []).map(({ data: d }) => ({
      source: "Reddit", question: d.title, url: "https://www.reddit.com" + d.permalink,
      date: new Date(d.created_utc * 1000).toISOString().slice(0, 10),
      engagement: `${d.score} upvotes · ${d.num_comments} comments`,
      summary: strip(d.selftext).slice(0, 220), _eng: d.score + d.num_comments * 3 }));
  }
  const xml = await getText(`https://www.reddit.com/search.rss?q=${encodeURIComponent(query)}&sort=new`);
  return parseRSS(xml, "Reddit");
}

async function braveSearch(query) {
  if (!process.env.BRAVE_API_KEY) return [];
  const data = await getJSON(
    `https://api.search.brave.com/res/v1/web/search?q=${encodeURIComponent(query)}&count=8&freshness=pm`,
    { headers: { "X-Subscription-Token": process.env.BRAVE_API_KEY, Accept: "application/json" } });
  return (data.web?.results || []).map(r => {
    const host = new URL(r.url).hostname.replace(/^www\./, "");
    const source = host.includes("quora") ? "Quora" : host.includes("facebook") ? "Facebook"
      : host.includes("reddit") ? "Reddit" : host.includes("instagram") ? "Instagram" : "Web";
    return { source, question: strip(r.title), url: r.url,
      date: (r.page_age || today()).slice(0, 10), engagement: "",
      summary: strip(r.description).slice(0, 220) };
  });
}

async function newsSearch(query) {
  const xml = await getText(
    `https://news.google.com/rss/search?q=${encodeURIComponent(query)}&hl=en&gl=US&ceid=US:en`);
  return parseRSS(xml, "Web");
}

function scoreItem(item, keywords) {
  const ageDays = Math.max(0, (Date.now() - new Date(item.date)) / 864e5);
  const recency = Math.max(0, 35 - ageDays * 2);
  const eng = Math.min(40, Math.log10(1 + (item._eng || 0)) * 14);
  const text = (item.question + " " + item.summary).toLowerCase();
  const rel = Math.min(25, keywords.filter(k => text.includes(k.toLowerCase())).length * 9);
  const questionBonus = /\?|how|why|best|help|recommend/.test(text) ? 8 : 0;
  return Math.round(Math.min(100, recency + eng + rel + questionBonus));
}

async function supabaseState() {
  const rows = await getJSON(`${SUPABASE_URL}/rest/v1/portal_state?id=eq.main&select=data`,
    { headers: { apikey: SUPABASE_KEY, Authorization: "Bearer " + SUPABASE_KEY } });
  if (!rows.length) throw new Error("portal_state row 'main' not found");
  return rows[0].data;
}
async function saveState(state) {
  const r = await fetch(`${SUPABASE_URL}/rest/v1/portal_state?id=eq.main`, {
    method: "PATCH",
    headers: { apikey: SUPABASE_KEY, Authorization: "Bearer " + SUPABASE_KEY,
      "Content-Type": "application/json", Prefer: "return=minimal" },
    body: JSON.stringify({ data: state, updated_at: new Date().toISOString() }) });
  if (!r.ok) throw new Error("save failed " + r.status + " " + await r.text());
}

async function researchClient(state, client) {
  const niche = state.research?.niches?.[client.niche] || {};
  const keywords = niche.research_keywords || [client.niche];
  const queries = [
    `${client.niche} problems questions`,
    ...keywords.slice(0, 3).map(k => `${k} help recommend`),
  ];
  const found = [];
  for (const q of queries) {
    for (const [name, fn] of [["reddit", redditSearch], ["brave", braveSearch], ["news", newsSearch]]) {
      try { found.push(...await fn(q)); }
      catch (e) { console.warn(`  ${client.name} ${name} "${q}": ${e.message}`); }
      await sleep(600);
    }
  }
  if (process.env.BRAVE_API_KEY) {
    for (const site of ["quora.com", "facebook.com"]) {
      try { found.push(...await braveSearch(`site:${site} ${client.niche} question`)); }
      catch (e) { console.warn(`  ${client.name} brave ${site}: ${e.message}`); }
    }
  }
  const seen = new Set((client.sourceFeed || []).map(x => x.url));
  const fresh = [];
  for (const item of found) {
    if (!item.url || seen.has(item.url)) continue;
    seen.add(item.url);
    const { _eng, ...clean } = item;
    fresh.push({ ...clean, score: scoreItem(item, keywords), highlight: false });
  }
  fresh.sort((a, b) => b.score - a.score);
  const added = fresh.slice(0, MODE === "weekly" ? 10 : 5);
  client.sourceFeed = [...added, ...(client.sourceFeed || [])]
    .sort((a, b) => (b.score || 0) - (a.score || 0)).slice(0, 30);
  client.sourceFeed.forEach((x, i) => x.highlight = i === 0);
  console.log(`${client.name}: +${added.length} new, feed=${client.sourceFeed.length}` +
    (added[0] ? `, highlight: ${added[0].question.slice(0, 70)}` : ""));
  return added;
}

function weeklyRanking(client) {
  const prev = new Map((client.weeklyRanking || []).map((x, i) => [x.item, i]));
  client.weeklyRanking = [...(client.sourceFeed || [])]
    .sort((a, b) => (b.score || 0) - (a.score || 0)).slice(0, 10)
    .map((x, i) => ({
      item: x.question, score: x.score || 0, source: x.source, url: x.url,
      trend: !prev.has(x.question) ? "↑ rising"
        : prev.get(x.question) > i ? "↑ rising"
        : prev.get(x.question) < i ? "↓ falling" : "→ steady",
      note: x.summary || "" }));
  console.log(`${client.name}: weekly ranking ${client.weeklyRanking.length} items, #1 ${client.weeklyRanking[0]?.item.slice(0, 60) || "-"}`);
}

async function main() {
  if (!SUPABASE_URL || !SUPABASE_KEY) {
    console.error("Missing SUPABASE_URL / SUPABASE_SECRET_KEY. Add them as GitHub Actions secrets (see tools/README.md).");
    process.exit(DRY ? 0 : 1);
  }
  const state = await supabaseState();
  for (const client of state.clients || []) {
    await researchClient(state, client);
    if (MODE === "weekly") weeklyRanking(client);
  }
  if (DRY) { console.log("Dry run: not saving."); return; }
  await saveState(state);
  console.log(`Saved ${MODE} research refresh for ${(state.clients || []).length} clients.`);
}
main().catch(e => { console.error(e); process.exit(1); });
