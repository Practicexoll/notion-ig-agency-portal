-- Notion IG Agency Portal: client notes + notes in client view
-- Paste into Supabase -> SQL Editor -> Run.
-- Lets a private client link leave notes for the agency, and returns
-- that client's notes (only theirs) when their portal loads.

create or replace function public.client_note(p_token text, p_text text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_client_id text;
  v_state jsonb;
  v_name text;
  v_text text := left(trim(coalesce(p_text,'')), 2000);
begin
  if length(v_text) = 0 then raise exception 'empty note'; end if;
  select client_id into v_client_id from public.client_access
   where token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex');
  if v_client_id is null then raise exception 'invalid client link'; end if;
  select data into v_state from public.portal_state where id = 'main' for update;
  select elem ->> 'name' into v_name
    from jsonb_array_elements(v_state -> 'clients') elem
   where elem ->> 'id' = v_client_id;
  v_state := jsonb_set(v_state, '{clientNotes}',
    coalesce(v_state -> 'clientNotes', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
      'id', 'note' || floor(extract(epoch from now()) * 1000)::bigint::text,
      'clientId', v_client_id, 'author', 'client', 'text', v_text,
      'at', to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'))));
  v_state := jsonb_set(v_state, '{notifications}',
    jsonb_build_array(jsonb_build_object(
      'id', 'n' || floor(extract(epoch from now()) * 1000)::bigint::text,
      'clientId', v_client_id,
      'text', '💬 ' || coalesce(v_name,'Client') || ' left a note: "' || v_text || '"',
      'at', to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
      'read', false)) || coalesce(v_state -> 'notifications', '[]'::jsonb));
  update public.portal_state set data = v_state, updated_at = now() where id = 'main';
  return jsonb_build_object('ok', true);
end;
$$;
revoke all on function public.client_note(text, text) from public;
grant execute on function public.client_note(text, text) to anon, authenticated;

-- Refresh get_client_portal to also return this client's notes.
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
  v_notes jsonb;
begin
  select client_id into v_client_id from public.client_access
   where token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex');
  if v_client_id is null then raise exception 'invalid client link'; end if;
  select data into v_state from public.portal_state where id = 'main';
  select elem into v_client
    from jsonb_array_elements(v_state -> 'clients') elem
   where elem ->> 'id' = v_client_id;
  if v_client is null then raise exception 'client not found'; end if;
  v_niche := v_client ->> 'niche';
  select coalesce(jsonb_agg(n order by n ->> 'at'), '[]'::jsonb) into v_notes
    from jsonb_array_elements(coalesce(v_state -> 'clientNotes','[]'::jsonb)) n
   where n ->> 'clientId' = v_client_id;
  return jsonb_build_object(
    'client', v_client - 'shareToken',
    'research', coalesce(v_state #> array['research','niches',v_niche], '{}'::jsonb),
    'notes', v_notes
  );
end;
$$;
revoke all on function public.get_client_portal(text) from public;
grant execute on function public.get_client_portal(text) to anon, authenticated;
