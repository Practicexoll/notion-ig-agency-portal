-- Notion IG Agency Portal: shared backend setup
-- Paste this whole file into Supabase -> SQL Editor -> Run.
-- It creates one table that holds the portal's shared state
-- (clients, posts, feedback, notifications) as a single JSON document,
-- so every device sees the same approvals and suggestions.

create table if not exists public.portal_state (
  id text primary key,
  data jsonb not null,
  updated_at timestamptz not null default now()
);

alter table public.portal_state enable row level security;

-- New Supabase projects no longer expose new public tables to the Data API
-- automatically, so grant access explicitly (RLS policies below still apply).
grant select, insert, update on table public.portal_state to anon, authenticated;
grant select, insert, update, delete on table public.portal_state to service_role;

-- Demo-grade access: anyone with the public anon key can read/write the
-- shared state. This is fine for testing with sample data. Before using
-- real client data, add Supabase Auth for the admin and per-client access
-- tokens (ask Muse to do this hardening step with you).
drop policy if exists "portal read" on public.portal_state;
drop policy if exists "portal insert" on public.portal_state;
drop policy if exists "portal update" on public.portal_state;

create policy "portal read"   on public.portal_state for select using (true);
create policy "portal insert" on public.portal_state for insert with check (true);
create policy "portal update" on public.portal_state for update using (true) with check (true);
