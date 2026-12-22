# Getting the APK built and onto GitHub

**Flutter is not installed on this machine**, so the APK cannot be built here.
Rather than installing a ~2 GB SDK locally, the project now builds itself in
GitHub's cloud runners — free, and it produces the download link at the same
time.

Android SDK, Java 21 and git *are* already installed here, so the local route
is also open if you prefer it (see the bottom).

---

## Step 1 — Create the keystore (one time, on this machine)

```powershell
keytool -genkey -v -keystore $HOME\cricscores-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias cricscores
```

It asks for two passwords and some name/org fields (the fields can be anything).

**Back up that `.jks` file and both passwords permanently.** If you lose them,
nobody who installed the app can ever receive an update — they would have to
uninstall and lose their saved matches. This is the one irreversible mistake in
the whole process.

## Step 2 — Put the project on GitHub

```powershell
git init
```

```powershell
git add -A
```

```powershell
git commit -m "CricScores: scoring fixes, accounts, join keys"
```

Create an empty repo at <https://github.com/new> (private is fine — Releases
are still downloadable by anyone you send the link to only if the repo is
public; for a private repo, people need access, so **choose public** if you
want a plain shareable link).

```powershell
git remote add origin https://github.com/YOURNAME/cricscores.git
```

```powershell
git push -u origin main
```

`.gitignore` already excludes `key.properties`, `*.jks` and `dart_defines.json`,
so no secret is pushed.

## Step 3 — Add the repository secrets

On GitHub: **Settings → Secrets and variables → Actions → New repository
secret**. Add these five:

| Secret | Value |
|---|---|
| `KEYSTORE_BASE64` | the keystore file, base64-encoded (command below) |
| `KEYSTORE_PASSWORD` | store password from step 1 |
| `KEY_PASSWORD` | key password from step 1 |
| `KEY_ALIAS` | `cricscores` |
| `SUPABASE_URL` | from `SUPABASE_SETUP.md` |
| `SUPABASE_ANON_KEY` | from `SUPABASE_SETUP.md` |

To get the base64 of the keystore:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("$HOME\cricscores-release.jks")) | Set-Clipboard
```

That copies it to your clipboard — paste straight into the secret.

If you skip the keystore secrets the build still runs, but signs with the debug
key. Fine for testing on your own phone, **not** for giving to other people.

## Step 4 — Build

Push to `main` and the APK builds automatically. Find it under the
**Actions** tab → the run → **Artifacts** → `cricscores-apk`.

To publish a proper download link:

```powershell
git tag v1.0.0
```

```powershell
git push origin v1.0.0
```

That creates a **Release** with the APK attached. The link to share looks like:

```
https://github.com/YOURNAME/cricscores/releases/latest
```

## Step 5 — What people do

1. Open that link on their Android phone.
2. Tap `app-release.apk`.
3. Android asks to allow installs from the browser — allow it once.
4. Play Protect warns about an unknown developer — "Install anyway".

There are **no automatic updates**. To update, you push a new tag and tell
people to download again. (An in-app update check is on the list in
`NEXT_STEPS.md` — it reads the latest tag from GitHub and prompts.)

---

## First build will not be clean — expect this

`flutter analyze` has **never run** on any of the work so far, because there is
no Flutter SDK here. The workflow runs it with `continue-on-error: true` so you
can see the full list rather than having the build stop at the first problem.

So: **the first Actions run is a to-do list, not a disaster.** Send me the
analyze output and I will clear it. Once it is clean, delete the two
`continue-on-error: true` lines so real problems stop the build.

---

## Alternative: build locally

Android SDK and Java are already here, so only Flutter is missing.

1. Download the Flutter SDK for Windows from
   <https://docs.flutter.dev/get-started/install/windows>
2. Extract to `C:\flutter` (the path this project already expects).
3. Add `C:\flutter\bin` to PATH.

```powershell
flutter doctor
```

```powershell
flutter build apk --release --dart-define-from-file=dart_defines.json
```

The APK lands in `build\app\outputs\flutter-apk\app-release.apk`.

I can walk through this and fix whatever `flutter doctor` reports — just say so.
