import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cric_scores/main.dart';
import 'package:cric_scores/screens/home/home_screen.dart';

void main() {
  setUpAll(() {
    // `flutter test` has no platform channels, so sqflite needs the FFI
    // implementation. Without this the app throws
    // "databaseFactory not initialized" the moment a screen reads the DB.
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('App builds its first frame without throwing', (tester) async {
    await tester.pumpWidget(const CricScoresApp());

    expect(find.byType(MaterialApp), findsOneWidget);
    // Straight to the app: there is nothing to sign in to.
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Let any start-up timers finish so the test does not fail
    // with "A Timer is still pending".
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 3));
  });
}
