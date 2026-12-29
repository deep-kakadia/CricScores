import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cric_scores/models/match.dart';
import 'package:cric_scores/models/tournament.dart';
import 'package:cric_scores/screens/auth/login_screen.dart';
import 'package:cric_scores/screens/auth/signup_screen.dart';
import 'package:cric_scores/screens/chatbot/chatbot_screen.dart';
import 'package:cric_scores/screens/ground_preview/ground_preview_screen.dart';
import 'package:cric_scores/screens/home/home_screen.dart';
import 'package:cric_scores/screens/home/join_live_screen.dart';
import 'package:cric_scores/screens/home/match_history_screen.dart';
import 'package:cric_scores/screens/live/join_match_screen.dart';
import 'package:cric_scores/screens/live/live_viewer_screen.dart';
import 'package:cric_scores/screens/match_setup/create_team_screen.dart';
import 'package:cric_scores/screens/match_setup/match_setup_screen.dart';
import 'package:cric_scores/screens/match_setup/playing_xi_screen.dart';
import 'package:cric_scores/screens/match_setup/toss_screen.dart';
import 'package:cric_scores/screens/scorecard/player_profile_screen.dart';
import 'package:cric_scores/screens/scorecard/scorecard_screen.dart';
import 'package:cric_scores/screens/scoring/scoring_screen.dart';
import 'package:cric_scores/screens/settings/settings_screen.dart';
import 'package:cric_scores/screens/tournament/create_tournament_screen.dart';
import 'package:cric_scores/screens/tournament/points_table_screen.dart';
import 'package:cric_scores/screens/tournament/tournament_details_screen.dart';
import 'package:cric_scores/providers/live_provider.dart';

import 'support/app_harness.dart';
import 'support/fake_live_service.dart';

/// Draws every screen with real match data on several phones. Flutter reports
/// any text or button that does not fit as an error, which fails the test.
void main() {
  setUpAll(setUpHarness);

  const looks = {
    'light': (Size(390, 844), false, 1.0),
    'dark': (Size(390, 844), true, 1.0),
    'small': (Size(320, 640), false, 1.0),
    'bigtext': (Size(360, 740), false, 1.3),
  };

  for (final MapEntry(key: look, value: (size, dark, scale)) in looks.entries) {
    testWidgets('every screen fits: $look', (tester) async {
      setPhone(tester, size);
      await tester.runAsync(clearDatabase);
      final report = FlutterError.onError;
      addTearDown(() => FlutterError.onError = report);
      final server = FakeLiveServer();
      final h = AppHarness(
          live: LiveProvider(service: FakeLiveService(server), available: true));
      late CricketMatch match, done;
      late Tournament cup;
      await tester.runAsync(() async {
        // One finished match, then one halfway through the chase.
        done = await startMatch(h.match, a: 'Lakeside CC', b: 'Royals', overs: 2);
        await playBalls(h.match, '14061X420112');
        await h.match.startSecondInnings();
        await openInnings(h.match);
        await playBalls(h.match, '1X0610');
        await playBalls(h.match, '201X10');
        match = await startMatch(h.match);
        await playBalls(h.match, firstInnings);
        await h.match.startSecondInnings();
        await openInnings(h.match);
        await playBalls(h.match, '1406w12X04011640112X0');
        await h.live.startBroadcast(match);
        final scorerSide = server.snapshots[match.id];
        expect(scorerSide, isNotNull);
        cup = Tournament(
          name: 'Summer Cup',
          teams: [
            buildTeam('Riverside Cricket Club', ['A One', 'B Two']),
            buildTeam('Kings XI', ['C Three', 'D Four']),
            buildTeam('Royals', ['E Five', 'F Six']),
            buildTeam('Lakeside', ['G Seven', 'H Eight']),
          ],
        );
        cup.groups = h.tournament.autoAssignGroups(cup.teams, 2);
        cup.numberOfGroups = 2;
        await h.tournament.createTournament(cup);
        await h.tournament.generateAndStoreGroupFixtures();
        await h.match.loadAllMatches();
      });

      final viewer = AppHarness(
          live: LiveProvider(service: FakeLiveService(server), available: true));
      await tester.runAsync(() => viewer.live.watchByKey(match.joinKey!));

      final setup = {
        'team1': match.team1,
        'team2': match.team2,
        'config': match.config,
        'matchType': MatchType.random,
      };
      final screens = <String, (Widget, Object?, AppHarness)>{
        '01_home': (const HomeScreen(), null, h),
        '02_scoring': (const ScoringScreen(), null, h),
        '03_watching': (const LiveViewerScreen(), null, viewer),
        '04_join': (const JoinMatchScreen(), null, h),
        '05_wifi': (const JoinLiveScreen(), null, h),
        '06_result': (ScorecardScreen(match: done), null, h),
        '07_history': (const MatchHistoryScreen(), null, h),
        '08_setup': (const MatchSetupScreen(), null, h),
        '09_players': (const PlayingXIScreen(), setup, h),
        '10_toss': (const TossScreen(), setup, h),
        '11_team': (const CreateTeamScreen(), null, h),
        '12_tournaments': (const CreateTournamentScreen(), null, h),
        '13_tournament': (TournamentDetailsScreen(tournamentId: cup.id), null, h),
        '14_points': (PointsTableScreen(tournamentId: cup.id), null, h),
        '15_player': (
          PlayerProfileScreen(player: match.team1.playingXI.first),
          null,
          h
        ),
        '16_settings': (const SettingsScreen(), null, h),
        '17_login': (const LoginScreen(), null, h),
        '18_signup': (const SignUpScreen(), null, h),
        '19_assistant': (const ChatbotScreen(), null, h),
        '20_shot': (
          const GroundPreviewScreen(runs: 4, groundType: GroundType.normal),
          null,
          h
        ),
      };

      final problems = <String>[];
      var showing = '';
      FlutterError.onError =
          (d) => problems.add('$showing: ${d.exceptionAsString().split('\n').first}');

      for (final MapEntry(key: name, value: (screen, args, harness))
          in screens.entries) {
        showing = name;
        await tester.pumpWidget(harness.wrap(screen,
            dark: dark, textScale: scale,
            arguments: args,
            pushed: !name.contains('home') && !name.contains('login')));
        await work(tester);
        await harness.capture(tester, '${name}_$look');

        // Every tab of the scorecard, not just the first.
        if (name == '03_watching' || name == '06_result') {
          for (final tab in [
            'Scorecard', 'Overs', 'Graphs', 'Squads', 'Commentary',
          ]) {
            showing = '$name $tab';
            await tester.ensureVisible(find.widgetWithText(Tab, tab));
            await tester.pump(const Duration(milliseconds: 400));
            await tester.tap(find.widgetWithText(Tab, tab));
            await work(tester);
            await harness.capture(tester, '${name}_${tab}_$look');
          }
        }
        await tester.pumpWidget(const SizedBox());
      }
      FlutterError.onError = report;

      h.live.dispose();
      viewer.live.dispose();
      await tester.pump(const Duration(seconds: 40));
      expect(problems, isEmpty);
    });

    testWidgets('every step and sheet fits: $look', (tester) async {
      setPhone(tester, size);
      await tester.runAsync(clearDatabase);
      final report = FlutterError.onError;
      addTearDown(() => FlutterError.onError = report);
      final h = AppHarness();
      late CricketMatch match;
      late Tournament cup;
      await tester.runAsync(() async {
        cup = Tournament(
          name: 'Summer Cup',
          numberOfGroups: 2,
          teams: [
            for (final n in ['Riverside CC', 'Kings XI', 'Royals', 'Lakeside'])
              buildTeam(n, [for (var i = 1; i <= 11; i++) '$n $i']),
          ],
        );
        cup.groups = h.tournament.autoAssignGroups(cup.teams, 2);
        await h.tournament.createTournament(cup);
        await h.tournament.generateAndStoreGroupFixtures();
        // Play one fixture to the end, so the table and stats have content.
        final f = cup.matches.first;
        await h.match.createMatch(CricketMatch(
          id: f.id,
          team1: f.team1,
          team2: f.team2,
          battingTeam: f.team1,
          bowlingTeam: f.team2,
          tossWonByTeamId: f.team1.id,
          tossDecision: 'bat',
          matchType: MatchType.tournament,
          tournamentId: cup.id,
          config: MatchConfig(totalOvers: 1),
        ));
        expect(h.match.currentMatch!.joinKey, f.joinKey,
            reason: 'a key already handed out must still work');
        await openInnings(h.match);
        await playBalls(h.match, '14X611');
        await h.match.startSecondInnings();
        await openInnings(h.match);
        await playBalls(h.match, '10X120');
        match = await startMatch(h.match);
        await playBalls(h.match, '14061');
      });

      final problems = <String>[];
      var showing = '';
      FlutterError.onError = (d) =>
          problems.add('$showing: ${d.exceptionAsString().split('\n').first}');
      Future<void> shot(String name) async {
        showing = name;
        await h.capture(tester, '${name}_$look');
      }

      Future<void> open(Widget screen) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
            h.wrap(screen, dark: dark, textScale: scale, pushed: true));
        await work(tester);
      }

      showing = 'setup';
      await open(const MatchSetupScreen());
      for (var step = 2; step <= 4; step++) {
        if (step == 4) {
          for (final team in ['Royals', 'Lakeside']) {
            await tapText(tester, 'Select a team');
            await tapText(tester, team);
          }
          await shot('30_setup_teams');
        }
        await tapText(tester, 'Next');
        await shot('30_setup_step$step');
      }
      await tapText(tester, 'Next');
      await shot('30_setup_step5');

      showing = 'scoring';
      await open(const ScoringScreen());
      await tapKey(tester, 'No ball');
      await tapKey(tester, 'Bye');
      await shot('31_noball_bye');
      await tapKey(tester, 'No ball');
      await tapKey(tester, 'Bye');
      await tapKey(tester, 'Wicket');
      await shot('31_wicket');
      await tapText(tester, 'Run out');
      await shot('31_runout');
      await tapText(tester, 'Record run out');
      await shot('31_next_batter');
      await tapText(tester, 'Undo last ball');
      await tapKey(tester, 'More');
      await shot('31_more');
      await tapText(tester, 'Correct a ball');
      await shot('31_correct_list');
      await tester.tap(find.byType(ListTile).first);
      await work(tester);
      await shot('31_correct_ball');
      await open(const ScoringScreen());
      await tapText(tester, 'Share');
      await shot('31_share');

      showing = 'graphs';
      await open(ScorecardScreen(match: match));
      await tapText(tester, 'Graphs');
      for (final g in [
        'Runs per over',
        'Wagon wheel',
        'Win chance',
        'Partnerships',
        'Ball by ball',
      ]) {
        await tapText(tester, g);
        await shot('32_$g');
      }

      showing = 'tournament';
      await open(TournamentDetailsScreen(tournamentId: cup.id));
      for (final t in ['Fixtures', 'Points table', 'Knockouts', 'Stats']) {
        await tapText(tester, t);
        await shot('33_${t.split(' ').first}');
      }

      await tester.pumpWidget(const SizedBox());
      FlutterError.onError = report;
      await tester.pump(const Duration(seconds: 40));
      expect(problems, isEmpty);
    });
  }
}
