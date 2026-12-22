import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cric_scores/main.dart';
import 'package:cric_scores/screens/auth/auth_gate.dart';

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
    // With no Supabase keys in a test build, AuthGate resolves to localOnly
    // and never shows a sign-in screen.
    expect(find.byType(AuthGate), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Drain the splash screen's animation timers so the test does not fail
    // with "A Timer is still pending".
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 3));
  });
}
