import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cric_scores/database/database_helper.dart';
import 'package:cric_scores/main.dart';
import 'package:cric_scores/providers/match_provider.dart';
import 'package:cric_scores/screens/match_setup/create_team_screen.dart';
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
}
