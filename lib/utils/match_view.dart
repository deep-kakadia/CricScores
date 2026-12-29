import '../engines/rule_engine.dart';
import '../models/ball.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../models/team.dart';

String formatOvers(int legalBalls) => '${legalBalls ~/ 6}.${legalBalls % 6}';

String plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : many ?? '${one}s'}';

/// One side's innings, always attached to the team that actually batted in it.
class InningsView {
  InningsView({
    required this.number,
    required this.team,
    required this.bowlingTeam,
    required int runs,
    required this.wickets,
    required this.legalBalls,
    required this.balls,
    required this.started,
  }) : runs = runs < 0 ? 0 : runs;

  final int number;
  final Team team;
  final Team bowlingTeam;

  /// Never below zero. A power-over wicket can take the stored total negative,
  /// which is kept exact for undo but is not a score anyone should read.
  final int runs;
  final int wickets;
  final int legalBalls;
  final List<Ball> balls;
  final bool started;

  String get score => '$runs/$wickets';
  String get overs => formatOvers(legalBalls);
  double get runRate => RuleEngine.calculateCRR(runs, legalBalls);
}

class BatterFigures {
  int runs = 0, balls = 0, fours = 0, sixes = 0;
  String get strikeRate =>
      balls == 0 ? '-' : (runs * 100 / balls).toStringAsFixed(1);
}

class BowlerFigures {
  int runs = 0, wickets = 0, legalBalls = 0, maidens = 0;
  String get overs => formatOvers(legalBalls);
  String get economy =>
      legalBalls == 0 ? '-' : (runs * 6 / legalBalls).toStringAsFixed(2);
  String get score => '$wickets/$runs';
}

class OverView {
  OverView(this.number, this.balls);

  /// Counting from zero, as balls are stored.
  final int number;
  final List<Ball> balls;

  int get runs => balls.fold(0, (sum, b) => sum + teamRuns(b));
}

/// What a delivery added to the total, power-over wicket penalty included.
int teamRuns(Ball b) =>
    b.runsScored +
    (b.isWicket
        ? RuleEngine.calculateWicketPenalty(isPowerOver: b.isPowerOver)
        : 0);

/// Everything the screens need to know about a match, worked out in one place
/// from the ball list. Home, scoring and both kinds of viewer all read this,
/// so they cannot disagree about who is batting or what is needed.
class MatchView {
  /// The match as it stands: the super over, if one is being played.
  MatchView(this.match) : _regular = false;

  /// The main match, ignoring any super over that followed.
  MatchView.regular(this.match) : _regular = match.isSuperOver;

  final CricketMatch match;
  final bool _regular;

  late final Team _firstTeam = (_regular
          ? RuleEngine.teamThatBattedFirst(match)
          : RuleEngine.firstInningsTeam(match)) ??
      match.battingTeam ??
      match.team1;
  late final Team _secondTeam =
      _firstTeam.id == match.team1.id ? match.team2 : match.team1;

  late final InningsView first = InningsView(
    number: 1,
    team: _firstTeam,
    bowlingTeam: _secondTeam,
    runs: _regular ? match.regularInnings1Runs : match.innings1Runs,
    wickets: _regular ? match.regularInnings1Wickets : match.innings1Wickets,
    legalBalls: _regular ? match.regularInnings1Overs : match.innings1Overs,
    balls: _regular ? match.regularInnings1Balls : match.innings1Balls,
    started: true,
  );

  late final InningsView second = InningsView(
    number: 2,
    team: _secondTeam,
    bowlingTeam: _firstTeam,
    runs: _regular ? match.regularInnings2Runs : match.innings2Runs,
    wickets: _regular ? match.regularInnings2Wickets : match.innings2Wickets,
    legalBalls: _regular ? match.regularInnings2Overs : match.innings2Overs,
    balls: _regular ? match.regularInnings2Balls : match.innings2Balls,
    started: _regular || match.innings2Status != InningsStatus.notStarted,
  );

  bool get isChase => _regular || match.currentInnings == 2;
  InningsView get current => isChase ? second : first;
  InningsView get other => isChase ? first : second;

  int get ballsPerInnings =>
      match.isSuperOver && !_regular ? 6 : match.config.totalOvers * 6;
  int get ballsLeft {
    final left = ballsPerInnings - current.legalBalls;
    return left > 0 ? left : 0;
  }

  int get target => RuleEngine.calculateTarget(match.innings1Runs);
  int get runsNeeded {
    final need = target - match.innings2Runs;
    return need > 0 ? need : 0;
  }

  double get requiredRate => RuleEngine.calculateRRR(runsNeeded, ballsLeft);

  bool get inningsOver => match.currentInnings == 1
      ? match.innings1Status == InningsStatus.completed
      : match.innings2Status == InningsStatus.completed;

  bool get isTied =>
      !match.isNoResult && match.innings1Runs == match.innings2Runs;

  /// The one line that matters most right now.
  String get headline {
    if (match.isMatchComplete) return match.result ?? 'Match finished';
    if (match.currentInnings == 1) {
      if (inningsOver) return '${second.team.name} need $target to win';
      if (current.balls.isEmpty) {
        return match.isSuperOver ? 'Super over' : 'Ready to start';
      }
      return currentRate;
    }
    return 'Need $runsNeeded from ${plural(ballsLeft, 'ball')}';
  }

  String get currentRate => 'CRR ${current.runRate.toStringAsFixed(2)}';

  /// What sits beside [headline]: both rates in a chase, one to a line.
  String? get headlineDetail {
    if (match.isMatchComplete || inningsOver) return null;
    if (match.currentInnings == 1) return '${plural(ballsLeft, 'ball')} left';
    return [
      currentRate,
      if (ballsLeft > 0) 'RRR ${requiredRate.toStringAsFixed(2)}',
    ].join('\n');
  }

  String get stage {
    if (match.isSuperOver) return 'Super over';
    if (inningsOver) return 'Innings break';
    return match.currentInnings == 1 ? '1st innings' : '2nd innings';
  }

  bool get isFreeHit =>
      current.balls.isNotEmpty &&
      RuleEngine.isNextBallFreeHit(current.balls.last);

  Player? get striker => player(match.currentBatsmanStrikeId);
  Player? get nonStriker => player(match.currentBatsmanNonStrikeId);
  Player? get bowler => player(match.currentBowlerId);

  Player? player(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final team in [match.team1, match.team2]) {
      for (final p in [...team.playingXI, ...team.squad]) {
        if (p.id == id) return p;
      }
    }
    return null;
  }

  String nameOf(String? id) => player(id)?.name ?? 'Unknown';

  BatterFigures batter(String? id, [InningsView? innings]) {
    final f = BatterFigures();
    for (final b in (innings ?? current).balls) {
      if (b.batsmanId != id) continue;
      f.runs += b.batterRuns;
      if (b.isFaced) f.balls++;
      if (b.isFour) f.fours++;
      if (b.isSix) f.sixes++;
    }
    return f;
  }

  BowlerFigures bowling(String? id, [InningsView? innings]) {
    final f = BowlerFigures();
    for (final b in (innings ?? current).balls) {
      if (b.bowlerId != id) continue;
      f.runs += b.bowlerRuns;
      if (b.isLegal) f.legalBalls++;
      if (b.isBowlerWicket) f.wickets++;
    }
    for (final o in oversOf(innings ?? current)) {
      if (o.balls.last.bowlerId == id && RuleEngine.isMaiden(o.balls)) {
        f.maidens++;
      }
    }
    return f;
  }

  /// Whoever bowled most recently before the current bowler: usually the one
  /// bowling from the other end.
  Player? get otherBowler {
    for (final b in current.balls.reversed) {
      if (b.bowlerId != match.currentBowlerId) return player(b.bowlerId);
    }
    return null;
  }

  late final List<OverView> overs = oversOf(current);

  static List<OverView> oversOf(InningsView innings) {
    final out = <OverView>[];
    for (final b in innings.balls) {
      if (out.isEmpty || out.last.number != b.overNumber) {
        out.add(OverView(b.overNumber, []));
      }
      out.last.balls.add(b);
    }
    return out;
  }

  /// The over being bowled now. Empty between overs.
  OverView get thisOver {
    final n = current.legalBalls ~/ 6;
    return overs.isNotEmpty && overs.last.number == n
        ? overs.last
        : OverView(n, []);
  }

  /// The most recent finished over.
  OverView? get lastOver {
    for (final o in overs.reversed) {
      if (o.number < current.legalBalls ~/ 6) return o;
    }
    return null;
  }

  /// Runs and legal balls since the last wicket.
  String get partnership {
    var runs = 0, legal = 0;
    for (final b in current.balls.reversed) {
      if (b.isWicket) break;
      runs += b.runsScored;
      if (b.isLegal) legal++;
    }
    return '${plural(runs, 'run')}, ${plural(legal, 'ball')}';
  }

  String? get lastWicket {
    for (final b in current.balls.reversed) {
      if (b.isWicket) {
        return '${_short(b.dismissedId)}, ${dismissal(b, short: true)}';
      }
    }
    return null;
  }

  String? get toss {
    final id = match.tossWonByTeamId;
    if (id == null) return null;
    final team = id == match.team1.id ? match.team1 : match.team2;
    return '${team.name}, chose to ${match.tossDecision ?? 'bat'}';
  }

  /// How a batter got out, written the way scorecards write it.
  String dismissal(Ball b, {bool short = false}) {
    String n(String? id) => short ? _short(id) : nameOf(id);
    final by = 'b ${n(b.bowlerId)}';
    return switch (b.wicketType) {
      WicketType.caught when b.caughtById == b.bowlerId => 'c & $by',
      WicketType.caught when b.caughtById != null => 'c ${n(b.caughtById)} $by',
      WicketType.caught => 'c $by',
      WicketType.lbw => 'lbw $by',
      WicketType.stumped => 'st $by',
      WicketType.hitWicket => 'hit wicket $by',
      WicketType.runOut when b.runOutById != null =>
        'run out (${n(b.runOutById)})',
      WicketType.runOut => 'run out',
      WicketType.retiredHurt => 'retired hurt',
      WicketType.retiredOut => 'retired out',
      _ => by,
    };
  }

  String _short(String? id) => nameOf(id).split(' ').last;

  /// A plain description of a delivery, for lists and screen readers.
  String describe(Ball b) {
    final parts = <String>[
      if (b.isWicket) 'Wicket, ${dismissal(b)}',
      if (b.isWide) plural(b.wideRuns, 'wide'),
      if (b.isNoBall) 'No ball',
      if (b.isBye) plural(b.byeRuns, 'bye'),
      if (b.isLegBye) plural(b.legByeRuns, 'leg bye'),
      if (b.batterRuns > 0) plural(b.batterRuns, 'run'),
    ];
    return parts.isEmpty ? 'No run' : parts.join(', ');
  }
}

/// What goes in a delivery's little box. Extras show the runs they added, so
/// the boxes always add up to the total beside them.
String ballLabel(Ball b) {
  if (b.isWicket) return b.runsScored > 0 ? 'W${b.runsScored}' : 'W';
  String extra(String tag) => b.runsScored > 1 ? '${b.runsScored}$tag' : tag;
  if (b.isWide) return extra('wd');
  if (b.isNoBall) return extra('nb');
  if (b.isBye) return '${b.runsScored}b';
  if (b.isLegBye) return '${b.runsScored}lb';
  return '${b.runsScored}';
}
