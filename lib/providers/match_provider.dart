import 'package:flutter/material.dart';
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
  bool _isDarkMode = true;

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
    _currentMatch!.joinKey ??=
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
    if (!_matches.any((m) => m.id == match.id)) {
      _matches.insert(0, _currentMatch!);
    }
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

    // 2. Validate wicket on free hit -- only run-out is allowed.
    if (recorded.isFreeHit && recorded.isWicket) {
      if (recorded.wicketType != null &&
          !RuleEngine.isWicketValidOnFreeHit(recorded.wicketType!)) {
        // Wicket is invalid on free hit -- treat as normal delivery, no wicket.
        recorded = recorded.copyWith(
          isWicket: false,
          wicketType: null,
          outBatsmanId: null,
          caughtById: null,
          runOutById: null,
        );
      }
    }

    // Determine if the ball is legal.
    final bool isLegal = RuleEngine.isLegalBall(recorded);

    // 3. Update batsman stats.
    final Player? batsman = _findPlayerById(recorded.batsmanId);
    if (batsman != null) {
      if (recorded.isWide) {
        // Wide: batsman gets nothing, doesn't face ball
      } else if (recorded.isLegBye || recorded.isBye) {
        // Bye/LegBye: runs go to extras, batsman gets 0 runs but faces the ball
        batsman.ballsFaced += 1;
      } else if (recorded.isNoBall) {
        // NoBall: if batsman hits runs, those go to batsman. Ball faced counted.
        batsman.ballsFaced += 1;
        if (recorded.baseRuns > 0) {
          batsman.runsScored += recorded.baseRuns; // only base runs, not the +1 penalty
          if (recorded.baseRuns == 4) batsman.fours += 1;
          if (recorded.baseRuns == 6) batsman.sixes += 1;
        }
      } else {
        // Normal delivery: all runs go to batsman
        batsman.ballsFaced += 1;
        batsman.runsScored += effectiveRuns;
        if (recorded.baseRuns == 4) batsman.fours += 1;
        if (recorded.baseRuns == 6) batsman.sixes += 1;
      }
    }

    // 4. Update bowler stats.
    final Player? bowler = _findPlayerById(recorded.bowlerId);
    if (bowler != null) {
      if (recorded.isWide) {
        // Wide: bowler concedes all (1 penalty + base runs)
        bowler.runsConceded += effectiveRuns;
      } else if (recorded.isNoBall) {
        // NoBall: bowler concedes all (1 penalty + base runs batsman hit)
        bowler.runsConceded += effectiveRuns;
      } else if (recorded.isLegBye || recorded.isBye) {
        // Bye/LegBye: NOT bowler's fault, 0 conceded
      } else {
        // Normal: bowler concedes all runs
        bowler.runsConceded += effectiveRuns;
      }
      if (recorded.isWide) bowler.widesBowled += 1;
      if (recorded.isNoBall) bowler.noBallsBowled += 1;
      if (recorded.isWicket &&
          recorded.wicketType != WicketType.runOut &&
          recorded.wicketType != WicketType.retiredHurt &&
          recorded.wicketType != WicketType.retiredOut) {
        bowler.wicketsTaken += 1;
      }
    }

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

      // Update fielding stats.
      if (recorded.caughtById != null) {
        final catcher = _findPlayerById(recorded.caughtById!);
        if (catcher != null) catcher.totalCatches += 1;
      }
      if (recorded.runOutById != null) {
        final effector = _findPlayerById(recorded.runOutById!);
        if (effector != null) effector.totalRunOuts += 1;
      }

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

    if (!recorded.isWicket) {
      final bool shouldSwap = RuleEngine.shouldChangeStrike(
          runsRun, overComplete,
          isLastManStanding: isLastMan);
      if (shouldSwap) {
        _swapStrikeInternal();
      }
    } else {
      if (overComplete && !isLastMan) {
        final bool shouldSwapOnOverEnd =
            RuleEngine.shouldChangeStrike(runsRun, true);
        if (shouldSwapOnOverEnd) {
          _swapStrikeInternal();
        }
      }
    }

    // 9. Over completion housekeeping.
    if (overComplete) {
      // Update bowler overs.
      if (bowler != null) {
        final bowlerLegalBalls = _bowlerBallsMap[bowler.id] ?? 0;
        bowler.oversBowled = _ballsToOvers(bowlerLegalBalls);

        // Check for maiden: every delivery of this over conceded 0.
        //
        // `recorded` is appended to the innings list further down, so it has to
        // be included explicitly here. Without it the list held at most 5 balls
        // of the over, the `length == 6` test never passed, and no maiden was
        // ever counted.
        final currentBalls = match.currentInnings == 1
            ? match.innings1Balls
            : match.innings2Balls;
        final thisOverBalls = [
          ...currentBalls.where((b) =>
              b.bowlerId == bowler.id && b.overNumber == recorded.overNumber),
          recorded,
        ];
        final legalInOver =
            thisOverBalls.where(RuleEngine.isLegalBall).length;
        // A maiden needs six legal balls and nothing conceded off ANY delivery
        // in the over — a wide or no-ball concedes a run, so it breaks it.
        if (legalInOver == 6 &&
            thisOverBalls.every((b) => b.runsScored == 0)) {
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

    // 10. Free hit tracking.
    //
    // A no-ball always starts one. A free hit also CARRIES OVER when the free
    // hit delivery is itself a wide or a no-ball — the batsman has not yet had
    // a fair ball at it. Previously any non-no-ball, a wide included, cleared
    // it.
    if (recorded.isNoBall) {
      _nextBallIsFreeHit = true;
    } else if (recorded.isFreeHit && recorded.isWide) {
      _nextBallIsFreeHit = true;
    } else {
      _nextBallIsFreeHit = false;
    }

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

    // 16. Save to database.
    await _db.updateMatch(match);

    // 17. Notify listeners.
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Undo Last Ball
  // ---------------------------------------------------------------------------

  /// Removes the most recent delivery and rebuilds the innings from what is
  /// left.
  ///
  /// This used to reverse each stat by hand, which drifted from `recordBall`
  /// in several places (the non-striker was never restored, the power-over
  /// penalty was refunded at a flat +5 regardless of clamping, and the removed
  /// ball was never deleted from the database so it came back on reload).
  /// Replaying the surviving balls cannot drift.
  Future<void> undoLastBall() async {
    if (_currentMatch == null) return;
    final match = _currentMatch!;

    final balls = match.currentInnings == 1
        ? match.innings1Balls
        : match.innings2Balls;
    if (balls.isEmpty) return;

    // If the match had been completed, back the career totals out FIRST —
    // while the ball list still matches what was added — then remove the ball.
    if (match.careerStatsApplied) {
      await _applyCareerStats(match, -1);
      match.careerStatsApplied = false;
    }

    balls.removeLast();

    // The match is live again, whatever it was before.
    match.isMatchComplete = false;
    match.winnerTeamId = null;
    match.result = null;
    if (match.currentInnings == 1) {
      match.innings1Status = InningsStatus.inProgress;
    } else {
      match.innings2Status = InningsStatus.inProgress;
    }

    _recomputeInningsFromBalls();

    // Persist AND drop the removed row, otherwise the next load replays it.
    await _db.updateMatchAndPruneBalls(match);
    notifyListeners();
  }

  /// Replaces a delivery already in the current innings, then rebuilds the
  /// innings from the ball list.
  ///
  /// Undo only reaches the last ball, but scoring mistakes are usually spotted
  /// several overs later ("that four was byes"). Because the score is derived
  /// from the ball log rather than accumulated, correcting a ball in place is
  /// no harder than removing one — everything downstream is recomputed.
  Future<void> editBall(String ballId, Ball replacement) async {
    if (_currentMatch == null) return;
    final match = _currentMatch!;

    final balls = match.currentInnings == 1
        ? match.innings1Balls
        : match.innings2Balls;

    final index = balls.indexWhere((b) => b.id == ballId);
    if (index == -1) return;

    final original = balls[index];

    // Recompute the runs for the edited delivery under the same rules the
    // scorer would have applied, so an edit cannot sidestep power-over or
    // hit-box multipliers.
    final isExtra = replacement.isWide ||
        replacement.isNoBall ||
        replacement.isLegBye ||
        replacement.isBye;
    final effectiveRuns = RuleEngine.calculateRuns(
      baseRuns: replacement.baseRuns,
      isPowerOver: original.isPowerOver,
      isHitBox: replacement.isHitBox,
      extrasEnabled: match.config.extrasEnabled,
      isExtra: isExtra,
      isWide: replacement.isWide,
      isNoBall: replacement.isNoBall,
    );

    balls[index] = replacement.copyWith(
      id: original.id,
      matchId: match.id,
      innings: original.innings,
      // Position in the over is a property of when it was bowled, not of what
      // happened, so it is carried over from the original.
      overNumber: original.overNumber,
      ballNumber: original.ballNumber,
      superOverNumber: original.superOverNumber,
      isPowerOver: original.isPowerOver,
      timestamp: original.timestamp,
      runsScored: effectiveRuns,
    );

    // A completed match may stop being complete once a ball changes.
    if (match.careerStatsApplied) {
      await _applyCareerStats(match, -1);
      match.careerStatsApplied = false;
    }
    match.isMatchComplete = false;
    match.winnerTeamId = null;
    match.result = null;
    match.isNoResult = false;

    _recomputeInningsFromBalls();

    await _db.updateMatchAndPruneBalls(match);
    notifyListeners();
  }

  /// Removes any delivery from the current innings, not just the last one.
  Future<void> deleteBall(String ballId) async {
    if (_currentMatch == null) return;
    final match = _currentMatch!;

    final balls = match.currentInnings == 1
        ? match.innings1Balls
        : match.innings2Balls;
    final index = balls.indexWhere((b) => b.id == ballId);
    if (index == -1) return;

    if (match.careerStatsApplied) {
      await _applyCareerStats(match, -1);
      match.careerStatsApplied = false;
    }

    balls.removeAt(index);

    // Over and ball numbers after the removed delivery are now wrong, so they
    // are renumbered from scratch.
    _renumberInnings(balls);

    match.isMatchComplete = false;
    match.winnerTeamId = null;
    match.result = null;
    match.isNoResult = false;

    _recomputeInningsFromBalls();
    await _db.updateMatchAndPruneBalls(match);
    notifyListeners();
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

  /// Recomputes the current innings' score, over count, player stats and
  /// striker/bowler state from its ball list. The ball list is the source of
  /// truth; everything else is derived from it.
  void _recomputeInningsFromBalls() {
    if (_currentMatch == null) return;
    final match = _currentMatch!;
    final config = match.config;

    final balls = match.currentInnings == 1
        ? match.innings1Balls
        : match.innings2Balls;

    // Reset the batting and bowling sides' innings figures.
    final battingTeam = match.battingTeam;
    final bowlingTeam = match.bowlingTeam;
    for (final team in [battingTeam, bowlingTeam]) {
      if (team == null) continue;
      for (final p in team.playingXI) {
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
    }

    int runs = 0;
    int wickets = 0;
    int legalBalls = 0;
    final bowlerBalls = <String, int>{};
    final dismissed = <String>{};

    for (final b in balls) {
      runs += b.runsScored;
      if (b.isWicket && b.isPowerOver) {
        runs += RuleEngine.calculateWicketPenalty(isPowerOver: true);
      }

      final batsman = _findPlayerById(b.batsmanId);
      if (batsman != null) {
        if (b.isWide) {
          // Does not face the ball, scores nothing.
        } else if (b.isLegBye || b.isBye) {
          batsman.ballsFaced += 1;
        } else if (b.isNoBall) {
          batsman.ballsFaced += 1;
          batsman.runsScored += b.baseRuns;
          if (b.baseRuns == 4) batsman.fours += 1;
          if (b.baseRuns == 6) batsman.sixes += 1;
        } else {
          batsman.ballsFaced += 1;
          batsman.runsScored += b.runsScored;
          if (b.baseRuns == 4) batsman.fours += 1;
          if (b.baseRuns == 6) batsman.sixes += 1;
        }
      }

      final bowler = _findPlayerById(b.bowlerId);
      if (bowler != null) {
        if (!b.isLegBye && !b.isBye) bowler.runsConceded += b.runsScored;
        if (b.isWide) bowler.widesBowled += 1;
        if (b.isNoBall) bowler.noBallsBowled += 1;
        if (b.isWicket &&
            b.wicketType != WicketType.runOut &&
            b.wicketType != WicketType.retiredHurt &&
            b.wicketType != WicketType.retiredOut) {
          bowler.wicketsTaken += 1;
        }
      }

      if (b.isWicket) {
        wickets += 1;
        dismissed.add(b.outBatsmanId ?? b.batsmanId);
      }

      if (RuleEngine.isLegalBall(b)) {
        legalBalls += 1;
        bowlerBalls[b.bowlerId] = (bowlerBalls[b.bowlerId] ?? 0) + 1;
      }
    }

    // Maidens, per completed over.
    final byOver = <String, List<Ball>>{};
    for (final b in balls) {
      byOver.putIfAbsent('${b.bowlerId}#${b.overNumber}', () => []).add(b);
    }
    for (final entry in byOver.entries) {
      final overBalls = entry.value;
      if (overBalls.where(RuleEngine.isLegalBall).length != 6) continue;
      if (!overBalls.every((b) => b.runsScored == 0)) continue;
      final bowler = _findPlayerById(overBalls.first.bowlerId);
      if (bowler != null) bowler.maidens += 1;
    }

    for (final e in bowlerBalls.entries) {
      final bowler = _findPlayerById(e.key);
      if (bowler != null) bowler.oversBowled = _ballsToOvers(e.value);
    }

    if (match.currentInnings == 1) {
      match.innings1Runs = runs;
      match.innings1Wickets = wickets;
      match.innings1Overs = legalBalls;
    } else {
      match.innings2Runs = runs;
      match.innings2Wickets = wickets;
      match.innings2Overs = legalBalls;
    }
    match.currentOverBalls = legalBalls % 6;

    // Batting statuses: anyone dismissed is out, the two at the crease are
    // batting, everyone else is yet to bat.
    if (battingTeam != null) {
      for (final p in battingTeam.playingXI) {
        if (dismissed.contains(p.id)) {
          p.status = PlayerStatus.out;
          p.isOnStrike = false;
        } else if (p.status == PlayerStatus.out) {
          // Was out only because of the ball we just removed.
          p.status = PlayerStatus.batting;
        }
      }
    }

    _bowlerBallsMap
      ..clear()
      ..addAll(bowlerBalls);

    // Restore who is on strike. Both ends must be restored together: setting
    // the striker alone used to leave the same player at both ends.
    if (balls.isNotEmpty) {
      final last = balls.last;
      // The over ended on this ball only if it was legal and took the count to
      // an exact multiple of six. `legalBalls == 0` (an innings so far made up
      // entirely of extras) must not read as a completed over.
      final bool overEndedOnLast = legalBalls > 0 && legalBalls % 6 == 0;
      final crossed = RuleEngine.shouldChangeStrike(
        RuleEngine.runsRunByBatsmen(last),
        overEndedOnLast,
        isLastManStanding:
            config.lastManStandingEnabled && last.nonStrikerId.isEmpty,
      );
      String? strike = last.batsmanId;
      String? nonStrike =
          last.nonStrikerId.isEmpty ? null : last.nonStrikerId;
      if (crossed) {
        final tmp = strike;
        strike = nonStrike;
        nonStrike = tmp;
      }
      // A dismissed batsman never stays at the crease; that end is vacant and
      // the UI will ask for a replacement.
      match.currentBatsmanStrikeId =
          (strike != null && dismissed.contains(strike)) ? null : strike;
      match.currentBatsmanNonStrikeId =
          (nonStrike != null && dismissed.contains(nonStrike))
              ? null
              : nonStrike;
      match.currentBowlerId = last.bowlerId;

      _nextBallIsFreeHit =
          last.isNoBall || (last.isFreeHit && last.isWide);

      // Power over: restore the flag for the over the last ball belongs to.
      match.currentOverIsPowerOver =
          match.currentOverBalls != 0 && last.isPowerOver;
    } else {
      _nextBallIsFreeHit = false;
      match.currentOverIsPowerOver = false;
    }

    // Un-consume a power over that no longer has any delivery in it.
    if (!match.currentOverIsPowerOver) {
      final used = match.battingTeam?.id == match.team1.id
          ? match.team1PowerOversUsed
          : match.team2PowerOversUsed;
      final currentOver = (match.currentInnings == 1
              ? match.innings1Overs
              : match.innings2Overs) ~/
          6;
      if (!balls.any((b) => b.isPowerOver && b.overNumber == currentOver)) {
        used.remove(currentOver);
      }
    }
  }

  /// Converts a ball count to cricket's "overs.balls" notation (13 -> 2.1).
  static double _ballsToOvers(int balls) {
    return (balls ~/ 6) + (balls % 6) / 10.0;
  }

  // ---------------------------------------------------------------------------
  // Batsman / Bowler Selection
  // ---------------------------------------------------------------------------

  void selectBowler(Player bowler) {
    if (_currentMatch == null) return;
    _currentMatch!.currentBowlerId = bowler.id;
    notifyListeners();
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
    notifyListeners();
  }

  void changeBatsman(String outBatsmanId, Player newBatsman) {
    if (_currentMatch == null) return;
    newBatsman.status = PlayerStatus.batting;

    if (_currentMatch!.currentBatsmanStrikeId == outBatsmanId) {
      _currentMatch!.currentBatsmanStrikeId = newBatsman.id;
      newBatsman.isOnStrike = true;
    } else if (_currentMatch!.currentBatsmanNonStrikeId == outBatsmanId) {
      _currentMatch!.currentBatsmanNonStrikeId = newBatsman.id;
      newBatsman.isOnStrike = false;
    }
    notifyListeners();
  }

  void swapStrike() {
    _swapStrikeInternal();
    notifyListeners();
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
    notifyListeners();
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
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Innings Management
  // ---------------------------------------------------------------------------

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

    notifyListeners();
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

    notifyListeners();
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
    final battedFirst = RuleEngine.teamThatBattedFirst(match);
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
      // Batting: count runs/balls for the batsman (exclude wides from balls faced).
      if (!ball.isWide) {
        battingBalls[ball.batsmanId] =
            (battingBalls[ball.batsmanId] ?? 0) + 1;
        if (!ball.isLegBye && !ball.isBye) {
          battingRuns[ball.batsmanId] =
              (battingRuns[ball.batsmanId] ?? 0) + ball.runsScored;
          if (ball.baseRuns == 4 && !ball.isNoBall) {
            battingFours[ball.batsmanId] =
                (battingFours[ball.batsmanId] ?? 0) + 1;
          }
          if (ball.baseRuns == 6 && !ball.isNoBall) {
            battingSixes[ball.batsmanId] =
                (battingSixes[ball.batsmanId] ?? 0) + 1;
          }
        }
      }

      // Bowling. Byes and leg-byes are not the bowler's fault and are excluded
      // here, matching how runsConceded is tracked live — previously career
      // figures counted them and disagreed with the scorecard.
      if (!ball.isBye && !ball.isLegBye) {
        bowlingRuns[ball.bowlerId] =
            (bowlingRuns[ball.bowlerId] ?? 0) + ball.runsScored;
      }
      if (!ball.isWide && !ball.isNoBall) {
        bowlingLegalBalls[ball.bowlerId] =
            (bowlingLegalBalls[ball.bowlerId] ?? 0) + 1;
      }
      if (ball.isWicket &&
          ball.wicketType != WicketType.runOut &&
          ball.wicketType != WicketType.retiredHurt &&
          ball.wicketType != WicketType.retiredOut) {
        bowlingWickets[ball.bowlerId] =
            (bowlingWickets[ball.bowlerId] ?? 0) + 1;
      }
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

    _bowlerBallsMap.clear();
    _nextBallIsFreeHit = false;
    _lastOverBowlerId = null;

    final balls = match.currentInnings == 1
        ? match.innings1Balls
        : match.innings2Balls;

    for (final ball in balls) {
      if (RuleEngine.isLegalBall(ball)) {
        _bowlerBallsMap[ball.bowlerId] =
            (_bowlerBallsMap[ball.bowlerId] ?? 0) + 1;
      }
    }

    if (balls.isNotEmpty) {
      _nextBallIsFreeHit = balls.last.isNoBall;

      // Find the last completed over to determine the previous-over bowler.
      final totalLegal = match.currentInnings == 1
          ? match.innings1Overs
          : match.innings2Overs;
      if (totalLegal >= 6 && match.currentOverBalls == 0) {
        // We are at the start of a new over; the previous over's bowler
        // is the last one who bowled a legal ball before this over boundary.
        final previousOverEndIndex = totalLegal - 6;
        int legalCount = 0;
        for (final b in balls) {
          if (RuleEngine.isLegalBall(b)) {
            legalCount++;
            if (legalCount == previousOverEndIndex + 6) {
              _lastOverBowlerId = b.bowlerId;
              break;
            }
          }
        }
      }
    }
  }
}
