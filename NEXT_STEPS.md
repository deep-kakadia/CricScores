# CricScores — where things stand

## BUILD STATUS: verified

Flutter 3.41.9 is installed at `D:\flutter`. As of the last run:

```
flutter analyze   0 errors, 40 warnings (all pre-existing dead code)
flutter test      40/40 passing
flutter build apk SUCCESS - 58.5 MB
```

APK: `build\app\outputs\flutter-apk\app-release.apk`

**That APK is DEBUG-SIGNED and must not be given to anyone.** There is no
`android/key.properties` yet, so the build fell back to the shared Android
debug key. Install it on your own phone to try it; create the keystore
(`RELEASE_GUIDE.md` step 1) before distributing.

### Toolchain — important

The project is **pinned to Flutter 3.41.9** and must stay there for now.

Flutter 3.50+ requires Android Gradle Plugin 9. The plugins this app depends on
(`share_plus`, `sqflite`, `path_provider`) still apply the standalone
`kotlin-android` plugin, which AGP 9 refuses to load, and they do not declare
`compileSdk`, which AGP 9 requires. Upgrading Flutter without first upgrading
those plugins breaks the Android build completely. The GitHub Actions workflow
is pinned to the same version.

Working combination: Flutter 3.41.9 / Dart 3.11.5 / Gradle 8.14 / AGP 8.11.1 /
Kotlin 2.2.20 / Java 21.

`network_info_plus` was removed — it was never imported anywhere, and it was
the first thing to break the build under AGP 9.

## 1. Verify after any change

```powershell
$env:PATH="D:\flutter\bin;$env:PATH"; flutter analyze
```

```powershell
$env:PATH="D:\flutter\bin;$env:PATH"; flutter test
```

```powershell
$env:PATH="D:\flutter\bin;$env:PATH"; flutter build apk --release
```

## 2. What changed in phase 1

**Schema is now version 4.** The migration is additive and back-fills existing
rows, so installed copies upgrade in place rather than losing data.

| Area | Change |
|---|---|
| `battedFirstTeamId` | New field on the match, pinned at creation. Result strings, the winner, tournament NRR and the scorecard's innings labels all read this now instead of `battingTeam` (which flips at the innings break and was naming the wrong team everywhere). |
| Super over | Regular innings are preserved: new `regularInnings*` columns, and deliveries carry `superOverNumber` so super-over and regular balls stop overwriting each other. The scorecard reads the regular data while a super over is on. |
| Undo | Rewritten. The innings is now **replayed from the ball list** instead of each stat being reversed by hand, and the removed row is deleted from the `balls` table via `updateMatchAndPruneBalls`. Fixes the reappearing ball, the same batsman at both ends, and the power-over +5 inflation. |
| Strike rotation | Driven by runs actually run, not by the scored total. A plain wide or no-ball no longer swaps the strike; a single in a power over now does. |
| Ball numbering | Over number is computed before the counters move, so an extra is no longer filed under the previous over. Ball loading is ordered by `timestamp`. |
| Maidens | The current ball is included in the check, so maidens are counted at all. |
| Career stats | Applied once, tracked by a persisted `careerStatsApplied` flag, and reversed on undo. Byes/leg-byes no longer charged to the bowler. |
| Player of the Match | Computed from both innings' balls, with this match's catches and run-outs rather than career totals. |
| Free hit | Carries over when the free-hit delivery is itself a wide. |
| Last Man Standing | The Wicket button works; `WicketDialog` accepts a null non-striker. |
| Persistence | `addPenalty`, `startSecondInnings`, `startSuperOver` and `declareMatchTied` now save. |
| Crashes | `/scorecard` and `/player-profile` no longer crash on a missing argument. |
| Release build | Real signing config, minify + resource shrinking enabled. |

## 3. Release signing — one-time setup

Create the keystore and **back it up somewhere you will still have in 5 years**.
If you lose it, nobody who installed the app can ever receive an update.

```powershell
keytool -genkey -v -keystore $HOME\cricscores-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias cricscores
```

Then copy `android/key.properties.example` to `android/key.properties` and fill
in the four values. That file is gitignored, along with `*.jks`.

```powershell
flutter build apk --release
```

The APK lands in `build\app\outputs\flutter-apk\app-release.apk`.

## 4. Distribution without the Play Store

GitHub Releases, free:

1. Push the project to a GitHub repo.
2. Create a release, tag it `v1.0.0`, attach `app-release.apk`.
3. Share the release page link.

Installers must allow "Install unknown apps" for their browser once, and tap
through a Play Protect warning. There are **no automatic updates** — an in-app
update check is on the list below.

## 5. Still to build

Ordered as agreed:

1. ~~**Accounts**~~ — DONE
2. ~~**Internet live scoring**~~ — DONE
3. ~~**Animated live screen**~~ — DONE
4. ~~**PDF scorecard export**~~ — DONE
5. ~~**Wagon wheel**~~ — DONE
6. ~~**Saved-team squad loading**~~ — DONE (was a real bug)
7. ~~**Ball-level editing**~~ — DONE. Long-press any delivery in the current
   over on the scoring screen to correct or remove it; the innings is
   renumbered and recalculated.
8. ~~**Backup / restore**~~ — DONE. Settings -> Your data. Export shares a JSON
   file; restore replaces everything after showing what is in the file.
9. ~~**In-app update check**~~ — DONE. Settings -> Check for updates. Needs
   `--dart-define=UPDATE_REPO=owner/name` at build time, otherwise it reports
   that updates are not configured rather than contacting anything.
10. ~~**No-result / abandoned matches**~~ — DONE. "Abandon" on the scoring
    screen. One point each in a tournament, excluded from NRR.
11. ~~**Small-phone UI pass**~~ — home grid is responsive (3 columns on a
    tablet, relaxed aspect ratio under 400pt), action labels wrap, scoring
    action buttons cannot overflow. Auth, join, viewer and wagon wheel screens
    were built responsive.

## 6. Known gaps not yet addressed

- LAN server still has no authentication (#17). It becomes moot once live
  scoring moves to Supabase with accounts; until then, treat it as
  "anyone on the same Wi-Fi can connect".
- NRR still ignores the "all out ⇒ full quota of overs" rule and excludes ties.
- `network_info_plus` is still an unused dependency.
- The MEDIUM and LOW tables in `BUG_REPORT.md` are untouched.

---

## Supabase: live and verified (22 Dec 2026)

Project `<your-project-ref>`, region eu-west-1. Config lives in
`dart_defines.json` (gitignored).

Verified end to end against the real project:

| Check | Result |
|---|---|
| Sign up with a username | pass |
| Sign in | pass |
| Profile row auto-created by trigger | pass |
| Scorer publishes a match | pass |
| Scorer pushes a ball | pass |
| Viewer reads WITHOUT the key | correctly blocked |
| Viewer redeems the key | pass |
| Viewer reads after joining | pass |
| Viewer tries to EDIT the match | correctly blocked |
| Wrong key | correctly returns nothing |

### Two bugs the live testing caught

Both were in the SQL, both looked correct on the page, and both only failed
when the real flow was exercised:

1. **Missing table grants.** Policies decide which ROWS a role may touch;
   grants decide whether it may run the statement on the table at all. A
   request must pass both. Without the grants a user signed in fine and then
   could read nothing — `42501 permission denied`. Fixed in `04_grants.sql`
   and folded back into 01 and 02.

2. **Infinite recursion between policies.** `live_matches`' policy queried
   `live_viewers`, whose policy queried `live_matches`. RLS applies to tables
   referenced inside a policy, so the two triggered each other —
   `42P17 infinite recursion`, HTTP 500 on every live read and write. Fixed in
   `05_fix_policy_recursion.sql` by moving both membership checks into
   SECURITY DEFINER helpers, and folded back into 02.

Run order for a fresh project: 01, 02, 04, 05. (03 is an optional alternative
to the dashboard's "Confirm email" toggle and is not needed if that is off.)

### Test accounts to delete

`zz_clitest`, `zz_scorer_*`, `zz_viewer_*` in Authentication -> Users.
Deleting the user cascades to their live matches, balls and viewer rows.

---

## Release signing (22 Dec 2026)

The APK is now signed with a real release key, not the debug key.

```
Keystore : D:\APK\Cricket\cricscores-release.jks
Alias    : cricscores
Password : see KEYSTORE_PASSWORD.txt (gitignored)
Validity : 10,000 days (~27 years)
SHA-256  : 10:E1:09:F1:47:6B:8B:85:E6:C0:91:87:5B:F7:CD:AA:
           45:4B:3B:85:5F:56:7F:20:87:D7:47:DD:02:BA:09:F2
```

**Back up the .jks file and the password somewhere permanent.** Android
identifies an app by its signing key. Lose this and you can never publish an
update that existing users can install — they would have to uninstall (losing
their saved matches) and start again. There is no recovery process.

`android/key.properties`, `*.jks`, `KEYSTORE_PASSWORD.txt` and
`dart_defines.json` are all gitignored.

### Gotcha for future reference

The first signed build failed with "keystore password was incorrect". The cause
was PowerShell's `Out-File -Encoding utf8`, which writes a UTF-8 BOM
(`EF BB BF`); reading the file back prefixed those bytes to the password. Write
password files with `printf` or `-Encoding ascii`, never `Out-File -Encoding utf8`.

---

## Published (22 Dec 2026)

Repository: https://github.com/deep-kakadia/CricScores
Release:    https://github.com/deep-kakadia/CricScores/releases/latest

v1.0.0 built and signed by GitHub Actions, verified against the local keystore:

```
Signer DN      : CN=CricScores, O=CricScores, C=IN
Signer SHA-256 : 10e109f1476b8b85e6c091875bf7cdaa454b3b855f567f2087d747dd02ba09f2
APK size       : 59.0 MB
```

### Gotcha: GITHUB_TOKEN is read-only by default

The first tag build compiled and signed the APK correctly, then failed on
"Publish release". New repositories give GITHUB_TOKEN read-only scope, so
creating a Release is denied. Fixed by adding to the workflow:

```yaml
permissions:
  contents: write
```

It only shows up on a tag push, because that is the one step a branch build
skips.

### Shipping an update

1. Bump `version:` in `pubspec.yaml` AND `currentVersion` in
   `lib/services/update_service.dart` — they must match or the in-app check
   will not notice the new version.
2. Commit, push.
3. `git tag v1.0.1` then `git push origin v1.0.1`.

Actions builds, signs and publishes it. Existing users are prompted by
Settings -> Check for updates.
