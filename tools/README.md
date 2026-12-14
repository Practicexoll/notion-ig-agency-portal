# Automatic market research tool

Runs by itself on GitHub Actions — daily (08:00 Manila) and weekly
(Monday 08:30 Manila, most-to-least ranking). No Muse run needed.

## One-time setup (GitHub repo → Settings → Secrets and variables → Actions)

Required:
- `SUPABASE_URL` — your project URL, e.g. https://xxxx.supabase.co
- `SUPABASE_SECRET_KEY` — Supabase → Settings → API Keys → secret key.
  This key bypasses row security, which is why it lives only in GitHub
  secrets: never put it in code, config.js, or chat.

Optional but recommended:
- `REDDIT_CLIENT_ID` + `REDDIT_CLIENT_SECRET` — free app at
  reddit.com/prefs/apps (type: script). Without these, Reddit RSS is used
  and may be rate-limited.
- `BRAVE_API_KEY` — free tier at brave.com/search/api. This is what
  covers public Quora and Facebook pages (neither offers a free public
  API). Without it, sources are Reddit + Google News RSS.

Then: repo → Actions tab → enable workflows → "Market research refresh"
→ Run workflow to test immediately.

## What it does
For each client: searches their niche/keywords, dedupes by link, scores
1-100 (engagement + recency + relevance), keeps the top 30 in the feed,
marks the strongest as the ⭐ highlight, and on Mondays rebuilds the
most-to-least weekly ranking with trend arrows. Competitor most-viewed
posts stay manual/agent-checked, since platforms don't expose reliable
free view counts.
