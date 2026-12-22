-- CricScores — auto-confirm new accounts
--
-- ALTERNATIVE to turning off "Confirm email" in the dashboard. Run this in the
-- SQL Editor if you cannot find that toggle. Running both is harmless.
--
-- Why this is needed
-- ------------------
-- Accounts are username-only, so sign-up uses a synthetic address
-- (`rahul@cricscores.invalid`). RFC 2606 reserves `.invalid`, so no such
-- mailbox can ever exist. With confirmation switched on, Supabase creates the
-- account and then waits forever for a click in a mail that will never be
-- delivered, leaving every user unable to sign in.
--
-- This marks each new account as confirmed at the moment it is created.
--
-- Worth knowing: this applies to EVERY sign-up, not just the synthetic ones.
-- That is fine while the app is username-only. If you later add real email
-- addresses and want genuine verification, drop the trigger at the bottom of
-- this file.

create or replace function public.auto_confirm_new_user()
returns trigger
language plpgsql
security definer
set search_path = auth, public
as $$
begin
  -- Only email_confirmed_at is set. `confirmed_at` is a generated column in
  -- current Supabase and cannot be written to directly.
  if new.email_confirmed_at is null then
    new.email_confirmed_at = now();
  end if;
  return new;
end;
$$;

drop trigger if exists on_auth_user_auto_confirm on auth.users;
create trigger on_auth_user_auto_confirm
  before insert on auth.users
  for each row execute function public.auto_confirm_new_user();

-- Confirm any accounts that were created while this was still blocking them,
-- so nobody has to sign up a second time.
update auth.users
   set email_confirmed_at = now()
 where email_confirmed_at is null;

-- ---------------------------------------------------------------------------
-- To undo later (if you move to real, verified email addresses):
--
--   drop trigger if exists on_auth_user_auto_confirm on auth.users;
--   drop function if exists public.auto_confirm_new_user();
-- ---------------------------------------------------------------------------
