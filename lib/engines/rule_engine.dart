import 'dart:math';
import '../models/ball.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../models/team.dart';

class RuleEngine {
  // ---------------------------------------------------------------------------
  // Run Calculation
  // ---------------------------------------------------------------------------
  /// Calculates the effective runs for a delivery, applying power-over and
  /// hit-box multipliers.  When [extrasEnabled] is false and the delivery is
  /// an extra (wide / no-ball / leg-bye / bye), the runs are recorded but do
  /// NOT count towards the team score, so we return 0.
  static int calculateRuns({
    required int baseRuns,
    required bool isPowerOver,
    required bool isHitBox,
    required bool extrasEnabled,
    required bool isExtra,
    required bool isWide,
    required bool isNoBall,
  }) {
    // Extras disabled: delivery happened but runs NOT added to team total.
    if (!extrasEnabled && isExtra) return 0;

    int runs = baseRuns;

    // Power over doubles runs, hit box doubles again (4x total when both).
    // Applied to the runs actually scored only — the wide/no-ball penalty is a
    // fixed 1 and must NOT be multiplied.
    if (isPowerOver) runs *= 2;
    if (isHitBox) runs *= 2;

    // Wide/No ball always adds 1 penalty run (on top of any runs scored).
    if (isWide || isNoBall) runs += 1;

    return runs;
  }

  /// How many times the batsmen physically crossed on a delivery.
  ///
  /// This is what decides strike rotation, and it is deliberately NOT the same
  /// as the runs added to the total: the wide/no-ball penalty run is not run by
  /// anyone, and power-over / hit-box multipliers do not move the batsmen.
  /// Using the scored total here made a plain wide rotate the strike and a
  /// single in a power over fail to.
  static int runsRunByBatsmen(Ball ball) {
    return ball.baseRuns;
  }

  // ---------------------------------------------------------------------------
  // Power Over Wicket Penalty
  // ---------------------------------------------------------------------------
  /// In a power over, every wicket costs the batting side 5 runs.  Outside a
  /// power over the penalty is 0.
  static int calculateWicketPenalty({
    required bool isPowerOver,
  }) {
    if (isPowerOver) return -5;
    return 0;
  }

  // ---------------------------------------------------------------------------
  // Innings Completion
  // ---------------------------------------------------------------------------
  /// Returns true when the current innings should end.
  ///
  /// * All overs bowled  ->  innings over.
  /// * Without Last Man Standing:  wickets >= players - 1  (need two batsmen).
  /// * With Last Man Standing:  wickets >= players  (everyone dismissed; the
  ///   last batsman was batting alone until he got out).
  static bool isInningsComplete({
    required int wickets,
    required int maxWickets,
    required int ballsBowled,
    required int totalBalls,
    required bool lastManStanding,
  }) {
    // All overs bowled.
    if (ballsBowled >= totalBalls) return true;

    if (lastManStanding) {
      // Last man can bat alone, innings ends only when ALL players are out.
      // maxWickets is playersPerTeam - 1 by convention, so "all out" under LMS
      // means the last man himself got out, i.e. wickets > maxWickets.
      return wickets > maxWickets;
    } else {
      // Normal rules: need two batsmen at the crease.
      return wickets >= maxWickets;
    }
  }

  // ---------------------------------------------------------------------------
  // Strike Rotation
  // ---------------------------------------------------------------------------
  /// Returns true if the strike should change after a delivery.
  ///
  /// Odd runs flip the strike.  At the end of an over the strike also flips,
  /// so odd runs on the last ball of an over cancel the over-change (net: no
  /// change).
  static bool shouldChangeStrike(int runsScored, bool isOverComplete, {bool isLastManStanding = false}) {
    // Last Man Standing: solo batsman ALWAYS stays on strike
    if (isLastManStanding) return false;

    bool oddRuns = runsScored % 2 != 0;
    if (isOverComplete) {
      // Over change itself flips strike; odd runs cancel it out.
      return !oddRuns;
    }
    return oddRuns;
  }

  // ---------------------------------------------------------------------------
  // Legal Ball Check
  // ---------------------------------------------------------------------------
  /// A legal delivery is one that is neither a wide nor a no-ball.
  static bool isLegalBall(Ball ball) {
    return !ball.isWide && !ball.isNoBall;
  }

  // ---------------------------------------------------------------------------
  // Over Completion
  // ---------------------------------------------------------------------------
  static bool isOverComplete(int legalBallsInOver) {
    return legalBallsInOver >= 6;
  }

  // ---------------------------------------------------------------------------
  // Bowler Limit
  // ---------------------------------------------------------------------------
  static bool canBowlerBowl({
    required double oversBowled,
    required bool bowlerLimitEnabled,
    required int maxOversPerBowler,
  }) {
    if (!bowlerLimitEnabled) return true;
    return oversBowled < maxOversPerBowler;
  }

  // ---------------------------------------------------------------------------
  // Power Over Activation
  // ---------------------------------------------------------------------------
  static bool canActivatePowerOver({
    required bool powerOverEnabled,
    required int powerOversUsed,
    required int maxPowerOvers,
  }) {
    if (!powerOverEnabled) return false;
    return powerOversUsed < maxPowerOvers;
  }

  // ---------------------------------------------------------------------------
  // Free Hit
  // ---------------------------------------------------------------------------
  /// The delivery immediately after a no-ball is a free hit.
  ///
  /// It carries over when the free hit is itself a wide.
  static bool isNextBallFreeHit(Ball previousBall) {
    return previousBall.isNoBall ||
        (previousBall.isFreeHit && previousBall.isWide);
  }

  /// The ways a batter can be out on this kind of delivery.
  ///
  /// A free hit follows the no-ball rule even when it is itself a wide.
  static List<WicketType> allowedWickets({
    bool isWide = false,
    bool isNoBall = false,
    bool isFreeHit = false,
  }) {
    if (isNoBall || isFreeHit) return const [WicketType.runOut];
    if (isWide) {
      return const [
        WicketType.stumped,
        WicketType.runOut,
        WicketType.hitWicket,
      ];
    }
    return const [
      WicketType.bowled,
      WicketType.caught,
      WicketType.lbw,
      WicketType.runOut,
      WicketType.stumped,
      WicketType.hitWicket,
    ];
  }

  static bool isWicketAllowed(Ball ball) {
    final type = ball.wicketType;
    if (type == null ||
        type == WicketType.retiredHurt ||
        type == WicketType.retiredOut) {
      return true;
    }
    return allowedWickets(
      isWide: ball.isWide,
      isNoBall: ball.isNoBall,
      isFreeHit: ball.isFreeHit,
    ).contains(type);
  }

  /// Six legal balls with nothing charged to the bowler. Byes and leg byes do
  /// not spoil a maiden; wides and no-balls do.
  static bool isMaiden(Iterable<Ball> over) =>
      over.where((b) => b.isLegal).length == 6 &&
      over.every((b) => b.bowlerRuns == 0);

  // ---------------------------------------------------------------------------
  // Target & Chase
  // ---------------------------------------------------------------------------
  static int calculateTarget(int firstInningsRuns) {
    return firstInningsRuns + 1;
  }

  static bool hasChasingTeamWon(int currentRuns, int target) {
    return currentRuns >= target;
  }

  // ---------------------------------------------------------------------------
  // Run Rates
  // ---------------------------------------------------------------------------
  /// Current Run Rate (runs per over).
  static double calculateCRR(int runs, int ballsBowled) {
    if (ballsBowled == 0) return 0.0;
    return (runs / ballsBowled) * 6;
  }

  /// Required Run Rate for the chasing team.
  static double calculateRRR(int runsNeeded, int ballsRemaining) {
    if (ballsRemaining <= 0) return double.infinity;
    return (runsNeeded / ballsRemaining) * 6;
  }

  /// Net Run Rate (used for tournament standings).
  /// Balls to count for net run rate. A side that is bowled out is counted as
  /// having faced its full quota of overs.
  static int ballsForNRR({
    required int ballsFaced,
    required int wickets,
    required MatchConfig config,
  }) {
    final allOutAt = config.lastManStandingEnabled
        ? config.playersPerTeam
        : config.playersPerTeam - 1;
    return wickets >= allOutAt ? config.totalOvers * 6 : ballsFaced;
  }

  static double calculateNRR({
    required int totalRunsScored,
    required int totalBallsFaced,
    required int totalRunsConceded,
    required int totalBallsBowled,
  }) {
    if (totalBallsFaced == 0 || totalBallsBowled == 0) return 0.0;
    double scoringRate = (totalRunsScored / totalBallsFaced) * 6;
    double concedingRate = (totalRunsConceded / totalBallsBowled) * 6;
    return scoringRate - concedingRate;
  }

  // ---------------------------------------------------------------------------
  // Super Over
  // ---------------------------------------------------------------------------
  /// A super over ends when 2 wickets fall or 6 legal balls are bowled.
  static bool isSuperOverComplete(int wickets, int ballsBowled) {
    return wickets >= 2 || ballsBowled >= 6;
  }

  // ---------------------------------------------------------------------------
  // Match Result
  // ---------------------------------------------------------------------------
  /// Produces a human-readable result string such as:
  ///   "Team A won by 42 runs"
  ///   "Team B won by 5 wickets"
  ///   "Match tied"
  ///   "Team A won the Super Over"
  /// The team that batted in the first innings, for any match — including ones
  /// saved before `battedFirstTeamId` existed.
  static Team? teamThatBattedFirst(CricketMatch match) {
    final id = match.battedFirstTeamId;
    if (id != null) {
      if (id == match.team1.id) return match.team1;
      if (id == match.team2.id) return match.team2;
    }
    // Legacy fallback: before the innings break the batting side is the
    // first-batting side; after it, the sides have been swapped.
    final current =
        match.currentInnings == 1 ? match.battingTeam : match.bowlingTeam;
    return current;
  }

  /// The team whose score is in the live `innings1` fields.
  ///
  /// In a super over that is not the side that batted first in the match: the
  /// side batting second bats first in the super over.
  static Team? firstInningsTeam(CricketMatch match) {
    if (!match.isSuperOver) return teamThatBattedFirst(match);
    return match.currentInnings == 1 ? match.battingTeam : match.bowlingTeam;
  }

  static String getMatchResult({required CricketMatch match}) {
    final team1 = match.team1;
    final team2 = match.team2;

    final inn1Runs = match.innings1Runs;
    final inn2Runs = match.innings2Runs;
    final inn2Wickets = match.innings2Wickets;

    // Determine which team batted first and which chased.
    //
    // NOTE: this must come from battedFirstTeamId, never from battingTeam —
    // battingTeam is swapped at the innings break, so by the time a result is
    // produced it points at the CHASING side and every result string came out
    // naming the wrong team.
    final Team battingFirst;
    final Team battingSecond;
    if (firstInningsTeam(match)?.id == team2.id) {
      battingFirst = team2;
      battingSecond = team1;
    } else {
      battingFirst = team1;
      battingSecond = team2;
    }

    // Super over result.
    if (match.isSuperOver) {
      if (inn1Runs > inn2Runs) {
        return '${battingFirst.name} won the Super Over';
      } else if (inn2Runs > inn1Runs) {
        return '${battingSecond.name} won the Super Over';
      } else {
        return 'Super Over tied';
      }
    }

    // Normal result.
    if (inn1Runs == inn2Runs) {
      return 'Match tied';
    }

    if (inn2Runs >= inn1Runs + 1) {
      // Chasing team won.
      // Last Man Standing plays on until everyone is out.
      int maxWickets = match.config.lastManStandingEnabled
          ? match.config.playersPerTeam
          : match.config.playersPerTeam - 1;
      int wicketsRemaining = maxWickets - inn2Wickets;
      return '${battingSecond.name} won by $wicketsRemaining wicket${wicketsRemaining == 1 ? '' : 's'}';
    } else {
      // Batting first team won (chasing team couldn't reach target).
      int runMargin = inn1Runs - inn2Runs;
      return '${battingFirst.name} won by $runMargin run${runMargin == 1 ? '' : 's'}';
    }
  }

  // ---------------------------------------------------------------------------
  // Qualification Scenario Calculator (Tournament)
  // ---------------------------------------------------------------------------
  /// Returns a map describing what [team] needs from its [remainingMatches] to
  /// qualify, given the current [pointsTable].  Returns null if qualification
  /// is impossible.
  ///
  /// Keys in the returned map:
  ///   'canQualify'        : bool
  ///   'mustWin'           : int   (number of remaining matches to win)
  ///   'nrrTarget'         : double? (minimum NRR improvement needed, if any)
  ///   'description'       : String (human-readable scenario)
  static Map<String, dynamic>? calculateQualificationScenario({
    required Team team,
    required List<CricketMatch> remainingMatches,
    required List<Team> pointsTable,
  }) {
    if (remainingMatches.isEmpty) {
      // No matches left -- already qualified or not.
      final rank = pointsTable.indexWhere((t) => t.id == team.id) + 1;
      if (rank <= (pointsTable.length / 2).ceil() && rank > 0) {
        return {
          'canQualify': true,
          'mustWin': 0,
          'nrrTarget': null,
          'description': '${team.name} have already qualified (rank #$rank).',
        };
      }
      return null; // cannot qualify
    }

    // Count how many of the remaining matches involve this team.
    final teamMatches = remainingMatches
        .where((m) => m.team1.id == team.id || m.team2.id == team.id)
        .toList();

    final currentPoints = team.points;
    final maxPossiblePoints = currentPoints + (teamMatches.length * 2);

    // Check if even winning everything is enough.
    // Sort points table descending.
    final sorted = List<Team>.from(pointsTable)
      ..sort((a, b) => b.points.compareTo(a.points));
    final qualifySlots = (sorted.length / 2).ceil();

    // Count how many teams already have more points than our max.
    int teamsAbove = 0;
    for (final t in sorted) {
      if (t.id == team.id) continue;
      if (t.points > maxPossiblePoints) teamsAbove++;
    }

    if (teamsAbove >= qualifySlots) {
      return null; // mathematically eliminated
    }

    // Simple heuristic: how many must-wins.
    // Find the points of the team currently at the cutoff.
    if (sorted.isEmpty) return null; // guard: sorted[-1] would throw
    final int cutoffIndex =
        max(0, min(qualifySlots - 1, sorted.length - 1));
    final cutoffTeam = sorted[cutoffIndex];
    final pointsNeeded = cutoffTeam.points - currentPoints;
    final winsNeeded = (pointsNeeded / 2).ceil().clamp(0, teamMatches.length);

    final needsNRR = (currentPoints + winsNeeded * 2) == cutoffTeam.points;
    final double? nrrTarget = needsNRR ? (cutoffTeam.nrr - team.nrr) : null;

    String desc;
    if (winsNeeded <= 0) {
      desc =
          '${team.name} are in a strong position. A win in any remaining match should seal qualification.';
    } else if (winsNeeded >= teamMatches.length) {
      desc =
          '${team.name} must win all $winsNeeded remaining match${winsNeeded == 1 ? '' : 'es'}';
      if (needsNRR) {
        desc += ' and improve NRR by ${nrrTarget!.toStringAsFixed(3)}';
      }
      desc += ' to qualify.';
    } else {
      desc =
          '${team.name} need to win at least $winsNeeded of their ${teamMatches.length} remaining match${teamMatches.length == 1 ? '' : 'es'} to qualify.';
    }

    return {
      'canQualify': true,
      'mustWin': winsNeeded,
      'nrrTarget': nrrTarget,
      'description': desc,
    };
  }

  // ---------------------------------------------------------------------------
  // Player of the Match
  // ---------------------------------------------------------------------------
  /// Scores every player from both teams and returns the one with the highest
  /// combined performance.
  ///
  /// Scoring weights:
  ///   +1   per run scored
  ///   +20  per wicket taken
  ///   +0.5 per ball faced (survival value)
  ///   -0.3 per run conceded
  ///   +10  per catch
  ///   +8   per run-out effected
  ///   +5   bonus for strike-rate > 150
  ///   +5   bonus for economy < 6
  static Player? calculatePlayerOfMatch(CricketMatch match) {
    final allPlayers = <Player>[
      ...match.team1.playingXI,
      ...match.team2.playingXI,
    ];

    if (allPlayers.isEmpty) return null;

    // Derive every figure from the ball log of BOTH innings.
    //
    // The live Player fields can't be used here: the innings break resets them,
    // so they only ever hold the second innings. And totalCatches/totalRunOuts
    // are career counters, so a veteran fielder used to win this on the
    // strength of catches taken in previous matches.
    final balls = match.isSuperOver
        ? <Ball>[...match.regularInnings1Balls, ...match.regularInnings2Balls]
        : <Ball>[...match.innings1Balls, ...match.innings2Balls];

    final runs = <String, int>{};
    final faced = <String, int>{};
    final wickets = <String, int>{};
    final conceded = <String, int>{};
    final legalBalls = <String, int>{};
    final catches = <String, int>{};
    final runOuts = <String, int>{};

    void bump(Map<String, int> m, String? k, int v) {
      if (k == null || k.isEmpty) return;
      m[k] = (m[k] ?? 0) + v;
    }

    for (final b in balls) {
      if (b.isFaced) bump(faced, b.batsmanId, 1);
      bump(runs, b.batsmanId, b.batterRuns);
      if (b.isLegal) bump(legalBalls, b.bowlerId, 1);
      bump(conceded, b.bowlerId, b.bowlerRuns);
      if (b.isBowlerWicket) bump(wickets, b.bowlerId, 1);

      // Fielding, this match only.
      if (b.isWicket) {
        bump(catches, b.caughtById, 1);
        bump(runOuts, b.runOutById, 1);
      }
    }

    Player? best;
    double bestScore = double.negativeInfinity;

    for (final p in allPlayers) {
      final pRuns = runs[p.id] ?? 0;
      final pFaced = faced[p.id] ?? 0;
      final pWickets = wickets[p.id] ?? 0;
      final pConceded = conceded[p.id] ?? 0;
      final pLegal = legalBalls[p.id] ?? 0;

      double score = 0;

      // Batting contribution.
      score += pRuns * 1.0;
      if (pFaced > 0) {
        score += pFaced * 0.5;
        final sr = (pRuns / pFaced) * 100;
        if (sr > 150) score += 5;
      }

      // Bowling contribution. Economy is runs per SIX balls, so convert the
      // ball count to overs rather than dividing by "3.4"-style notation.
      score += pWickets * 20.0;
      if (pLegal > 0) {
        final economy = pConceded / (pLegal / 6.0);
        if (economy < 6) score += 5;
        score -= pConceded * 0.3;
      }

      // Fielding contribution.
      score += (catches[p.id] ?? 0) * 10.0;
      score += (runOuts[p.id] ?? 0) * 8.0;

      if (score > bestScore) {
        bestScore = score;
        best = p;
      }
    }

    return best;
  }

  // ---------------------------------------------------------------------------
  // Available Batsmen
  // ---------------------------------------------------------------------------
  /// Returns batsmen who are eligible to come in: either yet to bat or
  /// previously retired hurt.
  static List<Player> getAvailableBatsmen(List<Player> playingXI) {
    return playingXI
        .where(
            (p) => p.status == PlayerStatus.yetToBat || p.status == PlayerStatus.retiredHurt)
        .toList();
  }

  // ---------------------------------------------------------------------------
  // Available Bowlers
  // ---------------------------------------------------------------------------
  /// Returns players who have not exceeded their bowling quota.  If the bowler
  /// limit is disabled everyone is available.
  static List<Player> getAvailableBowlers(
    List<Player> playingXI,
    bool bowlerLimitEnabled,
    int maxOvers,
  ) {
    if (!bowlerLimitEnabled) return List.from(playingXI);
    return playingXI.where((p) => p.oversBowled < maxOvers).toList();
  }

  // ---------------------------------------------------------------------------
  // Suggest Bowler
  // ---------------------------------------------------------------------------
  /// Picks the best bowling option from [availableBowlers], filtering out the
  /// bowler who just finished the previous over ([lastBowlerId]) because a
  /// bowler cannot bowl two consecutive overs.
  ///
  /// Tie-break: fewest overs bowled (spread the workload), then best career
  /// economy (fewest totalRunsConceded per totalOversBowled).
  static Player? suggestBowler(
    List<Player> availableBowlers,
    String? lastBowlerId,
  ) {
    final candidates = availableBowlers
        .where((p) => p.id != lastBowlerId)
        .toList();

    if (candidates.isEmpty) return null;

    candidates.sort((a, b) {
      // Primary: least overs bowled in this match.
      int cmp = a.oversBowled.compareTo(b.oversBowled);
      if (cmp != 0) return cmp;

      // Secondary: best career economy (lower is better).
      double econA = a.totalOversBowled > 0
          ? a.totalRunsConceded / a.totalOversBowled
          : double.infinity;
      double econB = b.totalOversBowled > 0
          ? b.totalRunsConceded / b.totalOversBowled
          : double.infinity;
      return econA.compareTo(econB);
    });

    return candidates.first;
  }

  // ---------------------------------------------------------------------------
  // Suggest Batsman
  // ---------------------------------------------------------------------------
  /// From the list of available batsmen, suggests the one with the highest
  /// career strike rate.  Falls back to career runs if strike rates are equal.
  static Player? suggestBatsman(List<Player> availableBatsmen) {
    if (availableBatsmen.isEmpty) return null;

    final sorted = List<Player>.from(availableBatsmen)
      ..sort((a, b) {
        double srA =
            a.totalBallsFaced > 0 ? a.totalRunsScored / a.totalBallsFaced : 0;
        double srB =
            b.totalBallsFaced > 0 ? b.totalRunsScored / b.totalBallsFaced : 0;
        int cmp = srB.compareTo(srA); // descending
        if (cmp != 0) return cmp;
        return b.totalRunsScored.compareTo(a.totalRunsScored); // descending
      });

    return sorted.first;
  }
}
