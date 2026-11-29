-- Innovation Check-ins: database setup for Supabase.
-- Paste into Supabase > SQL Editor > New query, and press Run. Safe to run once on a new project.
--
-- Design: one row per person per week. The row keeps the same JSON shape the app already uses
-- (see docs/schema.json), so the page code and the CSV/JSON exports don't change.
-- There is no login. Anyone with the link can read every check-in and submit new ones. Only the
-- browser that created a check-in can change or delete it: it holds a random secret, and the
-- database stores only a SHA-256 hash of that secret, which the public can't read.

create table if not exists public.checkins (
  id          text primary key,            -- "<weekOf>_<deviceId>", e.g. 2026-11-16_d_3f9a...
  data        jsonb not null,              -- the check-in itself (name, department, team, tools, ...)
  secret_hash text not null,               -- sha256 of the submitting browser's secret; never exposed
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint id_format check (id ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}_[A-Za-z0-9_-]{1,80}$'),
  constraint data_size check (pg_column_size(data) < 64000)
);

-- Row Level Security: the public may READ rows, but may not write the table directly.
-- All writes go through the two functions below, which check the secret.
alter table public.checkins enable row level security;

drop policy if exists "Anyone can read check-ins" on public.checkins;
create policy "Anyone can read check-ins" on public.checkins for select to anon, authenticated using (true);

-- Hide secret_hash from the public: they can read only these three columns.
revoke all on public.checkins from anon, authenticated;
grant select (id, data, updated_at) on public.checkins to anon, authenticated;

-- Save (create or update) one check-in.
create or replace function public.save_checkin(p_id text, p_data jsonb, p_secret text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_hash text := encode(sha256(convert_to(coalesce(p_secret, ''), 'UTF8')), 'hex');
  v_existing text;
begin
  if length(coalesce(p_secret, '')) < 32 then raise exception 'invalid secret'; end if;
  if p_id !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}_[A-Za-z0-9_-]{1,80}$' then raise exception 'invalid id'; end if;
  if jsonb_typeof(p_data) <> 'object' then raise exception 'invalid data'; end if;
  if pg_column_size(p_data) >= 64000 then raise exception 'check-in too large (size limit)'; end if;
  if coalesce(length(p_data->>'name'), 0) = 0 or length(p_data->>'name') > 120 then raise exception 'invalid name'; end if;
  if jsonb_typeof(coalesce(p_data->'tools', '[]'::jsonb)) <> 'array' or jsonb_array_length(coalesce(p_data->'tools', '[]'::jsonb)) > 25 then
    raise exception 'invalid tools (max 25)';
  end if;
  -- the id must be "<weekOf>_<authorId>" for the author the data names
  if p_id <> (p_data->>'weekOf') || '_' || (p_data->>'authorId') then raise exception 'invalid id for this author'; end if;

  select secret_hash into v_existing from checkins where id = p_id;
  if v_existing is null then
    insert into checkins (id, data, secret_hash) values (p_id, p_data, v_hash);
  elsif v_existing = v_hash then
    update checkins set data = p_data, updated_at = now() where id = p_id;
  else
    raise exception 'not allowed: this check-in belongs to another browser (owner mismatch)';
  end if;
end;
$$;

-- Delete one check-in (only the browser that created it).
create or replace function public.delete_checkin(p_id text, p_secret text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from checkins
   where id = p_id
     and secret_hash = encode(sha256(convert_to(coalesce(p_secret, ''), 'UTF8')), 'hex');
  if not found then raise exception 'not allowed: not found or owner mismatch'; end if;
end;
$$;

revoke all on function public.save_checkin(text, jsonb, text) from public;
revoke all on function public.delete_checkin(text, text) from public;
grant execute on function public.save_checkin(text, jsonb, text) to anon, authenticated;
grant execute on function public.delete_checkin(text, text) to anon, authenticated;

-- Live updates on the team board (optional; the page also refreshes every 20 seconds).
do $$ begin
  alter publication supabase_realtime add table public.checkins;
exception when others then null; end $$;
