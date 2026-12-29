import 'dart:math' as math;
import 'dart:typed_data';

import '../models/ball.dart';
import '../models/match.dart';
import '../utils/match_view.dart';

/// Estimates who will win, by working through every way the remaining balls
/// could go: runs, dot balls and wickets.
///
/// How freely runs come is learned from the match itself, starting from what
/// is normal for its length, so a quick pitch and a slow one are both treated
/// fairly. It knows nothing about how good the individual players are.
class WinPredictor {
  WinPredictor._();

  /// How many balls of normal scoring the match has to outweigh.
  static const _priorBalls = 70;

  /// The chance, from 0 to 1, that the side batting first wins. A tie counts
  /// half to each. Leave [runs2] null until the first innings is over.
  static double firstTeamChance({
    required int totalBalls,
    required int wickets,
    required int runs1,
    required int out1,
    required int balls1,
    int? runs2,
    int out2 = 0,
    int balls2 = 0,
  }) {
    final overs = totalBalls / 6;
    final normal = overs <= 1
        ? 11.0
        : overs <= 6
            ? 9.5
            : overs <= 10
                ? 8.75
                : overs <= 20
                    ? 8.0
                    : overs <= 30
                        ? 6.5
                        : 5.5;
    final risk = overs <= 6 ? 65 : (overs <= 20 ? 55 : 35);
    final rate = (runs1 + (runs2 ?? 0) + normal / 6 * _priorBalls) /
        (balls1 + (runs2 == null ? 0 : balls2) + _priorBalls);
    // Quarter-of-a-run steps, so that work can be reused between balls.
    final pace = (rate * 24).round().clamp(10, 72);

    double chaseWins(List<double> reach, int need) {
      double at(int n) => n <= 0 ? 1 : (n < reach.length ? reach[n] : 0);
      return at(need) + (at(need - 1) - at(need)) / 2;
    }

    if (runs2 != null) {
      final reach = _reach(totalBalls - balls2, wickets - out2, pace, risk);
      return 1 - chaseWins(reach, runs1 + 1 - runs2);
    }

    final more = _reach(totalBalls - balls1, wickets - out1, pace, risk);
    final chase = _reach(totalBalls, wickets, pace, risk);
    var chance = 0.0;
    for (var n = 0; n < more.length; n++) {
      final exactly = more[n] - (n + 1 < more.length ? more[n + 1] : 0);
      chance += exactly * (1 - chaseWins(chase, runs1 + n + 1));
    }
    return chance.clamp(0.0, 1.0);
  }

  /// The side batting first's chance as a whole percentage, or null when there
  /// is nothing to predict: before the first ball, and once it is all over.
  static int? percent(MatchView view) {
    final match = view.match;
    if (match.isMatchComplete || view.first.balls.isEmpty) return null;
    final chasing = view.isChase || view.inningsOver;
    final chance = firstTeamChance(
      totalBalls: view.ballsPerInnings,
      wickets: wicketsIn(match, superOver: match.isSuperOver),
      runs1: view.first.runs,
      out1: view.first.wickets,
      balls1: view.first.legalBalls,
      runs2: chasing ? view.second.runs : null,
      out2: view.second.wickets,
      balls2: view.second.legalBalls,
    );
    // Nothing is certain until it has happened.
    return (chance * 100).round().clamp(1, 99);
  }

  /// The chance after each over of the main match, for the graph. `overs` runs
  /// on through the second innings.
  static List<({double overs, double chance})> history(CricketMatch match) {
    final view = MatchView.regular(match);
    final total = match.config.totalOvers * 6;
    final wickets = wicketsIn(match);
    if (view.first.balls.isEmpty) return const [];

    final out = [(overs: 0.0, chance: .5)];
    var runs1 = 0, out1 = 0, balls1 = 0;
    void walk(List<Ball> balls, bool chasing) {
      var runs = 0, gone = 0, legal = 0;
      for (final (i, b) in balls.indexed) {
        runs += teamRuns(b);
        if (b.isWicket && b.wicketType != WicketType.retiredHurt) gone++;
        if (b.isLegal) legal++;
        if (!chasing) (runs1, out1, balls1) = (runs, gone, legal);
        final overDone = b.isLegal && legal % 6 == 0;
        if (!overDone && i != balls.length - 1) continue;
        out.add((
          overs: ((chasing ? balls1 : 0) + legal) / 6,
          chance: firstTeamChance(
            totalBalls: total,
            wickets: wickets,
            runs1: runs1,
            out1: out1,
            balls1: balls1,
            runs2: chasing ? runs : null,
            out2: gone,
            balls2: legal,
          ),
        ));
      }
    }

    walk(view.first.balls, false);
    walk(view.second.balls, true);
    return out;
  }

  static int wicketsIn(CricketMatch match, {bool superOver = false}) =>
      superOver
          ? 2
          : match.config.playersPerTeam -
              (match.config.lastManStandingEnabled ? 0 : 1);

  // ---------------------------------------------------------------------------

  static final _known = <(int, int, int, int), Float64List>{};

  /// For each n, the chance of scoring at least n more with [balls] and
  /// [wickets] left. [pace] is runs a ball in 24ths, [risk] the chance of a
  /// wicket each ball in thousandths.
  ///
  /// Sides do not all bat at the average: some get stuck, and some go hard
  /// because they must. So this is a blend of a slower, a usual and a quicker
  /// innings, which keeps it from being too sure of itself.
  static Float64List _reach(int balls, int wickets, int pace, int risk) {
    balls = math.max(0, balls);
    wickets = math.max(0, wickets);
    if (balls == 0 || wickets == 0) return Float64List.fromList([1]);
    final key = (balls, wickets, pace, risk);
    final known = _known[key];
    if (known != null) return known;

    final top = math.min(balls * 6, (balls * pace / 24 * 2.2).ceil() + 24);
    final blend = Float64List(top + 1);
    for (final (speed, weight) in const [(.9, .4), (1.0, .35), (1.25, .25)]) {
      final one = _innings(balls, wickets, pace / 24 * speed, risk / 1000, top);
      for (var n = 0; n <= top; n++) {
        blend[n] += one[n] * weight;
      }
    }
    if (_known.length > 400) _known.clear();
    return _known[key] = blend;
  }

  static Float64List _innings(
      int balls, int wickets, double perBall, double out, int top) {
    final p = Float64List(7);
    for (final (r, chance) in _outcomes(perBall, 1 - out)) {
      p[r] = chance;
    }
    final p0 = p[0], p1 = p[1], p2 = p[2], p3 = p[3], p4 = p[4], p6 = p[6];

    // now[w][n + 6]: the chance of n more with w wickets left, built up one
    // ball at a time from none remaining. The first six places stand for
    // needing less than nothing, which is always managed.
    List<Float64List> blank() => List.generate(
        wickets + 1, (_) => Float64List(top + 7)..fillRange(0, 7, 1));
    var now = blank(), next = blank();
    for (var b = 1; b <= balls; b++) {
      final last = math.min(top, b * 6) + 6;
      for (var w = 1; w <= wickets; w++) {
        final same = now[w], fewer = now[w - 1], into = next[w];
        for (var i = 7; i <= last; i++) {
          into[i] = out * fewer[i] +
              p0 * same[i] +
              p1 * same[i - 1] +
              p2 * same[i - 2] +
              p3 * same[i - 3] +
              p4 * same[i - 4] +
              p6 * same[i - 6];
        }
      }
      (now, next) = (next, now);
    }
    return Float64List.sublistView(now[wickets], 6);
  }

  /// How often each score comes off a ball, leaning towards dots or boundaries
  /// until the average is [perBall].
  static List<(int, double)> _outcomes(double perBall, double share) {
    const usual = [(0, .36), (1, .37), (2, .08), (3, .01), (4, .12), (6, .06)];
    List<(int, double)> lean(double t) {
      final w = [for (final (r, p) in usual) (r, p * math.pow(t, r))];
      final sum = w.fold(0.0, (s, e) => s + e.$2);
      return [for (final (r, p) in w) (r, p / sum * share)];
    }

    var low = .2, high = 3.0;
    for (var i = 0; i < 30; i++) {
      final mid = (low + high) / 2;
      final mean = lean(mid).fold(0.0, (s, e) => s + e.$1 * e.$2);
      mean < perBall ? low = mid : high = mid;
    }
    return lean((low + high) / 2);
  }
}
