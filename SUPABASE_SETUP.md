# Supabase setup — online live scoring

One-time setup. Takes about ten minutes. Everything here is on the free tier.

## 1. Create the project

1. Go to <https://supabase.com> and sign up (free, no card).
2. **New project**. Pick a name, set a database password (save it — it is not
   the same as any app password), and choose the region closest to you.
3. Wait ~2 minutes for it to provision.

## 2. Turn OFF email confirmation — important

**Authentication → Sign In / Providers → Email → "Confirm email" → off → Save.**

The app registers each phone with a made-up address
(such as `phone_x7k2@cricscores.invalid`). That domain does not accept mail,
so if confirmation is left on, every account is created but can never be
signed in to. The app detects this case and says so, but it is easier to just
turn it off now.

While you are there, under **Authentication → Sign In / Providers**, confirm
**"Allow new users to sign up"** is on.

## 3. Create the tables

**SQL Editor → New query**, paste the whole of
[`supabase/01_profiles.sql`](supabase/01_profiles.sql), and **Run**.

It is safe to run more than once. It creates:

- a `profiles` table, one row per account;
- a unique index so two people cannot take the same username;
- Row Level Security policies — anyone signed in can read profiles, but you can
  only ever write your own;
- a trigger that creates the profile row automatically at sign-up;
- a `username_exists()` function used by version 1.1.0 and older to say "that name is
  taken" before you submit.

## 4. Get the two keys

**Project Settings → API**. Copy:

- **Project URL** — looks like `https://abcdefgh.supabase.co`
- **anon public** key — a long `eyJ...` string

Use the **anon** key. Do **not** use the `service_role` key: it bypasses every
security policy, and anything shipped inside an APK can be read by anyone who
downloads it.

The anon key *is* meant to be public and will be inside the APK. That is fine —
on its own it grants nothing, because all access is decided by the policies
from step 3.

## 5. Run the app with the keys

```powershell
flutter run --dart-define=SUPABASE_URL=https://YOURPROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJhbGciOi...
```

For a release build:

```powershell
flutter build apk --release --dart-define=SUPABASE_URL=https://YOURPROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJhbGciOi...
```

Typing those every time gets old. Put them in a file instead:

Create `dart_defines.json` in the project root (it is gitignored):

```json
{
  "SUPABASE_URL": "https://YOURPROJECT.supabase.co",
  "SUPABASE_ANON_KEY": "eyJhbGciOi..."
}
```

```powershell
flutter run --dart-define-from-file=dart_defines.json
```

## 6. Without the keys

If you build with no `--dart-define`, the app runs exactly as it did before:
fully local, with every feature except online sharing. That is deliberate — a
missing key must never be able to lock you out of your own app.

---

## How phones are recognised

**There is no login.** The first time a phone shares or watches a match online,
it registers itself with a made-up name and a long random password. Both stay
in the app's private storage, and nobody has to see or remember them.

The server needs this so that only the phone scoring a match can change it.
Scoring on its own never contacts the server.

If the app is uninstalled, the phone gets a new identity next time. Matches and
teams are kept on the phone, so use **Settings > Back up everything** first.
