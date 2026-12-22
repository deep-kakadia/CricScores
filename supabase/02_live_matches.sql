-- CricScores — live match sharing over the internet
--
-- Run after 01_profiles.sql, the same way: SQL Editor -> New query -> Run.
-- Safe to run more than once.
--
-- Model
-- -----
-- live_matches  one row per shared match, holding a JSON snapshot of the whole
--               match. Rewritten by the scorer after every delivery.
-- live_balls    append-only log of deliveries. Viewers watch inserts here to
--               fire boundary / wicket animations, which a snapshot diff
--               cannot do reliably.
-- live_viewers  who has joined which match. This is what makes the join key a
--               capability: you can only read a match you have unlocked.

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------
create table if not exists public.live_matches (
  id          uuid primary key,              -- the app's own match id
  join_key    text not null,
  scorer_id   uuid not null references auth.users (id) on delete cascade,
  team1_name  text not null default '',
  team2_name  text not null default '',
  summary     text not null default '',      -- "128/4 (14.2)" for list views
  is_complete boolean not null default false,
  snapshot    jsonb not null,                -- CricketMatch.toMap()
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),

  constraint live_matches_join_key_format
    check (join_key ~ '^[A-Z0-9]{8}$')
);

create unique index if not exists live_matches_join_key_idx
  on public.live_matches (join_key);

create index if not exists live_matches_scorer_idx
  on public.live_matches (scorer_id);

create table if not exists public.live_balls (
  id         uuid primary key,               -- the app's own ball id
  match_id   uuid not null references public.live_matches (id) on delete cascade,
  innings    int  not null,
  over_number int not null,
  ball_number int not null,
  payload    jsonb not null,                 -- Ball.toMap()
  created_at timestamptz not null default now()
);

create index if not exists live_balls_match_idx
  on public.live_balls (match_id, created_at);

create table if not exists public.live_viewers (
  match_id  uuid not null references public.live_matches (id) on delete cascade,
  user_id   uuid not null references auth.users (id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (match_id, user_id)
);


-- ---------------------------------------------------------------------------
-- Membership helpers
--
-- SECURITY DEFINER so they run as the table owner and bypass RLS. Without
-- that, a policy on one table evaluating another table's policy recurses.
-- Defined before the policies that use them when this file is run top to
-- bottom by Postgres (functions are resolved at execution time, so the order
-- here does not matter).
-- ---------------------------------------------------------------------------
create or replace function public.is_live_viewer(match uuid)
returns boolean language sql security definer set search_path = public stable
as $$
  select exists (
    select 1 from public.live_viewers v
    where v.match_id = match and v.user_id = auth.uid()
  );
$$;

create or replace function public.is_match_scorer(match uuid)
returns boolean language sql security definer set search_path = public stable
as $$
  select exists (
    select 1 from public.live_matches m
    where m.id = match and m.scorer_id = auth.uid()
  );
$$;

grant execute on function public.is_live_viewer(uuid)  to authenticated;
grant execute on function public.is_match_scorer(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------
alter table public.live_matches enable row level security;
alter table public.live_balls   enable row level security;
alter table public.live_viewers enable row level security;

-- Read a match only if you are its scorer, or you have joined it with the key.
--
-- Deliberately NOT "using (true)": that would let any signed-in user list every
-- live match in the system, which would make the join key pointless.
drop policy if exists "read joined or own matches" on public.live_matches;
create policy "read joined or own matches"
  on public.live_matches for select
  to authenticated
  using (
    scorer_id = auth.uid()
    or exists (
      select 1 from public.live_viewers v
      where v.match_id = live_matches.id and v.user_id = auth.uid()
    )
  );

-- Only the scorer creates and updates the match.
drop policy if exists "scorer inserts own match" on public.live_matches;
create policy "scorer inserts own match"
  on public.live_matches for insert
  to authenticated
  with check (scorer_id = auth.uid());

drop policy if exists "scorer updates own match" on public.live_matches;
create policy "scorer updates own match"
  on public.live_matches for update
  to authenticated
  using (scorer_id = auth.uid())
  with check (scorer_id = auth.uid());

drop policy if exists "scorer deletes own match" on public.live_matches;
create policy "scorer deletes own match"
  on public.live_matches for delete
  to authenticated
  using (scorer_id = auth.uid());

-- Balls follow the visibility of their match.
drop policy if exists "read balls of visible matches" on public.live_balls;
create policy "read balls of visible matches"
  on public.live_balls for select
  to authenticated
  using (
    exists (
      select 1 from public.live_matches m
      where m.id = live_balls.match_id
        and (
          m.scorer_id = auth.uid()
          or exists (
            select 1 from public.live_viewers v
            where v.match_id = m.id and v.user_id = auth.uid()
          )
        )
    )
  );

drop policy if exists "scorer inserts balls" on public.live_balls;
create policy "scorer inserts balls"
  on public.live_balls for insert
  to authenticated
  with check (
    exists (
      select 1 from public.live_matches m
      where m.id = live_balls.match_id and m.scorer_id = auth.uid()
    )
  );

-- Undo removes the ball again.
drop policy if exists "scorer deletes balls" on public.live_balls;
create policy "scorer deletes balls"
  on public.live_balls for delete
  to authenticated
  using (
    exists (
      select 1 from public.live_matches m
      where m.id = live_balls.match_id and m.scorer_id = auth.uid()
    )
  );

-- You can see and remove your own viewer rows. Inserting goes through
-- join_live_match() below, never directly, so the key is always checked.
drop policy if exists "see own viewer rows" on public.live_viewers;
create policy "see own viewer rows"
  on public.live_viewers for select
  to authenticated
  using (user_id = auth.uid());

drop policy if exists "leave a match" on public.live_viewers;
create policy "leave a match"
  on public.live_viewers for delete
  to authenticated
  using (user_id = auth.uid());

-- The scorer may see who is watching.
drop policy if exists "scorer sees viewers" on public.live_viewers;
create policy "scorer sees viewers"
  on public.live_viewers for select
  to authenticated
  using (
    exists (
      select 1 from public.live_matches m
      where m.id = live_viewers.match_id and m.scorer_id = auth.uid()
    )
  );

-- ---------------------------------------------------------------------------
-- join_live_match: exchange a key for access.
--
-- SECURITY DEFINER so it can look up a match the caller cannot yet read. It
-- returns only the match id, so a wrong key reveals nothing beyond "no match".
-- ---------------------------------------------------------------------------
create or replace function public.join_live_match(key text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  target uuid;
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;

  select id into target
  from public.live_matches
  where join_key = upper(trim(key));

  if target is null then
    return null; -- caller shows "no match with that key"
  end if;

  insert into public.live_viewers (match_id, user_id)
  values (target, auth.uid())
  on conflict (match_id, user_id) do nothing;

  return target;
end;
$$;

grant execute on function public.join_live_match(text) to authenticated;

-- ---------------------------------------------------------------------------
-- Table privileges. See the note in 01_profiles.sql: policies alone are not
-- enough, the role also needs the statement granted on the table.
--
-- These stay narrow where it matters: live_viewers has no INSERT, because a
-- viewer may only be added through join_live_match(), which checks the key.
-- ---------------------------------------------------------------------------
grant select, insert, update, delete on public.live_matches to authenticated;
grant select, insert, delete          on public.live_balls   to authenticated;
grant select, delete                  on public.live_viewers to authenticated;

-- ---------------------------------------------------------------------------
-- Housekeeping
-- ---------------------------------------------------------------------------
create or replace function public.touch_live_match()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists live_matches_touch on public.live_matches;
create trigger live_matches_touch
  before update on public.live_matches
  for each row execute function public.touch_live_match();

-- ---------------------------------------------------------------------------
-- Realtime
--
-- Without this the client subscribes successfully but never receives anything.
-- ---------------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'live_matches'
  ) then
    alter publication supabase_realtime add table public.live_matches;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'live_balls'
  ) then
    alter publication supabase_realtime add table public.live_balls;
  end if;
end $$;
