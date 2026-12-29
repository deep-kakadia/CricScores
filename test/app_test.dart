import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cric_scores/database/database_helper.dart';
import 'package:cric_scores/main.dart';
import 'package:cric_scores/models/match.dart';
import 'package:cric_scores/models/tournament.dart';
import 'package:cric_scores/providers/match_provider.dart';
import 'package:cric_scores/screens/match_setup/create_team_screen.dart';
import 'package:cric_scores/screens/tournament/tournament_details_screen.dart';
import 'package:cric_scores/theme/app_colors.dart';

import 'support/app_harness.dart';

void main() {
  setUpAll(setUpHarness);

  testWidgets('switching to dark recolours the open screen, and is remembered',
      (tester) async {
    setPhone(tester, const Size(390, 844));
    final matches = MatchProvider();
    await tester.pumpWidget(CricScoresApp(matches: matches));
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0; i < 12; i++) {
      await work(tester);
    }
    expect(find.text('New match'), findsOneWidget);

    Color pageColour() => Theme.of(tester.element(find.text('New match')))
        .scaffoldBackgroundColor;
    Color chevron() => tester
        .widgetList<Icon>(find.byIcon(Icons.chevron_right_rounded))
        .first
        .color!;
    final lightPage = pageColour(), lightChevron = chevron();

    matches.toggleTheme();
    await work(tester);
    expect(pageColour(), isNot(lightPage));
    expect(chevron(), isNot(lightChevron),
        reason: 'colours read directly must follow too');

    final reopened = MatchProvider();
    await tester.runAsync(reopened.loadPreferences);
    expect(reopened.isDarkMode, isTrue);

    matches.toggleTheme();
    await work(tester);
    expect(chevron(), lightChevron);
    AppColors.isDark = false;
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('correcting a name keeps the player and their record',
      (tester) async {
    setPhone(tester, const Size(390, 844));
    final h = AppHarness();
    final team = buildTeam('Royals', ['Aa', 'Bb', 'Cc', 'Dd', 'Ee']);
    final ids = [for (final p in team.squad) p.id];
    await tester.runAsync(() => DatabaseHelper.instance.insertTeam(team));
    await tester
        .pumpWidget(h.wrap(CreateTeamScreen(initialTeam: team), pushed: true));
    await work(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Bb'), 'Bobby');
    await tapText(tester, 'Update Team');

    final saved = (await tester.runAsync(DatabaseHelper.instance.getAllTeams))!
        .firstWhere((t) => t.id == team.id);
    expect({for (final p in saved.squad) p.id}, ids.toSet());
    expect(saved.squad.firstWhere((p) => p.id == ids[1]).name, 'Bobby');
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('tournament stats keep the main match after a super over',
      (tester) async {
    setPhone(tester, const Size(390, 844));
    final h = AppHarness();
    late Tournament cup;
    await tester.runAsync(() async {
      await clearDatabase();
      cup = Tournament(name: 'Tie Cup', numberOfGroups: 1, teams: [
        for (final n in ['Reds', 'Blues'])
          buildTeam(n, [for (var i = 1; i <= 11; i++) '$n $i']),
      ]);
      cup.groups = h.tournament.autoAssignGroups(cup.teams, 1);
      await h.tournament.createTournament(cup);
      await h.tournament.generateAndStoreGroupFixtures();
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
      await openInnings(h.match);
      await playBalls(h.match, '600000');
      await h.match.startSecondInnings();
      await openInnings(h.match);
      await playBalls(h.match, '600000');
      await h.match.startSuperOver();
      await openInnings(h.match);
      await playBalls(h.match, '000000');
      await h.match.startSecondInnings();
      await openInnings(h.match);
      await playBalls(h.match, '4');
      expect(h.match.currentMatch!.isMatchComplete, isTrue);
      await h.tournament.loadTournament(cup.id);
    });
    await tester.pumpWidget(
        h.wrap(TournamentDetailsScreen(tournamentId: cup.id)));
    await work(tester);
    await tester.tap(find.widgetWithText(Tab, 'Stats'));
    await work(tester);
    // Six in the main match. The four in the super over is not counted.
    expect(find.text('6 pts'), findsWidgets);
    expect(find.text('4 pts'), findsNothing);
    await tester.pump(const Duration(seconds: 30));
  });
}
