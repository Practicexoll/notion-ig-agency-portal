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
3. Open **Settings → API Keys** (or the project's **Connect** dialog).
   Copy the **Project URL** and the **publishable key** — it starts
   with `sb_publishable_`. New projects no longer show an "anon" key;
   the publishable key is its replacement.
4. Paste both into `config.js` (or send them to Muse and it will).
   The publishable key is meant to be public in a web page — never
   paste a **secret key** (`sb_secret_...`) anywhere in this app.
5. Reload the portal. The top bar should turn green:
   "Shared backend live". Approve a post in client view on your phone
   and watch the notification appear in admin view.

**Security note, honestly:** the starter database rules let anyone with
the public key read/write the shared data. Fine for sample data and
testing. Before real client data goes in, ask Muse for the hardening
step: admin login (Supabase Auth) + a private access token per client.

## 3. Publish it so Notion can embed it

This portal is already published on GitHub Pages:

- Admin: `https://practicexoll.github.io/notion-ig-agency-portal/?role=admin`
- Per client: `https://practicexoll.github.io/notion-ig-agency-portal/?client=<id>`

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

## Content calendar editor (admin)

Open the admin view and tap the **Calendar** tab. Click a date to add a
post, click a post to edit it (title, caption, format, date/time, status
including Scheduled, pillar, photo/video link, notes), drag a post to a
different day to reschedule, or duplicate/delete from the editor. The
upcoming queue under the calendar lists what is next. Everything saves
to the shared backend and updates the grid + client approval view.
Auto-posting to Instagram is separate: link the Instagram account in
Muse and ask Muse to schedule approved posts.

## Access hardening (before sending a real client link)

1. In Supabase, open **Authentication → Users → Add user** and create
   your admin login (email + password, tick auto-confirm if shown).
2. In **Authentication → Sign In / Providers → Email**, turn OFF
   "Allow new users to sign up" so nobody else can create an account.
3. Paste `supabase-hardening.sql` into the SQL Editor and Run it.
   This locks the data table to your signed-in admin only.
4. Open the admin view and log in. Use **Share Client Link** — each
   client gets a private unguessable link; regenerating revokes the old.
   Old `?client=` links without the private token stop working.

## Files

- `index.html` — the whole app (design + logic in one file)
- `clients.json` — 3 sample clients, 21 posts, launches, notifications
- `research.json` — research + hooks for 4 niches
- `config.js` — your Supabase URL + publishable key go here
- `supabase-setup.sql` — one-paste database setup
- `supabase-hardening.sql` — admin-only data + private client links
