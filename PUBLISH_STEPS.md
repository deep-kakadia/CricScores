# Publishing to GitHub — your steps

Everything on this machine is ready: the repo is committed on `main`, 117
files, no secrets. These are the parts that need your GitHub account.

---

## 1. Create the repository

<https://github.com/new>

- **Name:** `cricscores`
- **Public** — Releases on a private repo are only downloadable by people you
  add as collaborators, so a public repo is what gives you a plain shareable
  link. Your code becomes readable; none of your keys are in it.
- **Do not** tick "Add a README", ".gitignore" or "license" — the repo already
  has them, and those options create a conflicting first commit.

## 2. Push

```powershell
git remote add origin https://github.com/YOURNAME/cricscores.git
```

```powershell
git push -u origin main
```

A browser window will ask you to sign in to GitHub the first time.

## 3. Add the build secrets

**Settings → Secrets and variables → Actions → New repository secret.**

| Name | Value |
|---|---|
| `KEYSTORE_BASE64` | the keystore, base64-encoded — command below |
| `KEYSTORE_PASSWORD` | from `KEYSTORE_PASSWORD.txt` |
| `KEY_PASSWORD` | the same value |
| `KEY_ALIAS` | `cricscores` |
| `SUPABASE_URL` | from `dart_defines.json` |
| `SUPABASE_ANON_KEY` | from `dart_defines.json` |

To copy the keystore as base64 straight to your clipboard:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("D:\APK\Cricket\cricscores-release.jks")) | Set-Clipboard
```

These secrets let GitHub build and sign the APK for you. They are encrypted,
not visible in logs, and not readable by anyone who browses the repo.

## 4. Publish a release

```powershell
git tag v1.0.0
```

```powershell
git push origin v1.0.0
```

That triggers the workflow in `.github/workflows/build-apk.yml`, which builds
the signed APK and attaches it to a Release. Takes about 5–10 minutes; watch it
under the **Actions** tab.

Your shareable link is then:

```
https://github.com/YOURNAME/cricscores/releases/latest
```

## 5. Turn on in-app update checking

Once the repo exists, add your repository to `dart_defines.json`:

```json
{
  "SUPABASE_URL": "...",
  "SUPABASE_ANON_KEY": "...",
  "UPDATE_REPO": "YOURNAME/cricscores"
}
```

Add `UPDATE_REPO` as a repository secret too, and tell me — I need to add it to
the workflow's build command, which currently only passes the Supabase values.

After that, Settings → Check for updates inside the app reads your Releases
page and offers the new APK whenever you publish one.

---

## Releasing a new version later

1. Bump `version:` in `pubspec.yaml` and `currentVersion` in
   `lib/services/update_service.dart` — they must match, or the app will not
   realise an update exists.
2. Commit and push.
3. Tag it (`git tag v1.0.1`, `git push origin v1.0.1`).

Existing users get prompted by the update check.
