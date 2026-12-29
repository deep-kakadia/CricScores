import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:cric_scores/services/device_account.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late Map<String, String> server;
  late int signUps;
  late bool online;

  DeviceAccount phone() => DeviceAccount(
        signIn: (email, password) async {
          if (!online) throw AuthRetryableFetchException();
          if (server[email] != password) {
            throw AuthApiException('no', code: 'invalid_credentials');
          }
          return email;
        },
        signUp: (email, password, name) async {
          if (!online) throw AuthRetryableFetchException();
          signUps++;
          server[email] = password;
          return email;
        },
      );

  setUp(() {
    server = {};
    signUps = 0;
    online = true;
  });

  test('a phone registers once, even when asked twice at the same time',
      () async {
    final p = phone();
    final ids = await Future.wait([p.connect(), p.connect()]);
    expect(ids[0], ids[1]);
    expect(signUps, 1);
    // The database only accepts names like this.
    expect(ids[0]!.split('@').first, matches(r'^[a-z][a-z0-9_]{2,19}$'));
    expect(server.values.single.length, greaterThanOrEqualTo(32));
  });

  test('it is the same phone after the app restarts', () async {
    final id = await phone().connect();
    expect(await phone().connect(), id);
    expect(signUps, 1);
  });

  test('no signal does not create a second identity', () async {
    final id = await phone().connect();
    online = false;
    await expectLater(phone().connect(), throwsA(isA<AuthException>()));
    online = true;
    expect(await phone().connect(), id);
    expect(signUps, 1);
  });

  test('a phone removed from the server registers again', () async {
    final id = await phone().connect();
    server.clear();
    expect(await phone().connect(), isNot(id));
    expect(signUps, 2);
  });
}
