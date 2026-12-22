# CricScores — Bug & Error Analysis

> **STATUS (phase 1 applied).** All ten CRITICAL items and HIGH items 11-16 are
> fixed in code. Not yet verified by a build: the Flutter SDK is missing on this
> machine, so `flutter analyze` and `flutter test` could not be run. Treat this
> as "written and reviewed", not "proven green" — run the two commands in
> `NEXT_STEPS.md` before trusting it.
>
> Still open: #17 (LAN auth — superseded by the move to accounts + Supabase)
> and the MEDIUM / LOW tables.

Static review of `lib/` (44 files, ~33k lines) + Android build config.

> `flutter analyze` could **not** be run: the project's `.dart_tool/package_config.json` points at
> `C:/flutter`, which no longer exists on this machine. Everything below is from reading the source,
> so compile-level diagnostics (unused imports, dead nulls, etc.) are not covered.

---

## CRITICAL — wrong results / data loss

### 1. Match result names the WRONG team
`lib/engines/rule_engine.dart:219`

```dart
if (match.battingTeam?.id == team1.id) { battingFirst = team1; battingSecond = team2; }
else                                   { battingFirst = team2; battingSecond = team1; }
```

`startSecondInnings()` (`lib/providers/match_provider.dart:807-809`) **swaps** `battingTeam` and
`bowlingTeam`. By the time the match ends, `match.battingTeam` is the team batting **second**.
So `battingFirst` is assigned the chaser and `battingSecond` the first-batting side — every
result string is reversed.

*Repro:* Team A bats first, 150. Team B all out 120. String produced: `"Team B won by 30 runs"`.
Meanwhile `_completeMatch()` sets `winnerTeamId` to Team A — the banner and the stored winner contradict each other.
Affects the Super Over branch (lines 228-236) identically.

**Fix:** derive it from `bowlingTeam` at match end, or store a `battedFirstTeamId` on the match at toss time.

### 2. Points table / NRR inverted for every team
`lib/providers/tournament_provider.dart:275`

```dart
final bool team1BattedFirst = match.battingTeam?.id == team1.id;
```

Same inversion as #1. Each team is credited with the *opponent's* runs and overs, so
`totalRunsScored` / `totalRunsConceded` are swapped and **NRR comes out with the wrong sign** for
the entire tournament table.

### 3. Undo doesn't survive a reload — undone balls come back
`lib/providers/match_provider.dart:519` (`undoLastBall`)

`undoLastBall` removes the ball from the in-memory list and then calls `_db.updateMatch(match)`.
`updateMatch` (`lib/database/database_helper.dart:760-813`) only **upserts** balls — it never deletes.
The removed ball's row stays in the `balls` table.

`DatabaseHelper.deleteBall` and `DatabaseHelper.undoLastBall` exist (`database_helper.dart:1139,1151`)
but **are never called from anywhere**.

*Consequence:* reopen the match → the undone ball is back, score desyncs from the ball list.
Player-profile stats (which query `balls` directly, `database_helper.dart:1395+`) count undone balls permanently.

### 4. Starting a Super Over destroys the regular match
`lib/providers/match_provider.dart:852-877`, `lib/models/match.dart:151-158`

`startSuperOver()` backs the regular innings up into `regularInnings1Balls`, `regularInnings1Runs`, … then
clears the live fields. But those backup fields are:

- **not in `CricketMatch.toMap()`** (`match.dart:290-326`)
- **not in `fromMap()`** (`match.dart:329-393`)
- **not in `copyWith()`** (`match.dart:213-288`)
- **not in `_matchToRow()`** and there are no columns for them in the `matches` schema (`database_helper.dart:126-166`)
- **never read by any screen** — `grep regularInnings lib/` only matches the declaration and the two writes

They are write-only dead state. On top of that, `match.innings1Balls.clear()` (line 870) only clears memory —
the regular-match ball rows remain in the DB, so a reload replays them into the super-over innings.

**Net effect:** once a super over starts, the regular scorecard is unrecoverable, and after a reload the data is corrupt.

### 5. Strike rotation is computed from the wrong number
`lib/providers/match_provider.dart:360-361`

```dart
RuleEngine.shouldChangeStrike(effectiveRuns, overComplete, ...)
```

`effectiveRuns` already includes the wide/no-ball **+1 penalty** and the power-over / hit-box
**×2 multipliers** (`rule_engine.dart:30-35`). Two concrete wrong outcomes:

| Delivery | effectiveRuns | App does | Should do |
|---|---|---|---|
| Wide, batsmen don't run | 1 (odd) | **swaps strike** | no swap |
| No-ball, no runs off bat | 1 (odd) | **swaps strike** | no swap |
| Power over, 1 run run | 2 (even) | **no swap** | swap |
| Power over, 2 runs run | 4 (even) | no swap | no swap ✓ |

**Fix:** pass `baseRuns` (the runs physically run), not `effectiveRuns`.

### 6. Undo can put the same batsman at both ends
`lib/providers/match_provider.dart:663-666`

```dart
if (balls.isNotEmpty) { match.currentBatsmanStrikeId = balls.last.batsmanId; }
match.currentBowlerId = lastBall.bowlerId;
```

The striker is restored, the **non-striker never is**.

*Repro:* striker A, non-striker B. Ball scores 1 → swap → striker B, non-striker A.
Undo → `currentBatsmanStrikeId = A`, but `currentBatsmanNonStrikeId` is still `A`.
Both ends now hold the same player. The stored `Ball.nonStrikerId` is available and unused here.

The same method also never undoes the incoming batsman after a wicket — it sets the dismissed player
back to `batting` (line 553) while the replacement stays installed as striker/non-striker, leaving
three "batting" players.

### 7. Power-over wicket penalty inflates the score on undo
`lib/providers/match_provider.dart:288-296` vs `531-537`

Recording clamps: `innings1Runs += -5; if (innings1Runs < 0) innings1Runs = 0;`
Undo adds a flat `+5` back with no knowledge of the clamp.

*Repro:* score 3, wicket in a power over → 3−5 = −2 → clamped to **0**. Undo → 0+5 = **5**. Was 3.

### 8. Undo + re-score double-counts career stats
`lib/providers/match_provider.dart:684-686`, `1114`, `1182-1207`

`_completeMatch()` calls `_updateCareerStats()`, which writes `totalMatches += 1`, `totalRunsScored += …`
etc. straight to the `players` table. `undoLastBall` then sets `isMatchComplete = false` but **never
reverses those career writes**. Finish the match again → every career total, including `totalMatches`,
is counted twice.

(Also: `_updateCareerStats` is `async` but called un-awaited from the synchronous `_completeMatch`,
so it races with the `_db.updateMatch(match)` at `recordBall` line 500.)

### 9. Illegal balls get the wrong over number and a colliding ball number
`lib/providers/match_provider.dart:346-348`

```dart
overNumber: (totalLegalBalls - 1) ~/ 6,
ballNumber: isLegal ? ((totalLegalBalls - 1) % 6) + 1 : match.currentOverBalls,
```

- After over 0 completes, `innings1Overs == 6`. A wide as the first delivery of over 1 keeps
  `totalLegalBalls` at 6, so `overNumber = 5 ~/ 6 = 0` — **the wide is filed under the previous over**.
- For illegal balls `ballNumber` is set to `currentOverBalls`, i.e. the same number an earlier legal
  ball in that over already used — **duplicate `(overNumber, ballNumber)` keys**.

Loading orders by `innings, overNumber, ballNumber` (`database_helper.dart:1006`), so deliveries in an
over containing extras can come back **reordered**. It also breaks the `b.overNumber == currentOverNum`
checks in `deactivatePowerOver` (line 776) and the maiden detector.

### 10. Maidens are never counted
`lib/providers/match_provider.dart:386-395`

The maiden check reads `match.innings1Balls` / `innings2Balls` and requires `thisOverBalls.length == 6`.
But `recorded` is only appended to that list at **step 15, line 493** — after this check. The list holds at
most 5 balls of the current over, so the condition can never be true. `Player.maidens` stays 0 forever.

---

## HIGH

### 11. Last Man Standing: the wicket button does nothing
`lib/screens/scoring/scoring_screen.dart:426-431`

```dart
if (strikerPlayer == null || nonStrikerPlayer == null || bowlerId == null) return;
```

In Last Man Standing (`config.lastManStandingEnabled`) the non-striker is intentionally `null`
(that's exactly how `recordBall` detects it at line 356). So tapping **Wicket** silently returns —
you cannot dismiss the last man, and the innings can never end on wickets in that mode.

### 12. Penalty runs are never saved
`lib/providers/match_provider.dart:943-952`

`addPenalty` mutates `innings1Runs`/`innings2Runs` and calls `notifyListeners()` but **never
`_db.updateMatch`**. The penalty vanishes on reload. It also has no lower clamp, so a −5 can drive the
stored total negative (the `currentRuns` getter hides it on screen, but `target` and the chase logic use the raw value).

`startSecondInnings()` (line 797) has the same problem — no DB write at all, so an app restart between
innings loses the innings switch, the team swap and the stat reset.

### 13. Player of the Match is wrong on two counts
`lib/engines/rule_engine.dart:359-400`

- It scores from the **live** `p.runsScored` / `p.ballsFaced` / `p.wicketsTaken`, but
  `startSecondInnings` calls `_resetInningsStatsForTeam` on **both** teams
  (`match_provider.dart:823-824`), wiping innings-1 figures. The first innings is invisible to PoM.
- It adds `p.totalCatches * 10` and `p.totalRunOuts * 8` — those are **career** fields
  (incremented at `match_provider.dart:311,315`, never reset per match). A veteran with 40 career
  catches gets +400 and wins PoM for doing nothing.

### 14. Free hit is cancelled by a wide
`lib/providers/match_provider.dart:408`

```dart
_nextBallIsFreeHit = recorded.isNoBall;
```

By the Laws, a free hit **carries over** if the free-hit delivery is itself a wide or no-ball.
Here any non-no-ball delivery, a wide included, clears it.

### 15. Career bowling figures contradict live figures
`lib/providers/match_provider.dart:1157` vs `264-265`

Live scoring correctly excludes byes/leg-byes from `runsConceded`. `_updateCareerStats` adds
`ball.runsScored` for **every** ball to `bowlingRuns`, byes included. Career economy is inflated and
disagrees with the in-match scorecard.

### 16. Release APK is signed with the DEBUG keystore
`android/app/build.gradle.kts:36-39`

```kotlin
release { signingConfig = signingConfigs.getByName("debug") }
```

The `// TODO` is still there. A release build is signed with the shared Android debug key:
it cannot be uploaded to Play, it gets no update path, and anyone can strip and re-sign it.
There's also no `isMinifyEnabled` / `isShrinkResources`.

### 17. LAN server is unauthenticated
`lib/engines/lan_server.dart:71-135`

Binds `InternetAddress.anyIPv4:8484`, accepts **any** WebSocket connection, with no token, no pairing
and no origin check. Incoming frames are handed straight to `onMessage` (line 122), which
`lan_provider` routes into the scoring-control protocol (`transfer_accept`, `score_action`, …).
Any device on the same Wi-Fi can connect and speak that protocol.

Minimum fix: a session code shown on the host, required in `client_register`, and drop sockets that
don't present it before their first control message.

---

## MEDIUM

| # | Location | Issue |
|---|---|---|
| 18 | `lib/main.dart:75` | `/scorecard` route does `...currentMatch!` — null-check crash when navigated to with no arguments and no current match. |
| 19 | `lib/main.dart:92` | `settings.arguments as Player` — unchecked cast, `TypeError` on a bad/missing argument. |
| 20 | `lib/screens/match_setup/match_setup_screen.dart:1050` | `firstWhere` with no `orElse` → `StateError` if the team was deleted while the dropdown was open. **Note:** the similar hits in `playing_xi_screen.dart` were a false positive — they do have `orElse` on the following line. |
| 21 | `lib/database/database_helper.dart:324-340` | `_onUpgrade` runs the `oldVersion < 3` block **before** `oldVersion < 2`. Harmless today (different tables) but will break the next migration. |
| 22 | `lib/engines/rule_engine.dart:313` | `sorted[min(qualifySlots - 1, sorted.length - 1)]` → index `-1` / `RangeError` on an empty points table. |
| 23 | `lib/engines/rule_engine.dart:180-190` | NRR ignores the standard "team bowled out ⇒ count the full quota of overs" rule, and `tournament_provider.dart:316` excludes tied matches from NRR (real NRR includes them). |
| 24 | `lib/engines/rule_engine.dart:384` | `economy = runsConceded / oversBowled` where `oversBowled` is in `3.4` notation (3 overs 4 balls) — not a valid divisor. Same in `suggestBowler` (line 453), where `totalOversBowled` is in *balls*. |
| 25 | `lib/providers/match_provider.dart:356` | `isLastMan` is inferred from `currentBatsmanNonStrikeId == null`, but `retireHurt` (line 1002) also nulls it — a retire-hurt gap is misread as last-man-standing. |
| 26 | `lib/providers/match_provider.dart:671-681` | Undoing back into a *completed* power over leaves `currentOverIsPowerOver == false` (it was cleared at line 403), so re-scored balls lose the ×2. |
| 27 | `lib/screens/scoring/scoring_screen.dart:499` | Wicket balls are always built with `baseRuns: 0` — runs completed before a run-out cannot be recorded. |
| 28 | `lib/providers/match_provider.dart:183` | `recordBall` has no `if (match.isMatchComplete) return;` guard. |
| 29 | `lib/main.dart:47` | Root `Consumer<MatchProvider>` wraps `MaterialApp`, so every `notifyListeners()` (once per ball) rebuilds the entire app tree. Use a `Selector` on `isDarkMode`. |
| 30 | `lib/models/match.dart:213` | `CricketMatch.copyWith` silently drops all eight `regularInnings*` fields. Every `copyWith` during a super over wipes the backup. |
| 31 | `lib/models/*.dart` | `copyWith(x: null)` can't clear a field anywhere (`x ?? this.x` throughout) — e.g. `Ball.copyWith(wicketType: null)` at `match_provider.dart:219` is a **no-op**, so a disallowed free-hit wicket keeps its `wicketType`. |

## LOW / housekeeping

- `lib/engines/lan_server.dart:76` — `print()` in production (`avoid_print` lint).
- `lib/engines/lan_server.dart:85` — client id is `'client_${socket.hashCode}'`; hash codes aren't unique,
  so `sendToClient` can address the wrong device.
- `lib/engines/lan_client.dart:288-297` — `discoverServers()` TCP-scans the whole /24 and accepts any host
  with 8484 open as a CricScores server; slow and gives false positives.
- `pubspec.yaml:42` — `network_info_plus` is declared but **never imported** anywhere in `lib/`. Dead dependency.
  (If you do start using it for the Wi-Fi SSID, the manifest has no `ACCESS_FINE_LOCATION`, so it would return null on Android 8.1+.)
- `pubspec.yaml:2` / `README.md` — still the `"A new Flutter project."` template text.
- `pubspec.yaml:62-64` — `adaptive_icon_foreground` reuses the full `assets/icon.png` with no safe-zone padding;
  Android 8+ will crop it under the circular mask.
- `lib/models/player.dart:183` — `PlayerStatus.values[map['status'] as int]` throws on a null or out-of-range
  stored value; same for `WicketType.values[...]` at `ball.dart:181`.
- `database_helper.dart:245-246` — `balls.batsmanId`/`bowlerId` have FKs to `players(id)` with no
  `ON DELETE` rule; with `PRAGMA foreign_keys = ON` (line 30), deleting a player who has balls fails.
- `test/widget_test.dart` — the only test just pumps the app. None of the scoring rules above are covered.

---

## Suggested order of attack

1. **#1 + #2** — one shared root cause (`battingTeam` means "currently batting", not "batted first").
   Add `battedFirstTeamId` to `CricketMatch`, set it at the toss, and read it in both places.
2. **#3 + #4** — persistence. Call the existing `DatabaseHelper.deleteBall` from `undoLastBall`;
   add the `regularInnings*` columns (schema v4) or drop the fields and keep super-over balls in their
   own `innings` values (3/4) instead of clearing.
3. **#5 + #6 + #7 + #9** — scoring core. Make `recordBall`/`undoLastBall` a strict mirror pair,
   and consider rebuilding score/overs/stats from the ball list on undo instead of reversing arithmetic.
4. **#11** — Last Man Standing wicket entry.
5. **#16** — real release signing config before shipping any APK.
6. **#17** — pairing code on the LAN server.
