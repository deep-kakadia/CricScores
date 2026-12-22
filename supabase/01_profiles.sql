-- CricScores — accounts schema
--
-- Run this once in the Supabase dashboard: SQL Editor -> New query -> paste ->
-- Run. It is written to be safe to run more than once.
--
-- BEFORE running, turn OFF email confirmation:
--   Authentication -> Sign In / Providers -> Email -> "Confirm email" = off
-- Sign-up uses a synthetic address built from the username, so no real inbox
-- exists and a confirmation email would leave every account unverified and
-- unable to sign in.

-- ---------------------------------------------------------------------------
-- profiles: one row per account, keyed to the Supabase auth user.
-- ---------------------------------------------------------------------------
create table if not exists public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  username    text not null,
  display_name text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),

  -- 3-20 chars, must start with a letter, lowercase letters/digits/underscore.
  -- Mirrors the client-side rule in AuthService.validateUsername so the server
  -- stays authoritative even if an older client is used.
  constraint profiles_username_format
    check (username ~ '^[a-z][a-z0-9_]{2,19}$')
);

-- Usernames are unique case-insensitively. They are always stored lowercase,
-- but the index makes that guarantee independent of the client.
create unique index if not exists profiles_username_lower_idx
  on public.profiles (lower(username));

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------
alter table public.profiles enable row level security;

-- Any signed-in user may read profiles. This is needed so a viewer can see who
-- is scoring a match. Only non-sensitive columns live in this table — the
-- password never reaches it (Supabase stores a hash in auth.users, which is
-- not readable from the client at all).
drop policy if exists "profiles readable by authenticated users"
  on public.profiles;
create policy "profiles readable by authenticated users"
  on public.profiles for select
  to authenticated
  using (true);

-- A user may only create their OWN profile row.
drop policy if exists "users insert own profile" on public.profiles;
create policy "users insert own profile"
  on public.profiles for insert
  to authenticated
  with check (auth.uid() = id);

-- A user may only edit their OWN profile row.
drop policy if exists "users update own profile" on public.profiles;
create policy "users update own profile"
  on public.profiles for update
  to authenticated
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- No delete policy: deleting an account goes through auth.users, which
-- cascades to this table.

-- ---------------------------------------------------------------------------
-- Create the profile row automatically on sign-up.
--
-- Doing this in a trigger rather than from the client means the row always
-- exists, even if the app is killed immediately after sign-up.
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, username, display_name)
  values (
    new.id,
    lower(coalesce(
      new.raw_user_meta_data ->> 'username',
      split_part(new.email, '@', 1)
    )),
    coalesce(
      new.raw_user_meta_data ->> 'display_name',
      new.raw_user_meta_data ->> 'username',
      split_part(new.email, '@', 1)
    )
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Keep updated_at honest.
-- ---------------------------------------------------------------------------
create or replace function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists profiles_touch_updated_at on public.profiles;
create trigger profiles_touch_updated_at
  before update on public.profiles
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------------
-- username_exists: lets the sign-up screen say "that name is taken" before
-- submitting, without exposing the profiles table to anonymous clients.
--
-- SECURITY DEFINER so it can read profiles while the caller is still signed
-- out. It returns only a boolean — no usernames can be enumerated in bulk
-- through it.
-- ---------------------------------------------------------------------------
create or replace function public.username_exists(check_username text)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.profiles
    where lower(username) = lower(check_username)
  );
$$;

grant execute on function public.username_exists(text) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Table privileges.
--
-- Policies and grants are separate gates in Postgres and a request must pass
-- both: a policy decides which ROWS, a grant decides whether the role may run
-- the statement on the table at all. Without this, a signed-in user hits
-- "permission denied for table profiles" even though the policy allows them.
-- ---------------------------------------------------------------------------
grant usage on schema public to anon, authenticated;
grant select, insert, update on public.profiles to authenticated;
