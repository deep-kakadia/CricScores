import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cric_scores/database/database_helper.dart';
import 'package:cric_scores/models/ball.dart';
import 'package:cric_scores/models/match.dart';
import 'package:cric_scores/models/player.dart';
import 'package:cric_scores/models/team.dart';
import 'package:cric_scores/providers/auth_provider.dart';
import 'package:cric_scores/providers/lan_provider.dart';
import 'package:cric_scores/providers/live_provider.dart';
import 'package:cric_scores/providers/match_provider.dart';
import 'package:cric_scores/providers/tournament_provider.dart';
import 'package:cric_scores/theme/app_colors.dart';
import 'package:cric_scores/theme/app_theme.dart';

/// Renders real screens, with real data scored through the real provider.
///
/// Set SCREENSHOT_DIR to also write each screen out as a PNG:
///   $env:SCREENSHOT_DIR="C:\shots"; flutter test test/screens_test.dart
final String? screenshotDir = Platform.environment['SCREENSHOT_DIR'];

Future<void> setUpHarness() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  final dir = Directory.systemTemp.createTempSync('cricscores_test');
  await databaseFactory.setDatabasesPath(dir.path);
  await _loadFonts();
}

/// Empties every table, so one test's teams never show up in the next.
Future<void> clearDatabase() async {
  final db = await DatabaseHelper.instance.database;
  final tables = await db.rawQuery("SELECT name FROM sqlite_master "
      "WHERE type = 'table' AND name NOT LIKE 'sqlite_%'");
  await db.execute('PRAGMA foreign_keys = OFF');
  for (final t in tables) {
    await db.delete(t['name'] as String);
  }
  await db.execute('PRAGMA foreign_keys = ON');
}

/// Tests draw every glyph as a box unless real fonts are loaded, which would
/// make both the pictures and the overflow checks meaningless.
Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final fonts = '$root/bin/cache/artifacts/material_fonts';
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final file = File('$fonts/$f');
      if (!file.existsSync()) return;
      loader.addFont(
          file.readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await loader.load();
  }

  await load('Roboto', [
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
    'roboto-black.ttf',
  ]);
  await load('MaterialIcons', ['materialicons-regular.otf']);
}

const _names1 = [
  'Arjun Mehta', 'Rohan Shah', 'Karan Patel', 'Dev Joshi', 'Nikhil Rao',
  'Sameer Khan', 'Vivek Nair', 'Harsh Desai', 'Manav Iyer', 'Yash Trivedi',
  'Parth Solanki',
];
const _names2 = [
  'Imran Sheikh', 'Aditya Verma', 'Rahul Chauhan', 'Siddharth Menon',
  'Jay Parmar', 'Ankit Bhatt', 'Tushar Gohil', 'Mihir Dave', 'Kunal Vyas',
  'Om Pandya', 'Raj Thakkar',
];

Team buildTeam(String name, List<String> players) {
  final squad = [for (final n in players) Player(name: n)];
  return Team(name: name, squad: squad, playingXI: List.of(squad));
}

/// Scores [script] through the provider. Each character is one delivery:
/// digits are runs, `w` a wide, `n` a no-ball, `b` a bye, `X` a wicket.
Future<void> playBalls(MatchProvider p, String script) async {
  const zones = ['cover', 'midWicket', 'straight', 'point', 'fineLeg'];
  var i = 0;
  for (final ch in script.split('')) {
    final m = p.currentMatch!;
    final bowlers = m.bowlingTeam!.playingXI;
    p.selectBowler(bowlers[6 + (p.currentOvers ~/ 6) % 5]);
    final out = ch == 'X';
    final runs = int.tryParse(ch) ?? (ch == 'b' ? 1 : 0);
    final striker = m.currentBatsmanStrikeId!;
    await p.recordBall(Ball(
      matchId: m.id,
      innings: m.currentInnings,
      overNumber: 0,
      ballNumber: 0,
      batsmanId: striker,
      bowlerId: m.currentBowlerId!,
      baseRuns: runs,
      isWide: ch == 'w',
      isNoBall: ch == 'n',
      isBye: ch == 'b',
      isWicket: out,
      wicketType: out ? WicketType.caught : null,
      outBatsmanId: out ? striker : null,
      caughtById: out ? bowlers[2].id : null,
      shotZone: runs > 0 ? zones[i % zones.length] : null,
    ));
    if (out && !m.isMatchComplete) {
      final next = m.battingTeam!.playingXI
          .where((x) => x.status == PlayerStatus.yetToBat);
      if (next.isNotEmpty) p.changeBatsman(striker, next.first);
    }
    i++;
  }
}

Future<void> openInnings(MatchProvider p) async {
  final m = p.currentMatch!;
  p.selectBatsman(m.battingTeam!.playingXI[0]);
  p.selectBatsman(m.battingTeam!.playingXI[1]);
  p.selectBowler(m.bowlingTeam!.playingXI[6]);
}

const firstInnings = '104w1210461X01402b1640112X04161021n4101461w20114X26140112';

Future<CricketMatch> startMatch(
  MatchProvider p, {
  String a = 'Riverside CC',
  String b = 'Kings XI',
  int overs = 8,
  bool open = true,
}) async {
  final t1 = buildTeam(a, _names1);
  final t2 = buildTeam(b, _names2);
  final m = CricketMatch(
    team1: t1,
    team2: t2,
    battingTeam: t1,
    bowlingTeam: t2,
    tossWonByTeamId: t1.id,
    tossDecision: 'bat',
    config: MatchConfig(
        totalOvers: overs,
        maxOversPerBowler: 4,
        powerOverEnabled: true,
        superOverEnabled: true),
  );
  await p.createMatch(m);
  if (open) await openInnings(p);
  return m;
}

class AppHarness {
  final match = MatchProvider();
  final tournament = TournamentProvider();
  final auth = AuthProvider();
  final lan = LanProvider();
  final LiveProvider live;

  AppHarness({LiveProvider? live}) : live = live ?? LiveProvider();

  final _boundary = GlobalKey();

  Widget wrap(Widget home,
      {bool dark = false,
      double textScale = 1,
      Object? arguments,
      bool pushed = false}) {
    AppColors.isDark = dark;
    return RepaintBoundary(
      key: _boundary,
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: match),
          ChangeNotifierProvider.value(value: tournament),
          ChangeNotifierProvider.value(value: lan),
          ChangeNotifierProvider<LiveProvider>.value(value: live),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          onGenerateInitialRoutes: (_) => [
            if (pushed)
              MaterialPageRoute(
                  builder: (_) => const Scaffold(body: SizedBox())),
            MaterialPageRoute(
                settings: RouteSettings(name: '/', arguments: arguments),
                builder: (_) => home),
          ],
          onGenerateRoute: (_) => MaterialPageRoute(
              builder: (_) => const Scaffold(body: SizedBox())),
        ),
      ),
    );
  }

  Future<void> capture(WidgetTester tester, String name) async {
    final dir = screenshotDir;
    if (dir == null) return;
    await tester.runAsync(() async {
      final obj = _boundary.currentContext!.findRenderObject()!
          as RenderRepaintBoundary;
      final image = await obj.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    });
  }
}

/// Sizes the test window in logical pixels.
void setPhone(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

/// Lets entrance animations finish without waiting on endless ones.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Gives real database work and the resulting frames time to finish.
Future<void> work(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pump(const Duration(milliseconds: 350));
  }
}

/// Taps the last thing on screen showing [label]: sheets sit on top.
Future<void> tapText(WidgetTester tester, String label) async {
  final target = find.text(label).last;
  await tester.ensureVisible(target);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(target);
  await work(tester);
}

/// Taps a key on the scoring pad.
Future<void> tapKey(WidgetTester tester, String label) async {
  await tester.tap(find
      .byWidgetPredicate((w) => w is Semantics && w.properties.label == label)
      .last);
  await work(tester);
}
