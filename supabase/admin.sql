-- Innovation Check-ins: admin page setup. Run once in Supabase > SQL Editor, after schema.sql.
-- Safe to run again: it only creates what is missing and never removes data.
--
-- What it adds:
--   * public.departments and public.teams: the lists the check-in form offers. Everyone can read
--     them; only admins can change them.
--   * public.admins: which Supabase Auth users are admins. Nobody can change this list from the
--     website; you add admins here in the SQL Editor (see the end of this file).
--   * public.is_admin() and public.admin_delete_checkins(): what the admin page calls.
--
-- Login is Supabase Auth (email + password). Supabase stores only a bcrypt hash of each password,
-- the browser talks to it over HTTPS, and each request carries a signed, short-lived token (JWT).
-- The database checks that token itself, so hiding the admin page is not what protects the data.

-- ---------- departments and teams ----------
create table if not exists public.departments (
  name       text primary key check (name = btrim(name) and length(name) between 1 and 80),
  sort       integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.teams (
  department text not null references public.departments(name) on update cascade on delete cascade,
  name       text not null check (name = btrim(name) and length(name) between 1 and 80),
  sort       integer not null default 0,
  created_at timestamptz not null default now(),
  primary key (department, name)
);

-- ---------- admins ----------
create table if not exists public.admins (
  user_id  uuid primary key references auth.users(id) on delete cascade,
  email    text,
  added_at timestamptz not null default now()
);

-- True when the signed-in user is in public.admins. Runs with the owner's rights so it can read
-- the admins table, which nobody else can.
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

-- ---------- access rules ----------
alter table public.departments enable row level security;
alter table public.teams enable row level security;
alter table public.admins enable row level security;

-- Supabase grants new tables to everyone by default; start from nothing and add back what's needed.
revoke all on public.departments, public.teams, public.admins from anon, authenticated;
grant select on public.departments, public.teams to anon, authenticated;
grant insert, update, delete on public.departments, public.teams to authenticated;
grant select on public.admins to authenticated;

drop policy if exists "Anyone can read departments" on public.departments;
create policy "Anyone can read departments" on public.departments for select to anon, authenticated using (true);
drop policy if exists "Admins add departments" on public.departments;
create policy "Admins add departments" on public.departments for insert to authenticated with check (public.is_admin());
drop policy if exists "Admins change departments" on public.departments;
create policy "Admins change departments" on public.departments for update to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "Admins remove departments" on public.departments;
create policy "Admins remove departments" on public.departments for delete to authenticated using (public.is_admin());

drop policy if exists "Anyone can read teams" on public.teams;
create policy "Anyone can read teams" on public.teams for select to anon, authenticated using (true);
drop policy if exists "Admins add teams" on public.teams;
create policy "Admins add teams" on public.teams for insert to authenticated with check (public.is_admin());
drop policy if exists "Admins change teams" on public.teams;
create policy "Admins change teams" on public.teams for update to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "Admins remove teams" on public.teams;
create policy "Admins remove teams" on public.teams for delete to authenticated using (public.is_admin());

-- A signed-in user can see only their own admins row (enough to know "am I an admin?").
drop policy if exists "Users see their own admin row" on public.admins;
create policy "Users see their own admin row" on public.admins for select to authenticated using (user_id = auth.uid());

-- ---------- deleting check-ins ----------
-- Admins can delete any check-ins by id. Returns how many were deleted.
create or replace function public.admin_delete_checkins(p_ids text[])
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer;
begin
  if not public.is_admin() then raise exception 'not allowed: admins only'; end if;
  if p_ids is null or cardinality(p_ids) = 0 then return 0; end if;
  if cardinality(p_ids) > 1000 then raise exception 'too many ids (max 1000)'; end if;
  delete from public.checkins where id = any(p_ids);
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.is_admin() from public;
revoke all on function public.admin_delete_checkins(text[]) from public;
grant execute on function public.is_admin() to anon, authenticated;
grant execute on function public.admin_delete_checkins(text[]) to authenticated;

-- ---------- starting lists (the same 12 departments the form used before) ----------
insert into public.departments (name, sort) values
  ('Executive Office', 1), ('Engineering', 2), ('Product & Design', 3), ('Innovation', 4),
  ('IT & Security', 5), ('Sales', 6), ('Marketing', 7), ('Customer Success', 8),
  ('Operations', 9), ('Finance', 10), ('People (HR)', 11), ('Legal & Compliance', 12)
on conflict (name) do nothing;

insert into public.teams (department, name, sort) values
  ('Executive Office', 'Leadership', 1), ('Executive Office', 'Strategy', 2), ('Executive Office', 'Chief of Staff', 3),
  ('Engineering', 'Platform', 1), ('Engineering', 'Product Engineering', 2), ('Engineering', 'Data & AI', 3), ('Engineering', 'Quality Assurance', 4),
  ('Product & Design', 'Product Management', 1), ('Product & Design', 'UX Design', 2), ('Product & Design', 'User Research', 3),
  ('Innovation', 'Emerging Technology', 1), ('Innovation', 'Prototyping Lab', 2), ('Innovation', 'AI Enablement', 3),
  ('IT & Security', 'Help Desk', 1), ('IT & Security', 'Infrastructure', 2), ('IT & Security', 'Information Security', 3),
  ('Sales', 'Enterprise Sales', 1), ('Sales', 'SMB Sales', 2), ('Sales', 'Sales Operations', 3),
  ('Marketing', 'Brand', 1), ('Marketing', 'Growth', 2), ('Marketing', 'Product Marketing', 3),
  ('Customer Success', 'Support', 1), ('Customer Success', 'Account Management', 2), ('Customer Success', 'Onboarding', 3),
  ('Operations', 'Supply Chain', 1), ('Operations', 'Procurement', 2), ('Operations', 'Facilities', 3),
  ('Finance', 'Accounting', 1), ('Finance', 'FP&A', 2), ('Finance', 'Payroll', 3),
  ('People (HR)', 'Recruiting', 1), ('People (HR)', 'People Operations', 2), ('People (HR)', 'Learning & Development', 3),
  ('Legal & Compliance', 'Legal', 1), ('Legal & Compliance', 'Compliance', 2), ('Legal & Compliance', 'Privacy', 3)
on conflict (department, name) do nothing;

-- ---------- make yourself an admin ----------
-- 1. Supabase > Authentication > Users > Add user > Create new user. Enter your email and a strong
--    password, and tick "Auto Confirm User".
-- 2. Run this line with your email in place of the placeholder:
--
--    insert into public.admins (user_id, email) select id, email from auth.users where email = 'you@example.com';
--
-- 3. Optional but recommended: Authentication > Sign In / Providers > turn off "Allow new users to
--    sign up". (Anyone who signs up still isn't an admin, but there's no reason to allow it.)
--
-- To remove an admin later: delete from public.admins where email = 'them@example.com';
