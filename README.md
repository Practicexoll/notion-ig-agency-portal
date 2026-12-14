# Notion IG Agency Portal

A multi-client Instagram grid, market research and client approval app.
One page (`index.html`), sample data in `clients.json` / `research.json`,
and a real shared backend (Supabase) so client approvals and suggestions
show up on your admin dashboard from any device.

## 1. Test it right now (2 minutes, no setup)

Open `index.html` in your browser, then try both views:

- **Admin view:** add `?role=admin` to the end of the address.
  You get the agency sidebar, overview dashboard, notifications,
  niche switching, countdown controls, drag-and-drop and delete buttons.
- **Client view:** add `?client=maya-fitness` (or `glow-skincare`,
  `harbor-realty`). The sidebar and all admin controls disappear.
  Open a post to try Submit Suggestion / Approve Post / To Be Addressed.

Until step 2 is done, the top bar says "Demo mode (this browser only)" —
changes are saved in that one browser, which is perfect for testing.

## 2. Turn on the shared backend (free, about 5 minutes)

This is the part only you can do, because it needs your account:

1. Go to supabase.com and create a free account, then a new project
   (any name, e.g. `agency-portal`). Wait for it to finish setting up.
2. In the left menu open **SQL Editor**, paste in everything from
   `supabase-setup.sql`, and click **Run**.
3. Open **Project Settings → API**. Copy the **Project URL** and the
   **anon public** key.
4. Paste both into `config.js` (or send them to Muse and it will).
   The anon key is meant to be public in a web page — never paste the
   `service_role` key anywhere.
5. Reload the portal. The top bar should turn green:
   "Shared backend live". Approve a post in client view on your phone
   and watch the notification appear in admin view.

**Security note, honestly:** the starter database rules let anyone with
the public key read/write the shared data. Fine for sample data and
testing. Before real client data goes in, ask Muse for the hardening
step: admin login (Supabase Auth) + a private access token per client.

## 3. Publish it so Notion can embed it

GitHub Pages is the plan. Muse needs GitHub connected first (link in
chat). After that Muse will create the `notion-ig-agency-portal` repo,
push these files, switch on Pages, and give you:

- Admin: `https://<you>.github.io/notion-ig-agency-portal/?role=admin`
- Per client: `https://<you>.github.io/notion-ig-agency-portal/?client=<id>`

In Notion, type `/embed`, paste the link, and the portal runs inside
the page. Note: free GitHub Pages sites are public, so keep sample data
in `clients.json` and real client data only in the backend.

## 4. Background sync tasks (next step, after connecting accounts)

Not switched on yet, because they need your accounts connected and
your choices made:

- **Daily:** pull latest Instagram posts, merge with your Notion
  Content Calendar (drafts, launch dates, statuses) and Canva
  thumbnails, update the portal, alert you in Muse on new feedback.
- **Weekly:** re-research every client's niche and refresh
  `research.json` so the Research and Hook tabs stay current.

Connect Notion / Instagram / Canva in Muse and say which database and
accounts to use, and Muse will set both schedules up.

## Files

- `index.html` — the whole app (design + logic in one file)
- `clients.json` — 3 sample clients, 21 posts, launches, notifications
- `research.json` — research + hooks for 4 niches
- `config.js` — your Supabase URL + anon key go here
- `supabase-setup.sql` — one-paste database setup
