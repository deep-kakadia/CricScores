-- CricScores — fix infinite recursion between live-match policies
--
-- Run after 02_live_matches.sql and 04_grants.sql. Safe to run twice.
--
-- The problem
-- -----------
-- 02 wrote two policies that referenced each other's tables:
--
--   live_matches SELECT  ->  subquery on live_viewers
--   live_viewers SELECT  ->  subquery on live_matches   ("scorer sees viewers")
--
-- Postgres applies RLS to tables referenced INSIDE a policy too, so reading
-- live_matches evaluated live_viewers' policy, which evaluated live_matches'
-- policy, and so on:
--
--     42P17: infinite recursion detected in policy for relation "live_matches"
--
-- Every read and write of a live match failed with a 500.
--
-- The fix
-- -------
-- Move each membership test into a SECURITY DEFINER function. Those run as the
-- table owner, which bypasses RLS, so the cycle is broken. The access rules
-- themselves are unchanged: a key still has to be redeemed before a match can
-- be read.

-- ---------------------------------------------------------------------------
-- Helper functions
-- ---------------------------------------------------------------------------

-- Whether the caller has redeemed the key for this match.
create or replace function public.is_live_viewer(match uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.live_viewers v
    where v.match_id = match and v.user_id = auth.uid()
  );
$$;

-- Whether the caller is the scorer of this match.
create or replace function public.is_match_scorer(match uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.live_matches m
    where m.id = match and m.scorer_id = auth.uid()
  );
$$;

grant execute on function public.is_live_viewer(uuid)  to authenticated;
grant execute on function public.is_match_scorer(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- live_matches
-- ---------------------------------------------------------------------------
drop policy if exists "read joined or own matches" on public.live_matches;
create policy "read joined or own matches"
  on public.live_matches for select
  to authenticated
  using (
    scorer_id = auth.uid()
    or public.is_live_viewer(id)
  );

-- ---------------------------------------------------------------------------
-- live_balls
-- ---------------------------------------------------------------------------
drop policy if exists "read balls of visible matches" on public.live_balls;
create policy "read balls of visible matches"
  on public.live_balls for select
  to authenticated
  using (
    public.is_match_scorer(match_id)
    or public.is_live_viewer(match_id)
  );

drop policy if exists "scorer inserts balls" on public.live_balls;
create policy "scorer inserts balls"
  on public.live_balls for insert
  to authenticated
  with check (public.is_match_scorer(match_id));

drop policy if exists "scorer deletes balls" on public.live_balls;
create policy "scorer deletes balls"
  on public.live_balls for delete
  to authenticated
  using (public.is_match_scorer(match_id));

-- ---------------------------------------------------------------------------
-- live_viewers
--
-- The two old policies are replaced by one that covers both cases without
-- touching live_matches directly.
-- ---------------------------------------------------------------------------
drop policy if exists "see own viewer rows" on public.live_viewers;
drop policy if exists "scorer sees viewers" on public.live_viewers;
create policy "see own or own-match viewer rows"
  on public.live_viewers for select
  to authenticated
  using (
    user_id = auth.uid()
    or public.is_match_scorer(match_id)
  );

drop policy if exists "leave a match" on public.live_viewers;
create policy "leave a match"
  on public.live_viewers for delete
  to authenticated
  using (user_id = auth.uid());
