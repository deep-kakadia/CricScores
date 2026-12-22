# Supabase setup — accounts

One-time setup. Takes about ten minutes. Everything here is on the free tier.

## 1. Create the project

1. Go to <https://supabase.com> and sign up (free, no card).
2. **New project**. Pick a name, set a database password (save it — it is not
   the same as any app password), and choose the region closest to you.
3. Wait ~2 minutes for it to provision.

## 2. Turn OFF email confirmation — important

**Authentication → Sign In / Providers → Email → "Confirm email" → off → Save.**

The app signs people up with a synthetic address built from their username
(`rahul` becomes `rahul@cricscores.invalid`). That domain does not accept mail,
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
- a `username_exists()` function so the sign-up screen can say "that name is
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
fully local, no sign-in screen, every feature working. That is deliberate — a
missing key must never be able to lock you out of your own app.

---

## How the accounts work

**Username and password only.** No email, no phone, no verification step.

Supabase Auth is built around email addresses, so the app maps a username to
`<username>@cricscores.invalid` internally. Users never see or type that.
`.invalid` is reserved by [RFC 2606](https://www.rfc-editor.org/rfc/rfc2606)
and can never be registered by anyone, so these addresses are guaranteed to go
nowhere.

The reason for going through Supabase Auth rather than keeping a table of
usernames and passwords ourselves: Supabase hashes passwords with bcrypt,
issues and rotates JWTs, and stores the session securely on the device. Writing
any of that by hand is how password databases end up leaked. **The app never
sees, stores or logs a password** — it goes straight to Supabase at sign-in.

**Offline.** The session is kept on disk. After the first sign-in the app opens
and scores with no connection at all; it only needs the network to sign in,
sign up, or (next phase) sync a live match.

**Usernames** are 3–20 characters, must start with a letter, and allow letters,
numbers and underscore. They are stored lowercase, and the rule is enforced
both in the app and by a CHECK constraint in the database.

**Passwords** must be at least 8 characters. There is deliberately no "must
contain a symbol" rule — those mostly produce predictable substitutions without
adding real strength.

## No password reset — know this before you ship

Because accounts have no real email address, **a forgotten password cannot be
reset by the user.** The sign-up screen warns about this.

If someone does get locked out, you can reset it for them from the Supabase
dashboard: **Authentication → Users**, find the user, **Send password
recovery** won't work (no inbox), so use the **⋯ → Reset password** option to
set a new one directly, then tell them the new password through some other
channel.

If that becomes a real nuisance, the fix is to make email an *optional* field
at sign-up and offer recovery only to people who filled it in. Worth
considering once the app has real users.
