import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cric_scores/engines/score_actions.dart';
import 'package:cric_scores/models/match.dart';
import 'package:cric_scores/screens/match_setup/match_setup_screen.dart';
import 'package:cric_scores/screens/scorecard/scorecard_screen.dart';
import 'package:cric_scores/screens/scoring/scoring_panel.dart';
import 'package:cric_scores/screens/scoring/scoring_screen.dart';
import 'package:cric_scores/utils/match_view.dart';

import 'support/app_harness.dart';

/// Scores by tapping the real buttons, the way a scorer would.
void main() {
  setUpAll(setUpHarness);

  late AppHarness h;

  Future<void> begin(WidgetTester tester, {int overs = 2}) async {
    setPhone(tester, const Size(390, 844));
    h = AppHarness();
    h.match.setAsksShotZone(false);
    await tester
        .runAsync(() => startMatch(h.match, overs: overs, open: false));
    await tester.pumpWidget(h.wrap(const ScoringScreen(), pushed: true));
    await work(tester);
    addTearDown(() => tester.pump(const Duration(seconds: 30)));
  }

  CricketMatch match() => h.match.currentMatch!;
  InningsView now() => MatchView(match()).current;
  String facing() => MatchView(match()).striker!.name;

  Future<void> chooseOpeners(WidgetTester tester) async {
    expect(find.text('Who faces the first ball?'), findsOneWidget);
    await tapText(tester, 'Arjun Mehta');
    expect(find.text('Who is at the other end?'), findsOneWidget);
    await tapText(tester, 'Rohan Shah');
    expect(find.text('Who bowls first?'), findsOneWidget);
    await tapText(tester, 'Imran Sheikh');
  }

  Future<void> dots(WidgetTester tester, int n) async {
    for (var i = 0; i < n; i++) {
      await tapKey(tester, '0 runs');
    }
  }

  testWidgets('extras, alone and together', (tester) async {
    await begin(tester);
    await chooseOpeners(tester);

    await tapKey(tester, 'Wide');
    await tapKey(tester, '4 runs');
    expect(now().score, '5/0', reason: 'one for the wide and four run');
    expect(now().legalBalls, 0);

    await tapKey(tester, 'No ball');
    await tapKey(tester, 'Bye');
    await tapKey(tester, '2 runs');
    expect(now().score, '8/0', reason: 'one for the no ball and two byes');
    expect(now().legalBalls, 0);
    final ball = now().balls.last;
    expect(ball.batterRuns, 0);
    expect(ball.byeRuns, 2);
    expect(ball.bowlerRuns, 1, reason: 'byes are not charged to the bowler');

    expect(find.textContaining('Free hit'), findsWidgets);
    await tapKey(tester, 'Wicket');
    expect(find.text('Run out'), findsOneWidget);
    expect(find.text('Bowled'), findsNothing);
    expect(find.text('Caught'), findsNothing);
  });

  testWidgets('leg byes and byes count as balls faced, not batter runs',
      (tester) async {
    await begin(tester);
    await chooseOpeners(tester);
    await tapKey(tester, 'Leg bye');
    await tapKey(tester, '1 run');
    expect(now().score, '1/0');
    expect(now().legalBalls, 1);
    expect(facing(), 'Rohan Shah', reason: 'they crossed');
    final f = MatchView(match()).batter(match().team1.playingXI.first.id);
    expect((f.runs, f.balls), (0, 1));
  });

  testWidgets('a run out keeps its runs and asks who faces', (tester) async {
    await begin(tester);
    await chooseOpeners(tester);
    await tapKey(tester, 'Wicket');
    await tapText(tester, 'Run out');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Rohan Shah'));
    await tester.tap(find.widgetWithText(ChoiceChip, '1'));
    await tester.pump();
    await tapText(tester, 'Record run out');
    expect(now().score, '1/1');
    expect(find.text('Who bats next?'), findsOneWidget);
    await tapText(tester, 'Karan Patel');
    expect(find.text('Who faces the next ball?'), findsOneWidget);
    await tapText(tester, 'Karan Patel');
    expect(facing(), 'Karan Patel');
  });

  testWidgets('a wicket can be undone from the next batter question',
      (tester) async {
    await begin(tester);
    await chooseOpeners(tester);
    await tapKey(tester, 'Wicket');
    await tapText(tester, 'Bowled');
    expect(find.text('Who bats next?'), findsOneWidget);
    await tapText(tester, 'Undo last ball');
    expect(now().score, '0/0');
    expect(facing(), 'Arjun Mehta');
    expect(find.text('Who bats next?'), findsNothing);
  });

  testWidgets('the same bowler cannot bowl two overs running', (tester) async {
    await begin(tester);
    await chooseOpeners(tester);
    await dots(tester, 6);
    expect(find.text('Who bowls over 2?'), findsOneWidget);
    // Whoever just bowled is last in the list, and cannot be picked.
    await tester.drag(find.text('Aditya Verma'), const Offset(0, -600));
    await work(tester);
    expect(find.text('Bowled last over'), findsOneWidget);
    await tapText(tester, 'Imran Sheikh');
    expect(find.text('Who bowls over 2?'), findsOneWidget);
    await tapText(tester, 'Raj Thakkar');
    expect(MatchView(match()).bowler!.name, 'Raj Thakkar');
  });

  testWidgets('a tie goes to a super over and finishes', (tester) async {
    await begin(tester, overs: 1);
    await chooseOpeners(tester);
    await tapKey(tester, '1 run');
    await dots(tester, 5);
    expect(find.text('Innings over'), findsOneWidget);
    await tapText(tester, 'Start 2nd innings');
    await tapText(tester, 'Imran Sheikh');
    await tapText(tester, 'Aditya Verma');
    await tapText(tester, 'Karan Patel');
    await tapKey(tester, '1 run');
    await dots(tester, 5);
    expect(find.text('Scores are level'), findsOneWidget);
    await tapText(tester, 'Play a super over');

    // The side that batted second goes first.
    expect(match().isSuperOver, isTrue);
    expect(now().team.name, 'Kings XI');
    await tapText(tester, 'Imran Sheikh');
    await tapText(tester, 'Aditya Verma');
    await tapText(tester, 'Karan Patel');
    await dots(tester, 6);
    await tapText(tester, 'Start 2nd innings');
    await tapText(tester, 'Arjun Mehta');
    await tapText(tester, 'Rohan Shah');
    await tapText(tester, 'Imran Sheikh');
    await tapKey(tester, '1 run');
    expect(find.text('Match over'), findsOneWidget);
    expect(match().result, contains('Riverside CC'));
    await tapText(tester, 'See the scorecard');
    expect(find.byType(ScorecardScreen), findsOneWidget);
    expect(find.text('Super over'), findsWidgets);
  });

  testWidgets('where a shot went is asked, saved and can be turned off',
      (tester) async {
    await begin(tester);
    h.match.setAsksShotZone(true);
    await chooseOpeners(tester);
    await tapKey(tester, '4 runs');
    expect(find.text('Where did the shot go?'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.byType(AspectRatio)) +
        const Offset(90, 10));
    await work(tester);
    expect(now().score, '4/0');
    expect(now().balls.last.shotZone, isNotEmpty);
    await tapKey(tester, '1 run');
    await tapText(tester, 'Stop asking');
    expect(now().score, '5/0', reason: 'the run still counts');
    await tapKey(tester, '1 run');
    expect(now().score, '6/0');
  });

  testWidgets('a new match counts extras unless told otherwise',
      (tester) async {
    setPhone(tester, const Size(390, 844));
    h = AppHarness();
    await tester.pumpWidget(h.wrap(const MatchSetupScreen(), pushed: true));
    await work(tester);
    await tapText(tester, 'Next');
    await tapText(tester, 'Next');
    // Skip past choosing teams, which this test does not need.
    tester
        .widget<PageView>(find.byType(PageView))
        .controller!
        .jumpToPage(3);
    await work(tester);
    final extras = tester.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, 'Count extras'));
    expect(extras.value, isTrue);
  });

  testWidgets('a second phone can score, over the wire', (tester) async {
    setPhone(tester, const Size(390, 844));
    h = AppHarness();
    h.match.setAsksShotZone(false);
    await tester
        .runAsync(() => startMatch(h.match, overs: 1, open: false));
    // What the other phone holds: only ever a copy that came through JSON.
    CricketMatch copy() => CricketMatch.fromMap(
        jsonDecode(jsonEncode(match().toMap())) as Map<String, dynamic>);
    // Held with a counter: two copies of a match compare equal by id.
    var held = copy();
    final updates = ValueNotifier(0);

    await tester.pumpWidget(h.wrap(Scaffold(
      body: ValueListenableBuilder(
        valueListenable: updates,
        builder: (_, _, _) => ScoringPanel(
          match: held,
          onAction: (a) async {
            final sent = jsonDecode(jsonEncode(a)) as ScoreAction;
            await ScoreActions.apply(h.match, sent);
            held = copy();
            updates.value++;
          },
          onFinished: () {},
          onLeave: () {},
        ),
      ),
    )));
    await work(tester);
    await chooseOpeners(tester);
    await tapKey(tester, '4 runs');
    await tapKey(tester, 'Wicket');
    await tapText(tester, 'LBW');
    await tapText(tester, 'Karan Patel');
    await tapKey(tester, '1 run');
    expect(now().score, '5/1');
    await tapKey(tester, 'Undo');
    expect(now().score, '4/1');
    expect(facing(), 'Karan Patel');
    await tester.pump(const Duration(seconds: 30));
  });
}
