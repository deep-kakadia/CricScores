import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../models/app_user.dart';

/// Raised for any sign-in / sign-up problem that should be shown to the user.
///
/// The [message] is always safe to display: it never echoes a password and
/// never reveals whether a username exists when that would help someone guess
/// credentials.
class AuthFailure implements Exception {
  final String message;
  const AuthFailure(this.message);

  @override
  String toString() => message;
}

/// Username + password accounts on top of Supabase Auth.
///
/// Supabase Auth is built around email addresses, but the app is meant to be
/// username-only. So a username is mapped to a synthetic address
/// (`<username>@cricscores.invalid`) that the user never sees or types. The
/// benefit over rolling our own table of credentials is substantial: Supabase
/// hashes passwords with bcrypt, issues and refreshes JWTs, and persists the
/// session — none of which we should be implementing ourselves.
class AuthService {
  SupabaseClient get _client => Supabase.instance.client;

  // ---------------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------------

  /// Matches the CHECK constraint on `profiles.username`, so the client and the
  /// database agree on what a legal username is.
  static final RegExp _usernamePattern = RegExp(r'^[a-z][a-z0-9_]{2,19}$');

  /// Returns an error message, or null when [username] is acceptable.
  static String? validateUsername(String? username) {
    final value = (username ?? '').trim().toLowerCase();
    if (value.isEmpty) return 'Enter a username';
    if (value.length < 3) return 'At least 3 characters';
    if (value.length > 20) return 'At most 20 characters';
    if (!RegExp(r'^[a-z]').hasMatch(value)) {
      return 'Must start with a letter';
    }
    if (!_usernamePattern.hasMatch(value)) {
      return 'Use letters, numbers and _ only';
    }
    return null;
  }

  /// Returns an error message, or null when [password] is acceptable.
  ///
  /// Eight characters is above Supabase's default of six. Length is the only
  /// rule: composition requirements ("must contain a symbol") reliably push
  /// people towards predictable substitutions without adding real strength.
  static String? validatePassword(String? password) {
    final value = password ?? '';
    if (value.isEmpty) return 'Enter a password';
    if (value.length < 8) return 'At least 8 characters';
    if (value.length > 72) {
      // bcrypt silently ignores anything past 72 bytes, so a longer password
      // would not be fully checked at sign-in.
      return 'At most 72 characters';
    }
    return null;
  }

  static String normaliseUsername(String username) =>
      username.trim().toLowerCase();

  /// The synthetic address Supabase Auth stores for a username.
  static String emailForUsername(String username) =>
      '${normaliseUsername(username)}@${AppConfig.usernameEmailDomain}';

  // ---------------------------------------------------------------------------
  // Session
  // ---------------------------------------------------------------------------

  Session? get currentSession => _client.auth.currentSession;

  bool get hasSession => currentSession != null;

  /// Emits on sign-in, sign-out and token refresh.
  Stream<AuthState> get onAuthStateChange => _client.auth.onAuthStateChange;

  // ---------------------------------------------------------------------------
  // Sign up / in / out
  // ---------------------------------------------------------------------------

  Future<AppUser> signUp({
    required String username,
    required String password,
    String? displayName,
  }) async {
    final name = normaliseUsername(username);

    final usernameError = validateUsername(name);
    if (usernameError != null) throw AuthFailure(usernameError);
    final passwordError = validatePassword(password);
    if (passwordError != null) throw AuthFailure(passwordError);

    try {
      final response = await _client.auth.signUp(
        email: emailForUsername(name),
        password: password,
        // Read by the handle_new_user() trigger to populate the profile row.
        data: {
          'username': name,
          'display_name': (displayName?.trim().isNotEmpty ?? false)
              ? displayName!.trim()
              : name,
        },
      );

      final user = response.user;
      if (user == null) {
        // Happens when email confirmation is still switched on: Supabase
        // creates the user but withholds a session pending a click in an email
        // that will never arrive, because the address is synthetic.
        throw const AuthFailure(
          'Account could not be completed. If you administer this app, turn '
          'off "Confirm email" in Supabase Authentication settings.',
        );
      }

      return AppUser(
        id: user.id,
        username: name,
        displayName: displayName?.trim().isNotEmpty ?? false
            ? displayName!.trim()
            : name,
      );
    } on AuthException catch (e) {
      throw AuthFailure(_friendlySignUpMessage(e));
    } on PostgrestException catch (e) {
      // The unique index on lower(username) rejected it.
      if (e.code == '23505') {
        throw const AuthFailure('That username is already taken');
      }
      throw const AuthFailure('Could not create the account. Try again.');
    }
  }

  Future<AppUser> signIn({
    required String username,
    required String password,
  }) async {
    final name = normaliseUsername(username);
    if (name.isEmpty) throw const AuthFailure('Enter your username');
    if (password.isEmpty) throw const AuthFailure('Enter your password');

    try {
      final response = await _client.auth.signInWithPassword(
        email: emailForUsername(name),
        password: password,
      );
      final user = response.user;
      if (user == null) {
        throw const AuthFailure('Incorrect username or password');
      }
      return await fetchProfile(user.id) ??
          AppUser(id: user.id, username: name);
    } on AuthException catch (e) {
      throw AuthFailure(_friendlySignInMessage(e));
    }
  }

  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } on AuthException {
      // Already signed out, or the token is gone server-side. The local
      // session is cleared either way, so this is not worth surfacing.
    }
  }

  // ---------------------------------------------------------------------------
  // Profile
  // ---------------------------------------------------------------------------

  Future<AppUser?> fetchProfile(String userId) async {
    try {
      final row = await _client
          .from('profiles')
          .select('id, username, display_name')
          .eq('id', userId)
          .maybeSingle();
      if (row == null) return null;
      return AppUser.fromProfileRow(row);
    } catch (_) {
      // Offline, or the profile row has not replicated yet. The caller falls
      // back to what it already knows rather than blocking sign-in.
      return null;
    }
  }

  Future<void> updateDisplayName(String userId, String displayName) async {
    final value = displayName.trim();
    if (value.isEmpty) throw const AuthFailure('Enter a name');
    if (value.length > 40) throw const AuthFailure('At most 40 characters');
    try {
      await _client
          .from('profiles')
          .update({'display_name': value}).eq('id', userId);
    } on PostgrestException {
      throw const AuthFailure('Could not save. Check your connection.');
    }
  }

  /// Whether [username] is already registered.
  ///
  /// Best-effort: returns false when offline, because sign-up itself is the
  /// authoritative check (the unique index cannot be raced past).
  Future<bool> isUsernameTaken(String username) async {
    try {
      final result = await _client.rpc(
        'username_exists',
        params: {'check_username': normaliseUsername(username)},
      );
      return result == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> changePassword(String newPassword) async {
    final error = validatePassword(newPassword);
    if (error != null) throw AuthFailure(error);
    try {
      await _client.auth.updateUser(UserAttributes(password: newPassword));
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    }
  }

  // ---------------------------------------------------------------------------
  // Error mapping
  // ---------------------------------------------------------------------------

  String _friendlySignUpMessage(AuthException e) {
    final msg = e.message.toLowerCase();
    if (msg.contains('already registered') ||
        msg.contains('already been registered') ||
        msg.contains('user already exists')) {
      return 'That username is already taken';
    }
    if (msg.contains('password')) {
      return 'That password was rejected. Try a longer one.';
    }
    if (msg.contains('invalid') && msg.contains('email')) {
      // The synthetic domain was refused by the project's email validation.
      return 'Sign-up is misconfigured for this app. Contact the app owner.';
    }
    if (msg.contains('network') || msg.contains('socket')) {
      return 'No connection. Check your internet and try again.';
    }
    return 'Could not create the account. Please try again.';
  }

  String _friendlySignInMessage(AuthException e) {
    final msg = e.message.toLowerCase();
    if (msg.contains('invalid login') || msg.contains('invalid credentials')) {
      // Deliberately does not distinguish "no such user" from "wrong
      // password" — that difference tells an attacker which usernames exist.
      return 'Incorrect username or password';
    }
    if (msg.contains('email not confirmed')) {
      return 'This account is not activated. If you administer this app, turn '
          'off "Confirm email" in Supabase Authentication settings.';
    }
    if (msg.contains('network') || msg.contains('socket')) {
      return 'No connection. Check your internet and try again.';
    }
    return 'Could not sign in. Please try again.';
  }
}
