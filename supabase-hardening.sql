-- Notion IG Agency Portal: access hardening
-- Paste this whole file into Supabase -> SQL Editor -> Run.
-- After this runs:
--   * The shared portal_state table is readable/writable ONLY by a
--     signed-in admin user (Supabase Auth). The public key alone gets nothing.
--   * Each client gets a private link token. Only its SHA-256 hash is
--     stored here, and two locked-down functions let a client link read
--     ONLY that client's data and submit feedback/approvals for it.

create extension if not exists pgcrypto with schema extensions;

create table if not exists public.client_access (
  client_id text primary key,
  token_hash text not null,
  created_at timestamptz not null default now()
);
alter table public.client_access enable row level security;
grant select, insert, update, delete on table public.client_access to authenticated;
grant select, insert, update, delete on table public.client_access to service_role;
revoke all on table public.client_access from anon;

drop policy if exists "client access admin" on public.client_access;
create policy "client access admin" on public.client_access
  for all to authenticated using (true) with check (true);

-- Lock the main state table to signed-in admins only.
revoke all on table public.portal_state from anon;
grant select, insert, update on table public.portal_state to authenticated;
drop policy if exists "portal read" on public.portal_state;
drop policy if exists "portal insert" on public.portal_state;
drop policy if exists "portal update" on public.portal_state;
drop policy if exists "portal admin read" on public.portal_state;
drop policy if exists "portal admin insert" on public.portal_state;
drop policy if exists "portal admin update" on public.portal_state;
create policy "portal admin read"   on public.portal_state for select to authenticated using (true);
create policy "portal admin insert" on public.portal_state for insert to authenticated with check (true);
create policy "portal admin update" on public.portal_state for update to authenticated using (true) with check (true);

-- Client read: token in, only that client + its niche research out.
create or replace function public.get_client_portal(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_client_id text;
  v_state jsonb;
  v_client jsonb;
  v_niche text;
begin
  select client_id into v_client_id from public.client_access
   where token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex');
  if v_client_id is null then
    raise exception 'invalid client link';
  end if;
  select data into v_state from public.portal_state where id = 'main';
  select elem into v_client
    from jsonb_array_elements(v_state -> 'clients') elem
   where elem ->> 'id' = v_client_id;
  if v_client is null then
    raise exception 'client not found';
  end if;
  v_niche := v_client ->> 'niche';
  return jsonb_build_object(
    'client', v_client - 'shareToken',
    'research', coalesce(v_state #> array['research','niches',v_niche], '{}'::jsonb)
  );
end;
$$;

-- Client write: suggestion / approve / to-be-addressed for one post only.
create or replace function public.client_submit(
  p_token text, p_post_id text, p_action text, p_text text default '')
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_client_id text;
  v_state jsonb;
  v_client jsonb;
  v_client_idx int;
  v_posts jsonb := '[]'::jsonb;
  v_post jsonb;
  v_found boolean := false;
  v_status text;
  v_notif jsonb;
  v_text text := left(coalesce(p_text, ''), 2000);
begin
  if p_action not in ('suggest','approve','address') then
    raise exception 'invalid action';
  end if;
  select client_id into v_client_id from public.client_access
   where token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex');
  if v_client_id is null then
    raise exception 'invalid client link';
  end if;
  select data into v_state from public.portal_state where id = 'main' for update;
  select elem, ord - 1 into v_client, v_client_idx
    from jsonb_array_elements(v_state -> 'clients') with ordinality as t(elem, ord)
   where elem ->> 'id' = v_client_id;
  if v_client is null then
    raise exception 'client not found';
  end if;

  for v_post in select elem from jsonb_array_elements(coalesce(v_client -> 'posts','[]'::jsonb)) elem loop
    if v_post ->> 'id' = p_post_id then
      v_found := true;
      if p_action = 'approve' then
        v_post := jsonb_set(v_post, '{status}', '"Approved"');
      elsif p_action = 'address' then
        v_post := jsonb_set(v_post, '{status}', '"To Be Addressed"');
      end if;
      if length(trim(v_text)) > 0 then
        v_post := jsonb_set(v_post, '{feedback}',
          coalesce(v_post -> 'feedback', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
            'id', 'f' || floor(extract(epoch from now()) * 1000)::bigint::text,
            'author', v_client ->> 'name',
            'text', v_text,
            'at', to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'))));
      end if;
      v_status := v_post ->> 'status';
    end if;
    v_posts := v_posts || jsonb_build_array(v_post);
  end loop;
  if not v_found then
    raise exception 'post not found';
  end if;

  v_client := jsonb_set(v_client, '{posts}', v_posts);
  v_state := jsonb_set(v_state, array['clients', v_client_idx::text], v_client);

  v_notif := jsonb_build_object(
    'id', 'n' || floor(extract(epoch from now()) * 1000)::bigint::text,
    'clientId', v_client_id,
    'text', (v_client ->> 'name') ||
      case p_action
        when 'approve' then ' approved a post'
        when 'address' then ' marked a post To Be Addressed'
        else ' left a suggestion' end ||
      case when length(trim(v_text)) > 0 then ': "' || v_text || '"' else '' end,
    'at', to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
    'read', false);
  v_state := jsonb_set(v_state, '{notifications}',
    jsonb_build_array(v_notif) || coalesce(v_state -> 'notifications', '[]'::jsonb));

  update public.portal_state
     set data = v_state, updated_at = now()
   where id = 'main';

  return jsonb_build_object('ok', true, 'status', v_status);
end;
$$;

revoke all on function public.get_client_portal(text) from public;
revoke all on function public.client_submit(text, text, text, text) from public;
grant execute on function public.get_client_portal(text) to anon, authenticated;
grant execute on function public.client_submit(text, text, text, text) to anon, authenticated;
