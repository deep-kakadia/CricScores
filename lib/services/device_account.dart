import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

/// Gives this phone its own identity for online sharing, with nothing to sign
/// up for or remember.
///
/// The server has to know which phone is scoring a match, so that nobody else
/// can change it. The first time a match is shared or watched online, the
/// phone registers itself with a made-up name and a long random password,
/// which stay in the app's private storage. It never happens for scoring
/// alone, and nothing about the person is sent.
class DeviceAccount {
  DeviceAccount({
    Future<String?> Function(String email, String password)? signIn,
    Future<String?> Function(String email, String password, String name)?
        signUp,
  })  : _signIn = signIn ?? _supabaseSignIn,
        _signUp = signUp ?? _supabaseSignUp;

  final Future<String?> Function(String email, String password) _signIn;
  final Future<String?> Function(String email, String password, String name)
      _signUp;

  static const _nameKey = 'device_name';
  static const _secretKey = 'device_secret';

  Future<String?>? _connecting;

  /// The user id for this phone, registering it if need be. Asking twice at
  /// once registers it only once. Throws when the server cannot be reached.
  Future<String?> connect() => _connecting ??=
      _connect().whenComplete(() => _connecting = null);

  Future<String?> _connect() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_nameKey);
    final secret = prefs.getString(_secretKey);
    if (name != null && secret != null) {
      try {
        final id = await _signIn(_emailFor(name), secret);
        if (id != null) return id;
      } on AuthApiException catch (e) {
        // Removed on the server: register afresh. Anything else may pass.
        if (e.code != 'invalid_credentials') rethrow;
        debugPrint('This phone is no longer known, registering again.');
      }
    }

    final newName = 'phone_${_random(12)}';
    final newSecret = _random(40);
    final id = await _signUp(_emailFor(newName), newSecret, newName);
    if (id != null) {
      await prefs.setString(_nameKey, newName);
      await prefs.setString(_secretKey, newSecret);
    }
    return id;
  }

  /// `.invalid` can never be a real address, so no mail is ever sent.
  static String _emailFor(String name) =>
      '$name@${AppConfig.usernameEmailDomain}';

  static String _random(int length) {
    const letters = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final r = Random.secure();
    return [for (var i = 0; i < length; i++) letters[r.nextInt(36)]].join();
  }

  static Future<String?> _supabaseSignIn(String email, String password) async =>
      (await Supabase.instance.client.auth
              .signInWithPassword(email: email, password: password))
          .session
          ?.user
          .id;

  static Future<String?> _supabaseSignUp(
          String email, String password, String name) async =>
      (await Supabase.instance.client.auth.signUp(
        email: email,
        password: password,
        data: {'username': name, 'display_name': 'Phone'},
      ))
          .session
          ?.user
          .id;
}
