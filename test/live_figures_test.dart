import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cric_scores/utils/match_view.dart';
import 'package:cric_scores/widgets/match_widgets.dart';

import 'support/app_harness.dart';

void main() {
  setUpAll(setUpHarness);

  /// The five numbers beside [name], left to right.
  List<String> row(WidgetTester tester, String name) =>
      tester.widget<StatRow>(find.byWidgetPredicate(
          (w) => w is StatRow && w.name == name)).cells;

  testWidgets('live figures match the balls bowled', (tester) async {
    setPhone(tester, const Size(390, 844));
    final h = AppHarness();
    await tester.runAsync(() async {
      await clearDatabase();
      await startMatch(h.match);
      // A maiden with a leg-side bye in it, then an over with runs and a wide.
      await playBalls(h.match, '00b000');
      await playBalls(h.match, '46w0002');
    });
    final m = h.match.currentMatch!;
    final v = MatchView(m);
    await tester.pumpWidget(h.wrap(Scaffold(
        body: ListView(children: [Scoreboard(view: v), AtTheCrease(v)]))));
    await work(tester);

    final byes = v.current.balls.where((b) => b.isBye).length;
    expect(byes, 1);
    final first = v.current.balls.first.bowlerId;
    final second = v.current.balls.last.bowlerId;
    expect(first, isNot(second));
    // Overs, maidens, runs, wickets, economy. A bye does not spoil a maiden.
    expect(row(tester, v.nameOf(first)), ['1.0', '1', '0', '0', '0.00']);
    expect(row(tester, v.nameOf(second)), ['1.0', '0', '13', '0', '13.00']);

    // Runs, balls, 4s, 6s, strike rate, worked out here by hand per batter.
    for (final id in [m.currentBatsmanStrikeId!, m.currentBatsmanNonStrikeId!]) {
      final mine =
          v.current.balls.where((b) => b.batsmanId == id && !b.isWide).toList();
      final runs = mine.fold(0, (s, b) => s + (b.isBye ? 0 : b.runsScored));
      expect(row(tester, v.nameOf(id)), [
        '$runs',
        '${mine.length}',
        '${mine.where((b) => b.runsScored == 4).length}',
        '${mine.where((b) => b.runsScored == 6).length}',
        (runs * 100 / mine.length).toStringAsFixed(1),
      ]);
    }
    // 14 from two overs.
    expect(find.text('CRR 7.00'), findsOneWidget);
    expect(find.textContaining('RRR'), findsNothing);

    // The chase: both rates, side by side.
    await tester.runAsync(() async {
      await h.match.startSecondInnings();
      await openInnings(h.match);
      await playBalls(h.match, '100000');
    });
    final chase = MatchView(h.match.currentMatch!);
    await tester.pumpWidget(const SizedBox());
    await tester
        .pumpWidget(h.wrap(Scaffold(body: Scoreboard(view: chase))));
    await work(tester);
    final left = chase.ballsLeft;
    final need = (14 * 6 / left).toStringAsFixed(2);
    expect(find.text('CRR 1.00\nRRR $need'), findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
  });
}
