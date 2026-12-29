# CricScores

Cricket scoring for club and gully matches. Works without a signal, shares live
over the internet when there is one.

## Download

Latest APK: **[Releases](../../releases/latest)** → `app-release.apk`

Android will ask you to allow installing from your browser, and Play Protect
will warn about an unknown developer — both are expected outside the Play
Store. Needs Android 7.0 or newer.

## What it does

**Scoring**
- Ball-by-ball with extras, free hits, power overs, hit boxes, super overs
- Last Man Standing, custom squad sizes, bowler limits
- Undo, and long-press any delivery in the over to correct or remove it
- Penalty runs, retirements, substitutions, abandoned matches

**Scorecards**
- Live score, full scorecard, squads, over-by-over, graphs, commentary
- Ball map, wagon wheel, win probability, partnerships, run charts
- Player of the match, career stats, player profiles
- Export the whole scorecard as a PDF

**Tournaments**
- Groups and knockouts, fixtures generated automatically
- Points table with net run rate, qualification scenarios

**Live sharing**
- Each match gets an 8-character key (`5Y7T - 316Y`)
- Viewers enter the key and watch from anywhere, with the full scorecard
- Also works over local Wi-Fi at grounds with no mobile signal

**Everything else**
- Works entirely offline; matches live in a local database
- No login: a phone registers itself quietly the first time it shares or watches online
- Back up and restore all your data

## Building it yourself

Needs **Flutter 3.41.9**. Newer versions will not build the Android app — see
the toolchain note in `NEXT_STEPS.md`.

```bash
flutter pub get
flutter test
flutter build apk --release
```

Online live scoring needs a Supabase project. Without one the app still
builds and runs, just fully local. See `SUPABASE_SETUP.md`.

```bash
flutter build apk --release --dart-define-from-file=dart_defines.json
```

## Project notes

| File | What it covers |
|---|---|
| `NEXT_STEPS.md` | Build status, toolchain pin, what is done and what is not |
| `SUPABASE_SETUP.md` | Setting up online live scoring |
| `RELEASE_GUIDE.md` | Signing and publishing |
| `BUG_REPORT.md` | The original audit this work started from |
| `supabase/*.sql` | Database schema, run in order 01, 02, 04, 05 |

Built with Flutter. Local storage is SQLite; the optional backend is Supabase.
