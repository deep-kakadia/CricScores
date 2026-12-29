import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cric_scores/services/update_service.dart';
import 'package:cric_scores/widgets/update_notice.dart';

import 'support/app_harness.dart';

UpdateResult found(String version) => UpdateResult(
      status: UpdateStatus.available,
      currentVersion: '1.1.1',
      latestVersion: version,
      downloadUrl: 'https://example.test/app.apk',
    );

void main() {
  setUpAll(setUpHarness);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<List<UpdateResult>> open(
      WidgetTester tester, UpdateResult result) async {
    final downloads = <UpdateResult>[];
    await tester.pumpWidget(AppHarness().wrap(Scaffold(
      body: UpdateNotice(
        key: UniqueKey(),
        check: () async => result,
        download: (r) async => downloads.add(r),
      ),
    )));
    await work(tester);
    return downloads;
  }

  for (final size in const [Size(390, 844), Size(320, 640)]) {
    testWidgets('a newer version is offered at ${size.width}', (tester) async {
      setPhone(tester, size);
      final downloads = await open(tester, found('1.2.0'));
      expect(find.textContaining('Version 1.2.0'), findsOneWidget);
      await tester.tap(find.text('Update'));
      expect(downloads.single.latestVersion, '1.2.0');
    });
  }

  testWidgets('Later hides that version, but not the one after it',
      (tester) async {
    setPhone(tester, const Size(390, 844));
    await open(tester, found('1.2.0'));
    await tester.tap(find.text('Later'));
    await work(tester);
    expect(find.text('Update'), findsNothing);

    await open(tester, found('1.2.0'));
    expect(find.text('Update'), findsNothing);

    await open(tester, found('1.3.0'));
    expect(find.text('Update'), findsOneWidget);
  });

  testWidgets('nothing shows when up to date or offline', (tester) async {
    setPhone(tester, const Size(390, 844));
    for (final s in [UpdateStatus.upToDate, UpdateStatus.unavailable]) {
      await open(tester, UpdateResult(status: s, currentVersion: '1.1.1'));
      expect(find.text('Update'), findsNothing);
    }
  });
}
