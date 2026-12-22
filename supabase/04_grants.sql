-- CricScores — table privileges
--
-- Run this after 01_profiles.sql and 02_live_matches.sql.
--
-- Why this is needed
-- ------------------
-- Row Level Security and table privileges are two SEPARATE gates in Postgres,
-- and a request has to pass BOTH.
--
--   * A POLICY says which ROWS a role may touch.
--   * A GRANT says whether the role may run SELECT / INSERT / UPDATE / DELETE
--     on the table at all.
--
-- 01 and 02 created policies but no grants, on the assumption that Supabase's
-- default privileges would cover new tables in `public`. On this project they
-- did not, so a signed-in user got:
--
--     permission denied for table profiles  (code 42501)
--
-- even though the policy allowed the row. The symptom is an app that signs in
-- happily and then cannot read or write anything.
--
-- Safe to run more than once.

-- The roles need to see the schema before anything in it.
grant usage on schema public to anon, authenticated;

-- ---------------------------------------------------------------------------
-- profiles
--
-- No DELETE: accounts are removed through auth.users, which cascades.
-- ---------------------------------------------------------------------------
grant select, insert, update on public.profiles to authenticated;

-- ---------------------------------------------------------------------------
-- Live match sharing
--
-- These look broad, but every one of them is still filtered by the policies in
-- 02: a scorer can only write their own match, and a viewer can only read a
-- match whose key they have redeemed.
-- ---------------------------------------------------------------------------
grant select, insert, update, delete on public.live_matches to authenticated;
grant select, insert, delete          on public.live_balls   to authenticated;

-- Viewers insert ONLY through join_live_match(), which checks the key, so no
-- INSERT is granted here.
grant select, delete on public.live_viewers to authenticated;

-- ---------------------------------------------------------------------------
-- Functions
-- ---------------------------------------------------------------------------
grant execute on function public.username_exists(text)  to anon, authenticated;
grant execute on function public.join_live_match(text)  to authenticated;

-- ---------------------------------------------------------------------------
-- Anything created later in public picks these up automatically.
-- ---------------------------------------------------------------------------
alter default privileges in schema public
  grant select, insert, update, delete on tables to authenticated;

alter default privileges in schema public
  grant execute on functions to anon, authenticated;
