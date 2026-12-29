import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ball.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../models/team.dart';
import '../engines/rule_engine.dart';
import '../engines/commentary_engine.dart';
import '../database/database_helper.dart';
import '../utils/join_key.dart';

class MatchProvider extends ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper.instance;

  CricketMatch? _currentMatch;
  List<CricketMatch> _matches = [];
  bool _isDarkMode = false;

  // Tracks whether the next delivery is a free hit (set after a no-ball).
  bool _nextBallIsFreeHit = false;

  // Tracks the bowler id of the previous over so consecutive-over rule applies.
  String? _lastOverBowlerId;

  // Tracks bowler overs for bowler-limit enforcement: bowlerId -> balls bowled.
  final Map<String, int> _bowlerBallsMap = {};


  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------
  CricketMatch? get currentMatch => _currentMatch;
  List<CricketMatch> get matches => List.unmodifiable(_matches);
  bool get isDarkMode => _isDarkMode;

  // Current innings data --
  int get currentRuns {
    if (_currentMatch == null) return 0;
    final runs = _currentMatch!.currentInnings == 1
        ? _currentMatch!.innings1Runs
        : _currentMatch!.innings2Runs;
    return runs < 0 ? 0 : runs; // Option A: never show negative
  }

  int get currentWickets {
    if (_currentMatch == null) return 0;
    return _currentMatch!.currentInnings == 1
        ? _currentMatch!.innings1Wickets
        : _currentMatch!.innings2Wickets;
  }

  int get currentOvers {
    if (_currentMatch == null) return 0;
    return _currentMatch!.currentInnings == 1
        ? _currentMatch!.innings1Overs
        : _currentMatch!.innings2Overs;
  }

  String get currentOversFormatted {
    final totalBalls = currentOvers;
    final overs = totalBalls ~/ 6;
    final balls = totalBalls % 6;
    return '$overs.$balls';
  }

  List<Ball> get currentBalls {
    if (_currentMatch == null) return [];
    return _currentMatch!.currentInnings == 1
        ? List.unmodifiable(_currentMatch!.innings1Balls)
        : List.unmodifiable(_currentMatch!.innings2Balls);
  }

  Player? get striker {
    if (_currentMatch == null) return null;
    final id = _currentMatch!.currentBatsmanStrikeId;
    if (id == null) return null;
    return _findPlayerById(id);
  }

  Player? get nonStriker {
    if (_currentMatch == null) return null;
    final id = _currentMatch!.currentBatsmanNonStrikeId;
    if (id == null) return null;
    return _findPlayerById(id);
  }

  Player? get currentBowler {
    if (_currentMatch == null) return null;
    final id = _currentMatch!.currentBowlerId;
    if (id == null) return null;
    return _findPlayerById(id);
  }

  double get currentRunRate {
    return RuleEngine.calculateCRR(currentRuns, currentOvers);
  }

  double get requiredRunRate {
    if (_currentMatch == null || _currentMatch!.currentInnings != 2) {
      return 0.0;
    }
    return RuleEngine.calculateRRR(runsNeeded, ballsRemaining);
  }

  int get target {
    if (_currentMatch == null) return 0;
    return RuleEngine.calculateTarget(_currentMatch!.innings1Runs);
  }

  int get runsNeeded {
    if (_currentMatch == null || _currentMatch!.currentInnings != 2) return 0;
    final needed = target - _currentMatch!.innings2Runs;
    return needed > 0 ? needed : 0;
  }

  int get ballsRemaining {
    if (_currentMatch == null) return 0;
    final totalBalls = _currentMatch!.isSuperOver
        ? 6
        : _currentMatch!.config.totalOvers * 6;
    final bowled = _currentMatch!.currentInnings == 1
        ? _currentMatch!.innings1Overs
        : _currentMatch!.innings2Overs;
    final remaining = totalBalls - bowled;
    return remaining > 0 ? remaining : 0;
  }

  bool get isFreeHit => _nextBallIsFreeHit;

  /// Who bowled the previous over, so the same bowler is not suggested twice
  /// in a row. Rebuilt from the ball log when a match is resumed, which
  /// `currentBowlerId` alone cannot do.
  String? get lastOverBowlerId => _lastOverBowlerId;

  bool get isPowerOverActive {
    return _currentMatch?.currentOverIsPowerOver ?? false;
  }

  // ---------------------------------------------------------------------------
  // Match CRUD
  // ---------------------------------------------------------------------------

  Future<void> createMatch(CricketMatch match) async {
    _currentMatch = match;
    _currentMatch!.innings1Status = InningsStatus.inProgress;
    // Pin who batted first while it is still unambiguous. Everything that
    // reports a result or computes NRR reads this, never battingTeam.
    _currentMatch!.battedFirstTeamId ??= match.battingTeam?.id;
    // Every match gets a join key at creation, so it can be shared before a
    // ball is bowled rather than only once scoring starts.
    // A fixture already has one, which may have been handed out, so keep it.
    _currentMatch!.joinKey ??= (await _db.getMatch(match.id))?.joinKey ??
        JoinKey.generateUnique(await _db.getUsedJoinKeys());
    _nextBallIsFreeHit = false;
    _lastOverBowlerId = null;
    _bowlerBallsMap.clear();

    // Set initial batsmen status
    if (_currentMatch!.currentBatsmanStrikeId != null) {
      final s = _findPlayerById(_currentMatch!.currentBatsmanStrikeId!);
      if (s != null) {
        s.status = PlayerStatus.batting;
        s.isOnStrike = true;
      }
    }
    if (_currentMatch!.currentBatsmanNonStrikeId != null) {
      final ns = _findPlayerById(_currentMatch!.currentBatsmanNonStrikeId!);
      if (ns != null) {
        ns.status = PlayerStatus.batting;
        ns.isOnStrike = false;
      }
    }

    await _db.insertMatch(_currentMatch!);
    _matches
      ..removeWhere((m) => m.id == match.id)
      ..insert(0, _currentMatch!);
    notifyListeners();
  }

  Future<void> loadMatch(String matchId) async {
    final match = await _db.getMatch(matchId);
    if (match != null) {
      _currentMatch = match;
      _rebuildTransientState();
      notifyListeners();
    }
  }

  Future<void> loadAllMatches() async {
    _matches = await _db.getAllMatches();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Core Scoring  --  recordBall
  // ---------------------------------------------------------------------------

  Future<void> recordBall(Ball ball) async {
    if (_currentMatch == null) return;
    final match = _currentMatch!;
    // Nothing more can be scored once the match is decided; without this a
    // stray tap after the winning run could push the score past the result.
    if (match.isMatchComplete) return;
    // Nor once this innings is over: the scorer must start the next one first.
    final inningsStatus =
        match.currentInnings == 1 ? match.innings1Status : match.innings2Status;
    if (inningsStatus == InningsStatus.completed) return;
    final config = match.config;

    // Determine if this delivery is an extra.
    final bool isExtra = ball.isWide || ball.isNoBall || ball.isLegBye || ball.isBye;

    // 1. Calculate effective runs via RuleEngine.
    final int effectiveRuns = RuleEngine.calculateRuns(
      baseRuns: ball.baseRuns,
      isPowerOver: match.currentOverIsPowerOver,
      isHitBox: ball.isHitBox,
      extrasEnabled: config.extrasEnabled,
      isExtra: isExtra,
      isWide: ball.isWide,
      isNoBall: ball.isNoBall,
    );

    // Copy ball with computed data + non-striker ID.
    Ball recorded = ball.copyWith(
      runsScored: effectiveRuns,
      isPowerOver: match.currentOverIsPowerOver,
      isFreeHit: _nextBallIsFreeHit,
      matchId: match.id,
      nonStrikerId: match.currentBatsmanNonStrikeId ?? '',
      innings: match.currentInnings,
    );

    // 2. Drop a dismissal the Laws do not allow on this kind of delivery.
    if (recorded.isWicket && !RuleEngine.isWicketAllowed(recorded)) {
      recorded = recorded.withoutWicket();
    }

    // Determine if the ball is legal.
    final bool isLegal = RuleEngine.isLegalBall(recorded);

    // 3-4. Batter and bowler figures.
    final Player? batsman = _findPlayerById(recorded.batsmanId);
    final Player? bowler = _findPlayerById(recorded.bowlerId);
    _creditBall(recorded, batsman, bowler);

    // 5. Update match score.
    if (match.currentInnings == 1) {
      match.innings1Runs += effectiveRuns;
    } else {
      match.innings2Runs += effectiveRuns;
    }

    // Handle power-over wicket penalty (-5 runs).
    //
    // Deliberately NOT clamped to 0 here. Clamping on the way in while undo
    // refunded a flat +5 on the way out corrupted the score: 3 runs, wicket in
    // a power over -> clamped to 0 -> undo -> 5. The stored total stays exact
    // and the `currentRuns` getter clamps for display instead.
    if (recorded.isWicket && match.currentOverIsPowerOver) {
      final penalty = RuleEngine.calculateWicketPenalty(isPowerOver: true);
      if (match.currentInnings == 1) {
        match.innings1Runs += penalty; // penalty is -5
      } else {
        match.innings2Runs += penalty;
      }
    }

    // Handle wicket -- update out batsman status.
    if (recorded.isWicket) {
      final outId = recorded.outBatsmanId ?? recorded.batsmanId;
      final outPlayer = _findPlayerById(outId);
      if (outPlayer != null) {
        outPlayer.status = PlayerStatus.out;
        outPlayer.isOnStrike = false;
      }

      _creditFielders(recorded, 1);

      if (match.currentInnings == 1) {
        match.innings1Wickets += 1;
      } else {
        match.innings2Wickets += 1;
      }
    }

    // 6. Increment legal ball count.
    //
    // The over/ball number is worked out BEFORE the counters move, from the
    // balls already bowled. The old code derived it afterwards as
    // `(totalLegalBalls - 1) ~/ 6`, which filed the first extra of an over
    // under the PREVIOUS over, and gave extras a ballNumber that collided with
    // a legal delivery in the same over.
    final int legalBallsBefore = match.currentInnings == 1
        ? match.innings1Overs
        : match.innings2Overs;
    final int overNumberForBall = legalBallsBefore ~/ 6;
    // Position within the over, counting from 1. An extra takes the number of
    // the delivery it will be re-bowled as (a wide before the 3rd legal ball is
    // "x.3"), which is how scorecards read. Two deliveries can therefore share
    // a number, so nothing may rely on it for ordering — the ball list and the
    // `timestamp` column carry the true order.
    final int ballNumberForBall = (legalBallsBefore % 6) + 1;

    if (isLegal) {
      match.currentOverBalls += 1;
      if (match.currentInnings == 1) {
        match.innings1Overs += 1;
      } else {
        match.innings2Overs += 1;
      }

      // Track bowler balls for limit tracking + update oversBowled live.
      if (bowler != null) {
        _bowlerBallsMap[bowler.id] = (_bowlerBallsMap[bowler.id] ?? 0) + 1;
        final bowlerLegalBalls = _bowlerBallsMap[bowler.id]!;
        bowler.oversBowled = _ballsToOvers(bowlerLegalBalls);
      }
    }

    // Assign over/ball numbers to the recorded ball.
    recorded = recorded.copyWith(
      overNumber: overNumberForBall,
      ballNumber: ballNumberForBall,
      superOverNumber: match.isSuperOver ? match.superOverCount : 0,
    );

    // 7. Check if over is complete.
    final bool overComplete = RuleEngine.isOverComplete(match.currentOverBalls);

    // 8. Handle strike rotation.
    // Last Man Standing: solo batsman always stays on strike
    final bool isLastMan = match.config.lastManStandingEnabled &&
        match.currentBatsmanNonStrikeId == null;

    // Strike is decided by the runs the batsmen actually RAN, not by the runs
    // added to the total. effectiveRuns includes the wide/no-ball +1 penalty
    // (nobody runs that) and the power-over/hit-box doubling (which does not
    // move anyone), so using it made a plain wide swap the strike and a single
    // off a power-over ball fail to.
    final int runsRun = RuleEngine.runsRunByBatsmen(recorded);

    // The same rule covers a run out with completed runs. The scorer can still
    // say who faces next; see [setCrease].
    if (RuleEngine.shouldChangeStrike(runsRun, overComplete,
        isLastManStanding: isLastMan)) {
      _swapStrikeInternal();
    }

    // 9. Over completion housekeeping.
    if (overComplete) {
      // Update bowler overs.
      if (bowler != null) {
        final bowlerLegalBalls = _bowlerBallsMap[bowler.id] ?? 0;
        bowler.oversBowled = _ballsToOvers(bowlerLegalBalls);

        // `recorded` joins the innings list further down, so add it here.
        final soFar = match.currentInnings == 1
            ? match.innings1Balls
            : match.innings2Balls;
        if (RuleEngine.isMaiden([
          ...soFar.where((b) => b.overNumber == recorded.overNumber),
          recorded,
        ])) {
          bowler.maidens += 1;
        }
      }

      _lastOverBowlerId = recorded.bowlerId;
      match.currentOverBalls = 0;

      // Deactivate power over at end of over (power over lasts one over).
      if (match.currentOverIsPowerOver) {
        match.currentOverIsPowerOver = false;
      }
    }

    // 10. Is the next ball a free hit?
    _nextBallIsFreeHit = RuleEngine.isNextBallFreeHit(recorded);

    // 11. Check super-over completion (2 wickets or 6 legal balls).
    if (match.isSuperOver) {
      final wickets = match.currentInnings == 1
          ? match.innings1Wickets
          : match.innings2Wickets;
      final balls = match.currentInnings == 1
          ? match.innings1Overs
          : match.innings2Overs;
      if (RuleEngine.isSuperOverComplete(wickets, balls)) {
        _completeCurrentInnings();
      }
    }

    // 12. Check innings completion.
    if (!match.isMatchComplete) {
      final wickets = match.currentInnings == 1
          ? match.innings1Wickets
          : match.innings2Wickets;
      final ballsBowled = match.currentInnings == 1
          ? match.innings1Overs
          : match.innings2Overs;
      final totalBallsInInnings =
          match.isSuperOver ? 6 : config.totalOvers * 6;
      final maxWickets = match.isSuperOver ? 2 : config.playersPerTeam - 1;

      final inningsComplete = RuleEngine.isInningsComplete(
        wickets: wickets,
        maxWickets: maxWickets,
        ballsBowled: ballsBowled,
        totalBalls: totalBallsInInnings,
        lastManStanding: config.lastManStandingEnabled && !match.isSuperOver,
      );

      if (inningsComplete) {
        _completeCurrentInnings();
      }

      // 13. Check if chasing team has won (2nd innings only).
      if (match.currentInnings == 2 && !match.isMatchComplete) {
        if (RuleEngine.hasChasingTeamWon(
            match.innings2Runs, target)) {
          _completeMatch();
        }
      }
    }

    // 14. Generate commentary.
    final batsmanName = batsman?.name ?? 'Batsman';
    final bowlerName = bowler?.name ?? 'Bowler';
    String? outBatsmanName;
    String? caughtByName;
    String? runOutByName;
    if (recorded.isWicket) {
      final outId = recorded.outBatsmanId ?? recorded.batsmanId;
      outBatsmanName = _findPlayerById(outId)?.name ?? 'Batsman';
      if (recorded.caughtById != null) {
        caughtByName = _findPlayerById(recorded.caughtById!)?.name;
      }
      if (recorded.runOutById != null) {
        runOutByName = _findPlayerById(recorded.runOutById!)?.name;
      }
    }

    final commentary = CommentaryEngine.generate(
      batsmanName: batsmanName,
      bowlerName: bowlerName,
      runs: effectiveRuns,
      shotZone: recorded.shotZone,
      isWide: recorded.isWide,
      isNoBall: recorded.isNoBall,
      isWicket: recorded.isWicket,
      wicketType: recorded.wicketType,
      caughtByName: caughtByName,
      runOutByName: runOutByName,
      outBatsmanName: outBatsmanName,
      isFreeHit: recorded.isFreeHit,
      isPowerOver: recorded.isPowerOver,
      isHitBox: recorded.isHitBox,
    );

    recorded = recorded.copyWith(commentary: commentary);

    // 15. Add ball to the innings list.
    if (match.currentInnings == 1) {
      match.innings1Balls.add(recorded);
    } else {
      match.innings2Balls.add(recorded);
    }

    // The dismissed batter leaves straight away. That end stays empty until
    // someone is chosen, so an interrupted match knows it needs a batter.
    final outId = recorded.dismissedId;
    if (outId != null) {
      if (match.currentBatsmanStrikeId == outId) {
        match.currentBatsmanStrikeId = recorded.newBatsmanId;
      } else if (match.currentBatsmanNonStrikeId == outId) {
        match.currentBatsmanNonStrikeId = recorded.newBatsmanId;
      }
      // Last Man Standing: nobody left to come in, so the survivor bats alone.
      if (config.lastManStandingEnabled &&
          !match.isSuperOver &&
          match.currentBatsmanStrikeId == null &&
          RuleEngine.getAvailableBatsmen(match.battingTeam?.playingXI ?? [])
              .isEmpty) {
        match.currentBatsmanStrikeId = match.currentBatsmanNonStrikeId;
        match.currentBatsmanNonStrikeId = null;
      }
    }

    // 16. Save to database.
    await _db.updateMatch(match);

    // 17. Notify listeners.
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Undo Last Ball
  // ---------------------------------------------------------------------------

  List<Ball> _inningsBalls(CricketMatch match) =>
      match.currentInnings == 1 ? match.innings1Balls : match.innings2Balls;

  /// Removes the most recent delivery and puts everything back exactly as it
  /// stood before that ball was bowled.
  Future<void> undoLastBall() async {
    final match = _currentMatch;
    if (match == null) return;
    final balls = _inningsBalls(match);
    if (balls.isEmpty) return;

    final penalties = _penaltyRuns(match, balls);
    await _reopenMatch(match);

    final removed = balls.removeLast();
    _creditFielders(removed, -1);
    _restoreCreaseBefore(match, removed);
    _rebuildInnings(match, penalties);

    // Persist AND drop the removed row, otherwise the next load replays it.
    await _db.updateMatchAndPruneBalls(match);
    notifyListeners();
  }

  /// Replaces a delivery already in the current innings.
  ///
  /// Undo only reaches the last ball, but mistakes are usually spotted later
  /// ("that four was byes"). The score is rebuilt from the ball list, so
  /// correcting a ball in place is safe. Who is batting now is left alone
  /// unless the last ball itself was corrected.
  Future<void> editBall(String ballId, Ball replacement) async {
    final match = _currentMatch;
    if (match == null) return;
    final balls = _inningsBalls(match);
    final index = balls.indexWhere((b) => b.id == ballId);
    if (index == -1) return;
    final original = balls[index];

    final penalties = _penaltyRuns(match, balls);
    await _reopenMatch(match);

    // Same run rules the scorer would have had, power over included.
    var edited = replacement.copyWith(
      id: original.id,
      matchId: match.id,
      innings: original.innings,
      superOverNumber: original.superOverNumber,
      isPowerOver: original.isPowerOver,
      isFreeHit: original.isFreeHit,
      timestamp: original.timestamp,
      runsScored: RuleEngine.calculateRuns(
        baseRuns: replacement.baseRuns,
        isPowerOver: original.isPowerOver,
        isHitBox: replacement.isHitBox,
        extrasEnabled: match.config.extrasEnabled,
        isExtra: replacement.isWide ||
            replacement.isNoBall ||
            replacement.isLegBye ||
            replacement.isBye,
        isWide: replacement.isWide,
        isNoBall: replacement.isNoBall,
      ),
    );
    if (!edited.isWicket || !RuleEngine.isWicketAllowed(edited)) {
      edited = edited.withoutWicket();
    }

    _creditFielders(original, -1);
    _creditFielders(edited, 1);
    balls[index] = edited;
    // Turning a wide into a fair ball moves every later ball along by one.
    _renumberInnings(balls);

    if (index == balls.length - 1) {
      _restoreCreaseBefore(match, edited);
      _applyCreaseAfter(match, edited, balls);
    }
    _rebuildInnings(match, penalties);
    _finishIfDecided(match);
    await _db.updateMatchAndPruneBalls(match);
    notifyListeners();
  }

  /// Removes any delivery from the current innings, not just the last one.
  Future<void> deleteBall(String ballId) async {
    final match = _currentMatch;
    if (match == null) return;
    final balls = _inningsBalls(match);
    final index = balls.indexWhere((b) => b.id == ballId);
    if (index == -1) return;
    if (index == balls.length - 1) return undoLastBall();

    final penalties = _penaltyRuns(match, balls);
    await _reopenMatch(match);
    _creditFielders(balls.removeAt(index), -1);
    _renumberInnings(balls);
    _rebuildInnings(match, penalties);

    await _db.updateMatchAndPruneBalls(match);
    notifyListeners();
  }

  /// Penalty runs are not deliveries, so they are whatever the total holds
  /// beyond the ball list. Must be read BEFORE the list changes.
  int _penaltyRuns(CricketMatch match, List<Ball> balls) {
    final total =
        match.currentInnings == 1 ? match.innings1Runs : match.innings2Runs;
    return total - _runsFromBalls(balls);
  }

  static int _runsFromBalls(List<Ball> balls) => balls.fold(
      0,
      (sum, b) =>
          sum +
          b.runsScored +
          (b.isWicket
              ? RuleEngine.calculateWicketPenalty(isPowerOver: b.isPowerOver)
              : 0));

  /// Makes a finished innings live again, backing its career totals out while
  /// the ball list still matches what was added.
  Future<void> _reopenMatch(CricketMatch match) async {
    if (match.careerStatsApplied && !match.isSuperOver) {
      await _applyCareerStats(match, -1);
      match.careerStatsApplied = false;
    }
    match.isMatchComplete = false;
    match.isNoResult = false;
    match.winnerTeamId = null;
    match.result = null;
    if (match.currentInnings == 1) {
      match.innings1Status = InningsStatus.inProgress;
    } else {
      match.innings2Status = InningsStatus.inProgress;
    }
  }

  /// Puts the batters, bowler and over state back to how [ball] found them.
  /// Every ball records them, so nothing has to be worked out backwards.
  void _restoreCreaseBefore(CricketMatch match, Ball ball) {
    match.currentBatsmanStrikeId = ball.batsmanId;
    match.currentBatsmanNonStrikeId =
        ball.nonStrikerId.isEmpty ? null : ball.nonStrikerId;
    match.currentBowlerId = ball.bowlerId;
    _nextBallIsFreeHit = ball.isFreeHit;

    // A power over switched on after this ball has not been used yet.
    if (match.currentOverIsPowerOver && !ball.isPowerOver) {
      final used = match.battingTeam?.id == match.team1.id
          ? match.team1PowerOversUsed
          : match.team2PowerOversUsed;
      if (used.isNotEmpty) used.removeLast();
    }
    match.currentOverIsPowerOver = ball.isPowerOver;
  }

  /// Moves the batters on after [ball], the last one of the innings so far.
  void _applyCreaseAfter(CricketMatch match, Ball ball, List<Ball> balls) {
    final legal = balls.where((b) => b.isLegal).length;
    final overEnded = ball.isLegal && legal % 6 == 0;
    if (RuleEngine.shouldChangeStrike(
        RuleEngine.runsRunByBatsmen(ball), overEnded,
        isLastManStanding: match.currentBatsmanNonStrikeId == null)) {
      _swapStrikeInternal();
    }
    final out = ball.dismissedId;
    if (out != null) {
      // Null when nobody came in: the scorer is asked who bats next.
      if (match.currentBatsmanStrikeId == out) {
        match.currentBatsmanStrikeId = ball.newBatsmanId;
      } else if (match.currentBatsmanNonStrikeId == out) {
        match.currentBatsmanNonStrikeId = ball.newBatsmanId;
      }
    }
    _nextBallIsFreeHit = RuleEngine.isNextBallFreeHit(ball);
    if (overEnded) match.currentOverIsPowerOver = false;
  }

  /// Ends the innings or match if a correction decided it.
  void _finishIfDecided(CricketMatch match) {
    final first = match.currentInnings == 1;
    if (RuleEngine.isInningsComplete(
      wickets: first ? match.innings1Wickets : match.innings2Wickets,
      maxWickets: match.isSuperOver ? 2 : match.config.playersPerTeam - 1,
      ballsBowled: first ? match.innings1Overs : match.innings2Overs,
      totalBalls: match.isSuperOver ? 6 : match.config.totalOvers * 6,
      lastManStanding:
          match.config.lastManStandingEnabled && !match.isSuperOver,
    )) {
      _completeCurrentInnings();
    } else if (!first && match.innings2Runs >= target) {
      _completeMatch();
    }
  }

  /// Adds one delivery to the batter's and bowler's innings figures.
  void _creditBall(Ball b, Player? batsman, Player? bowler) {
    if (batsman != null) {
      if (b.isFaced) batsman.ballsFaced += 1;
      batsman.runsScored += b.batterRuns;
      if (b.isFour) batsman.fours += 1;
      if (b.isSix) batsman.sixes += 1;
    }
    if (bowler != null) {
      bowler.runsConceded += b.bowlerRuns;
      if (b.isWide) bowler.widesBowled += 1;
      if (b.isNoBall) bowler.noBallsBowled += 1;
      if (b.isBowlerWicket) bowler.wicketsTaken += 1;
    }
  }

  void _creditFielders(Ball b, int sign) {
    if (!b.isWicket) return;
    final catcher = b.caughtById == null ? null : _findPlayerById(b.caughtById!);
    if (catcher != null) {
      catcher.totalCatches += sign;
      if (catcher.totalCatches < 0) catcher.totalCatches = 0;
    }
    final thrower = b.runOutById == null ? null : _findPlayerById(b.runOutById!);
    if (thrower != null) {
      thrower.totalRunOuts += sign;
      if (thrower.totalRunOuts < 0) thrower.totalRunOuts = 0;
    }
  }

  /// Rewrites over/ball numbers so they follow the order of the list.
  void _renumberInnings(List<Ball> balls) {
    var legal = 0;
    for (var i = 0; i < balls.length; i++) {
      final ball = balls[i];
      balls[i] = ball.copyWith(
        overNumber: legal ~/ 6,
        ballNumber: (legal % 6) + 1,
      );
      if (RuleEngine.isLegalBall(ball)) legal++;
    }
  }

  /// Works out the score, figures and batting status again from the ball list,
  /// which is the source of truth. The batters at the crease are set first by
  /// the caller.
  void _rebuildInnings(CricketMatch match, int penalties) {
    final balls = _inningsBalls(match);
    final batting = match.battingTeam?.playingXI ?? const <Player>[];
    final bowling = match.bowlingTeam?.playingXI ?? const <Player>[];

    for (final p in [...batting, ...bowling]) {
      p.runsScored = p.ballsFaced = p.fours = p.sixes = 0;
      p.oversBowled = 0;
      p.runsConceded = p.wicketsTaken = p.maidens = 0;
      p.widesBowled = p.noBallsBowled = 0;
    }

    final overs = <int, List<Ball>>{};
    final dismissed = <String>{};
    final appeared = <String>{};
    _bowlerBallsMap.clear();
    for (final b in balls) {
      _creditBall(b, _findPlayerById(b.batsmanId), _findPlayerById(b.bowlerId));
      overs.putIfAbsent(b.overNumber, () => []).add(b);
      appeared.addAll([b.batsmanId, b.nonStrikerId]);
      if (b.dismissedId != null) dismissed.add(b.dismissedId!);
      if (b.isLegal) {
        _bowlerBallsMap[b.bowlerId] = (_bowlerBallsMap[b.bowlerId] ?? 0) + 1;
      }
    }
    for (final over in overs.values) {
      if (RuleEngine.isMaiden(over)) {
        _findPlayerById(over.last.bowlerId)?.maidens += 1;
      }
    }
    _bowlerBallsMap.forEach((id, count) =>
        _findPlayerById(id)?.oversBowled = _ballsToOvers(count));

    final legal = balls.where((b) => b.isLegal).length;
    final wickets = balls.where((b) => b.isWicket).length;
    final runs = _runsFromBalls(balls) + penalties;
    if (match.currentInnings == 1) {
      match.innings1Runs = runs;
      match.innings1Wickets = wickets;
      match.innings1Overs = legal;
    } else {
      match.innings2Runs = runs;
      match.innings2Wickets = wickets;
      match.innings2Overs = legal;
    }
    match.currentOverBalls = legal % 6;
    _lastOverBowlerId = _previousOverBowler(balls);

    // Someone given out by a correction cannot still be at the crease.
    if (dismissed.contains(match.currentBatsmanStrikeId)) {
      match.currentBatsmanStrikeId = null;
    }
    if (dismissed.contains(match.currentBatsmanNonStrikeId)) {
      match.currentBatsmanNonStrikeId = null;
    }
    for (final p in batting) {
      final facing = p.id == match.currentBatsmanStrikeId;
      p.isOnStrike = facing;
      if (facing || p.id == match.currentBatsmanNonStrikeId) {
        p.status = PlayerStatus.batting;
      } else if (dismissed.contains(p.id)) {
        p.status = PlayerStatus.out;
      } else if (appeared.contains(p.id)) {
        // Batted, not out, no longer in: they retired and may come back.
        p.status = PlayerStatus.retiredHurt;
      } else if (p.status != PlayerStatus.injured &&
          p.status != PlayerStatus.substitute) {
        p.status = PlayerStatus.yetToBat;
      }
    }
  }

  /// Who bowled the last completed over, and so cannot bowl the next one.
  String? _previousOverBowler(List<Ball> balls) {
    final legal = balls.where((b) => b.isLegal).length;
    final over = legal ~/ 6 - 1;
    if (over < 0) return null;
    return balls.lastWhere((b) => b.overNumber == over).bowlerId;
  }

  /// Converts a ball count to cricket's "overs.balls" notation (13 -> 2.1).
  static double _ballsToOvers(int balls) {
    return (balls ~/ 6) + (balls % 6) / 10.0;
  }

  // ---------------------------------------------------------------------------
  // Batsman / Bowler Selection
  // ---------------------------------------------------------------------------

  /// Saves who is batting and bowling. Without this, closing the app straight
  /// after a wicket brought the dismissed batter back.
  void _creaseChanged() {
    notifyListeners();
    final match = _currentMatch;
    if (match != null) {
      unawaited(_db.updateMatch(match).catchError(
          (Object e) => debugPrint('Could not save batters: $e')));
    }
  }

  /// Sets both ends at once. Used after a run out, where only the scorer knows
  /// which batter ended up facing.
  void setCrease({required String striker, String? nonStriker}) {
    final match = _currentMatch;
    if (match == null) return;
    match.currentBatsmanStrikeId = striker;
    match.currentBatsmanNonStrikeId = nonStriker;
    for (final p in match.battingTeam?.playingXI ?? const <Player>[]) {
      p.isOnStrike = p.id == striker;
    }
    _creaseChanged();
  }

  void selectBowler(Player bowler) {
    if (_currentMatch == null) return;
    _currentMatch!.currentBowlerId = bowler.id;
    _creaseChanged();
  }

  void selectBatsman(Player batsman) {
    if (_currentMatch == null) return;
    batsman.status = PlayerStatus.batting;
    // If there is no striker, assign as striker; otherwise assign as non-striker.
    if (_currentMatch!.currentBatsmanStrikeId == null) {
      _currentMatch!.currentBatsmanStrikeId = batsman.id;
      batsman.isOnStrike = true;
    } else if (_currentMatch!.currentBatsmanNonStrikeId == null) {
      _currentMatch!.currentBatsmanNonStrikeId = batsman.id;
      batsman.isOnStrike = false;
    }
    // Remember who came in after a wicket, for undo and corrections.
    final balls = _inningsBalls(_currentMatch!);
    if (balls.isNotEmpty &&
        balls.last.isWicket &&
        balls.last.newBatsmanId == null) {
      balls.last.newBatsmanId = batsman.id;
    }
    _creaseChanged();
  }

  void changeBatsman(String outBatsmanId, Player newBatsman) {
    if (_currentMatch == null) return;
    // Already gone after a wicket: just fill the empty end.
    if (_currentMatch!.currentBatsmanStrikeId != outBatsmanId &&
        _currentMatch!.currentBatsmanNonStrikeId != outBatsmanId) {
      return selectBatsman(newBatsman);
    }
    newBatsman.status = PlayerStatus.batting;

    if (_currentMatch!.currentBatsmanStrikeId == outBatsmanId) {
      _currentMatch!.currentBatsmanStrikeId = newBatsman.id;
      newBatsman.isOnStrike = true;
    } else if (_currentMatch!.currentBatsmanNonStrikeId == outBatsmanId) {
      _currentMatch!.currentBatsmanNonStrikeId = newBatsman.id;
      newBatsman.isOnStrike = false;
    }
    _creaseChanged();
  }

  void swapStrike() {
    _swapStrikeInternal();
    _creaseChanged();
  }

  // ---------------------------------------------------------------------------
  // Power Over
  // ---------------------------------------------------------------------------

  void activatePowerOver() {
    if (_currentMatch == null) return;
    final match = _currentMatch!;
    final config = match.config;

    // Power Over can only be activated at the START of an over (0 balls bowled in current over)
    if (match.currentOverBalls != 0) return;

    final List<int> used;
    if (match.battingTeam?.id == match.team1.id) {
      used = match.team1PowerOversUsed;
    } else {
      used = match.team2PowerOversUsed;
    }

    final canActivate = RuleEngine.canActivatePowerOver(
      powerOverEnabled: config.powerOverEnabled,
      powerOversUsed: used.length,
      maxPowerOvers: config.powerOverCount,
    );

    if (!canActivate) return;

    match.currentOverIsPowerOver = true;
    final currentOver = currentOvers ~/ 6;
    used.add(currentOver);
    _creaseChanged();
  }

  void deactivatePowerOver() {
    if (_currentMatch == null) return;
    final match = _currentMatch!;

    // Can ONLY turn off if NO delivery at all (legal or illegal) has happened
    // in this power over. Even a no ball/wide counts as "started".
    final balls = match.currentInnings == 1 ? match.innings1Balls : match.innings2Balls;
    final currentOverNum = (match.currentInnings == 1 ? match.innings1Overs : match.innings2Overs) ~/ 6;
    final anyBallInThisOver = balls.any((b) => b.overNumber == currentOverNum && b.isPowerOver);
    if (anyBallInThisOver) return; // can't turn off — over already started

    // Toggling off before any delivery = not consumed, remove from used list
    final List<int> used;
    if (match.battingTeam?.id == match.team1.id) {
      used = match.team1PowerOversUsed;
    } else {
      used = match.team2PowerOversUsed;
    }
    final currentOver = currentOvers ~/ 6;
    used.remove(currentOver);

    match.currentOverIsPowerOver = false;
    _creaseChanged();
  }

  // ---------------------------------------------------------------------------
  // Innings Management
  // ---------------------------------------------------------------------------

  /// Closes the innings early, when there is nobody left who can bat.
  Future<void> endInnings() async {
    final match = _currentMatch;
    if (match == null || match.isMatchComplete) return;
    _completeCurrentInnings();
    await _db.updateMatch(match);
    notifyListeners();
  }

  Future<void> startSecondInnings() async {
    if (_currentMatch == null) return;
    final match = _currentMatch!;

    // Complete first innings.
    match.innings1Status = InningsStatus.completed;
    match.battedFirstTeamId ??= match.battingTeam?.id;
    match.currentInnings = 2;
    match.innings2Status = InningsStatus.inProgress;

    // Swap batting and bowling teams.
    final tempBat = match.battingTeam;
    match.battingTeam = match.bowlingTeam;
    match.bowlingTeam = tempBat;

    // Reset per-innings state.
    match.currentBatsmanStrikeId = null;
    match.currentBatsmanNonStrikeId = null;
    match.currentBowlerId = null;
    match.currentOverBalls = 0;
    match.currentOverIsPowerOver = false;

    _nextBallIsFreeHit = false;
    _lastOverBowlerId = null;
    _bowlerBallsMap.clear();

    // Reset player innings stats for the new batting/bowling sides.
    if (match.battingTeam != null) _resetInningsStatsForTeam(match.battingTeam!);
    if (match.bowlingTeam != null) _resetInningsStatsForTeam(match.bowlingTeam!);

    // Persist the innings break. Without this an app restart between innings
    // lost the team swap and the stat reset.
    await _db.updateMatch(match);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Tied Match Declaration
  // ---------------------------------------------------------------------------

  Future<void> declareMatchTied() async {
    if (_currentMatch == null) return;
    final match = _currentMatch!;
    match.isMatchComplete = true;
    match.result = 'Match Tied';
    match.winnerTeamId = null; // no winner
    // Was fire-and-forget: a failed write went unnoticed.
    await _db.updateMatch(match);
    notifyListeners();
  }

  /// Abandons the match without a result — rain, bad light, an unplayable
  /// ground.
  ///
  /// Different from a tie: a no-result gives each side a point in a tournament
  /// and is left out of NRR entirely, because neither innings represents a
  /// fair contest.
  Future<void> declareNoResult({String reason = 'Abandoned'}) async {
    if (_currentMatch == null) return;
    final match = _currentMatch!;
    match.isNoResult = true;
    match.isMatchComplete = true;
    match.winnerTeamId = null;
    match.result = reason.trim().isEmpty
        ? 'No result'
        : 'No result - ${reason.trim()}';
    await _db.updateMatch(match);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Super Over
  // ---------------------------------------------------------------------------

  Future<void> startSuperOver() async {
    if (_currentMatch == null) return;
    final match = _currentMatch!;

    // Save regular-match data BEFORE clearing (only on first super over).
    // These fields are now persisted (schema v4) and the regular deliveries
    // stay in the balls table under superOverNumber 0, so the full regular
    // scorecard survives.
    if (match.superOverCount == 0) {
      match.regularInnings1Balls = List<Ball>.from(match.innings1Balls);
      match.regularInnings2Balls = List<Ball>.from(match.innings2Balls);
      match.regularInnings1Runs = match.innings1Runs;
      match.regularInnings1Wickets = match.innings1Wickets;
      match.regularInnings1Overs = match.innings1Overs;
      match.regularInnings2Runs = match.innings2Runs;
      match.regularInnings2Wickets = match.innings2Wickets;
      match.regularInnings2Overs = match.innings2Overs;
    }

    match.isSuperOver = true;
    match.superOverCount += 1;

    // Reset innings data for super over.
    match.innings1Runs = 0;
    match.innings1Wickets = 0;
    match.innings1Overs = 0;
    match.innings1Balls.clear();
    match.innings1Status = InningsStatus.inProgress;

    match.innings2Runs = 0;
    match.innings2Wickets = 0;
    match.innings2Overs = 0;
    match.innings2Balls.clear();
    match.innings2Status = InningsStatus.notStarted;

    match.currentInnings = 1;
    match.currentBatsmanStrikeId = null;
    match.currentBatsmanNonStrikeId = null;
    match.currentBowlerId = null;
    match.currentOverBalls = 0;
    match.currentOverIsPowerOver = false;
    match.isMatchComplete = false;
    match.winnerTeamId = null;
    match.result = null;

    // Reset all players' match-specific status so they're available for super over.
    // Super over: 3 batsmen per team, any player can bat (even those who were out).
    for (final p in match.team1.playingXI) {
      p.status = PlayerStatus.yetToBat;
      p.isOnStrike = false;
      p.runsScored = 0;
      p.ballsFaced = 0;
      p.fours = 0;
      p.sixes = 0;
      p.oversBowled = 0;
      p.runsConceded = 0;
      p.wicketsTaken = 0;
      p.maidens = 0;
      p.widesBowled = 0;
      p.noBallsBowled = 0;
    }
    for (final p in match.team2.playingXI) {
      p.status = PlayerStatus.yetToBat;
      p.isOnStrike = false;
      p.runsScored = 0;
      p.ballsFaced = 0;
      p.fours = 0;
      p.sixes = 0;
      p.oversBowled = 0;
      p.runsConceded = 0;
      p.wicketsTaken = 0;
      p.maidens = 0;
      p.widesBowled = 0;
      p.noBallsBowled = 0;
    }

    _nextBallIsFreeHit = false;
    _lastOverBowlerId = null;
    _bowlerBallsMap.clear();

    await _db.updateMatch(match);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Theme Toggle
  // ---------------------------------------------------------------------------

  void toggleTheme() {
    _isDarkMode = !_isDarkMode;
    notifyListeners();
    unawaited(_savePreference(_darkKey, _isDarkMode));
  }

  /// Whether to ask where each scoring shot went, for the wagon wheel.
  bool get asksShotZone => _asksShotZone;
  bool _asksShotZone = true;

  void setAsksShotZone(bool value) {
    _asksShotZone = value;
    notifyListeners();
    unawaited(_savePreference(_shotKey, value));
  }

  static const _darkKey = 'dark_mode';
  static const _shotKey = 'ask_shot_zone';

  Future<void> _savePreference(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (e) {
      debugPrint('Setting not saved: $e');
    }
  }

  /// Reads saved settings. Called before the first screen is drawn.
  Future<void> loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isDarkMode = prefs.getBool(_darkKey) ?? _isDarkMode;
      _asksShotZone = prefs.getBool(_shotKey) ?? _asksShotZone;
      notifyListeners();
    } catch (e) {
      debugPrint('Settings not read: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Penalty Runs
  // ---------------------------------------------------------------------------

  /// Applies a penalty to the batting team's total score.
  /// [runs] can be +5 or -5. Does not count as a ball, affect batsman
  /// or bowler stats, or create a ball in the timeline.
  Future<void> addPenalty(int runs) async {
    if (_currentMatch == null) return;
    final match = _currentMatch!;
    if (match.currentInnings == 1) {
      match.innings1Runs += runs;
    } else {
      match.innings2Runs += runs;
    }
    // Penalty runs can win a chase.
    if (match.currentInnings == 2 && match.innings2Runs >= target) {
      _completeMatch();
    }
    // Was missing entirely, so a penalty vanished on the next load.
    await _db.updateMatch(match);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Substitution
  // ---------------------------------------------------------------------------

  void substitutePlayer(Player injured, Player replacement) {
    if (_currentMatch == null) return;

    injured.status = PlayerStatus.injured;
    replacement.status = PlayerStatus.yetToBat;
    replacement.teamId = injured.teamId;

    // Replace in the playing XI list.
    final team = _getTeamForPlayer(injured.id);
    if (team != null) {
      final idx = team.playingXI.indexWhere((p) => p.id == injured.id);
      if (idx != -1) {
        team.playingXI[idx] = replacement;
      }
    }

    // If the injured player was batting, the replacement takes over at the
    // same position (striker/non-striker).
    if (_currentMatch!.currentBatsmanStrikeId == injured.id) {
      _currentMatch!.currentBatsmanStrikeId = replacement.id;
      replacement.status = PlayerStatus.batting;
      replacement.isOnStrike = true;
    } else if (_currentMatch!.currentBatsmanNonStrikeId == injured.id) {
      _currentMatch!.currentBatsmanNonStrikeId = replacement.id;
      replacement.status = PlayerStatus.batting;
      replacement.isOnStrike = false;
    }

    // If the injured player was the current bowler, clear and let user pick.
    if (_currentMatch!.currentBowlerId == injured.id) {
      _currentMatch!.currentBowlerId = null;
    }

    _creaseChanged();
  }

  void retireHurt(Player batsman) {
    if (_currentMatch == null) return;

    batsman.status = PlayerStatus.retiredHurt;
    batsman.isOnStrike = false;

    if (_currentMatch!.currentBatsmanStrikeId == batsman.id) {
      _currentMatch!.currentBatsmanStrikeId = null;
    } else if (_currentMatch!.currentBatsmanNonStrikeId == batsman.id) {
      _currentMatch!.currentBatsmanNonStrikeId = null;
    }

    _creaseChanged();
  }

  // ---------------------------------------------------------------------------
  // Private Helpers
  // ---------------------------------------------------------------------------

  void _swapStrikeInternal() {
    if (_currentMatch == null) return;
    final temp = _currentMatch!.currentBatsmanStrikeId;
    _currentMatch!.currentBatsmanStrikeId =
        _currentMatch!.currentBatsmanNonStrikeId;
    _currentMatch!.currentBatsmanNonStrikeId = temp;

    // Update isOnStrike flags on the player objects.
    final s = striker;
    final ns = nonStriker;
    if (s != null) s.isOnStrike = true;
    if (ns != null) ns.isOnStrike = false;
  }

  Player? _findPlayerById(String id) {
    if (_currentMatch == null) return null;
    for (final p in _currentMatch!.team1.playingXI) {
      if (p.id == id) return p;
    }
    for (final p in _currentMatch!.team2.playingXI) {
      if (p.id == id) return p;
    }
    // Also check squads in case of substitutions.
    for (final p in _currentMatch!.team1.squad) {
      if (p.id == id) return p;
    }
    for (final p in _currentMatch!.team2.squad) {
      if (p.id == id) return p;
    }
    return null;
  }

  Team? _getTeamForPlayer(String playerId) {
    if (_currentMatch == null) return null;
    if (_currentMatch!.team1.playingXI.any((p) => p.id == playerId) ||
        _currentMatch!.team1.squad.any((p) => p.id == playerId)) {
      return _currentMatch!.team1;
    }
    if (_currentMatch!.team2.playingXI.any((p) => p.id == playerId) ||
        _currentMatch!.team2.squad.any((p) => p.id == playerId)) {
      return _currentMatch!.team2;
    }
    return null;
  }

  void _resetInningsStatsForTeam(Team team) {
    for (final p in team.playingXI) {
      p.runsScored = 0;
      p.ballsFaced = 0;
      p.fours = 0;
      p.sixes = 0;
      p.isOnStrike = false;
      p.oversBowled = 0;
      p.runsConceded = 0;
      p.wicketsTaken = 0;
      p.maidens = 0;
      p.widesBowled = 0;
      p.noBallsBowled = 0;
      p.status = PlayerStatus.yetToBat;
    }
  }

  void _completeCurrentInnings() {
    if (_currentMatch == null) return;
    final match = _currentMatch!;

    if (match.currentInnings == 1) {
      match.innings1Status = InningsStatus.completed;
      // Automatically start second innings is handled by the UI calling
      // startSecondInnings(), but we mark innings as done here.
    } else {
      match.innings2Status = InningsStatus.completed;
      _completeMatch();
    }
  }

  void _completeMatch() {
    if (_currentMatch == null) return;
    final match = _currentMatch!;

    match.isMatchComplete = true;
    match.innings2Status = InningsStatus.completed;

    final result = RuleEngine.getMatchResult(match: match);
    match.result = result;

    // Determine winner. Derived from who batted first rather than from
    // battingTeam, so it always agrees with the result string above.
    final battedFirst = RuleEngine.firstInningsTeam(match);
    final chased =
        battedFirst?.id == match.team1.id ? match.team2 : match.team1;

    if (match.innings2Runs > match.innings1Runs) {
      match.winnerTeamId = chased.id;
    } else if (match.innings1Runs > match.innings2Runs) {
      match.winnerTeamId = battedFirst?.id;
    } else {
      // Tied — no winner (a super over is offered separately).
      match.winnerTeamId = null;
    }

    // Fold this match into the players' career totals — exactly once.
    // Undo clears isMatchComplete, so without the persisted flag, undoing the
    // winning run and re-scoring it added every career total a second time,
    // totalMatches included.
    if (!match.careerStatsApplied) {
      match.careerStatsApplied = true;
      _applyCareerStats(match, 1);
    }
  }

  /// Aggregates match ball data and updates career stats for all participating
  /// players, then persists the updated stats to the database.
  Future<void> _applyCareerStats(CricketMatch match, int sign) async {
    final allBalls = [...match.innings1Balls, ...match.innings2Balls];
    final allPlayers = [
      ...match.team1.playingXI,
      ...match.team2.playingXI,
    ];

    // Build batting stats per player from ball data.
    final Map<String, int> battingRuns = {};
    final Map<String, int> battingBalls = {};
    final Map<String, int> battingFours = {};
    final Map<String, int> battingSixes = {};

    // Build bowling stats per player from ball data.
    final Map<String, int> bowlingWickets = {};
    final Map<String, int> bowlingRuns = {};
    final Map<String, int> bowlingLegalBalls = {};

    for (final ball in allBalls) {
      void add(Map<String, int> m, String id, int n) =>
          m[id] = (m[id] ?? 0) + n;
      add(battingRuns, ball.batsmanId, ball.batterRuns);
      if (ball.isFaced) add(battingBalls, ball.batsmanId, 1);
      if (ball.isFour) add(battingFours, ball.batsmanId, 1);
      if (ball.isSix) add(battingSixes, ball.batsmanId, 1);
      add(bowlingRuns, ball.bowlerId, ball.bowlerRuns);
      if (ball.isLegal) add(bowlingLegalBalls, ball.bowlerId, 1);
      if (ball.isBowlerWicket) add(bowlingWickets, ball.bowlerId, 1);
    }

    for (final player in allPlayers) {
      final pid = player.id;
      final runs = battingRuns[pid] ?? 0;
      final balls = battingBalls[pid] ?? 0;
      final fours = battingFours[pid] ?? 0;
      final sixes = battingSixes[pid] ?? 0;
      final wkts = bowlingWickets[pid] ?? 0;
      final bRuns = bowlingRuns[pid] ?? 0;
      final bLegal = bowlingLegalBalls[pid] ?? 0;

      // sign is +1 when the match completes, -1 when an undo takes it back.
      player.totalMatches += sign;
      player.totalRunsScored += runs * sign;
      player.totalBallsFaced += balls * sign;
      player.totalFours += fours * sign;
      player.totalSixes += sixes * sign;
      player.totalWicketsTaken += wkts * sign;
      player.totalRunsConceded += bRuns * sign;
      player.totalOversBowled += bLegal * sign;

      // Nothing below may go negative if a reversal and a re-apply race.
      if (player.totalMatches < 0) player.totalMatches = 0;
      if (player.totalRunsScored < 0) player.totalRunsScored = 0;
      if (player.totalBallsFaced < 0) player.totalBallsFaced = 0;
      if (player.totalFours < 0) player.totalFours = 0;
      if (player.totalSixes < 0) player.totalSixes = 0;
      if (player.totalWicketsTaken < 0) player.totalWicketsTaken = 0;
      if (player.totalRunsConceded < 0) player.totalRunsConceded = 0;
      if (player.totalOversBowled < 0) player.totalOversBowled = 0;

      // Bests and milestones are high-water marks, so they are only ever
      // raised on the way in. They are intentionally NOT lowered on a reversal:
      // recovering the previous best would need the full match history, and
      // leaving them is the harmless direction to be wrong in.
      if (sign > 0) {
        if (runs > player.highestScore) {
          player.highestScore = runs;
        }
        if (wkts > player.bestBowlingWickets ||
            (wkts == player.bestBowlingWickets &&
                bRuns < player.bestBowlingRuns)) {
          player.bestBowlingWickets = wkts;
          player.bestBowlingRuns = bRuns;
        }
      }
      if (runs >= 100) {
        player.hundreds += sign;
        if (player.hundreds < 0) player.hundreds = 0;
      } else if (runs >= 50) {
        player.fifties += sign;
        if (player.fifties < 0) player.fifties = 0;
      }

      // Persist updated career stats to database.
      await _db.updatePlayer(player);
    }
  }

  /// Rebuilds transient state (free-hit tracking, bowler ball map, etc.) from
  /// the persisted ball-by-ball data. Called after loading a match from DB.
  void _rebuildTransientState() {
    if (_currentMatch == null) return;
    final match = _currentMatch!;

    final balls = _inningsBalls(match);
    _bowlerBallsMap.clear();
    for (final ball in balls.where((b) => b.isLegal)) {
      _bowlerBallsMap[ball.bowlerId] =
          (_bowlerBallsMap[ball.bowlerId] ?? 0) + 1;
    }
    _nextBallIsFreeHit =
        balls.isNotEmpty && RuleEngine.isNextBallFreeHit(balls.last);
    _lastOverBowlerId = _previousOverBowler(balls);
  }
}
