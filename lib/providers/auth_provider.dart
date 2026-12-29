import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../models/app_user.dart';
import '../services/auth_service.dart';

/// What the app should be showing right now.
enum AuthStatus {
  /// Restoring a stored session at launch.
  checking,

  /// Supabase is not configured for this build — the app runs fully local and
  /// no sign-in is asked for.
  localOnly,

  /// No account signed in.
  signedOut,

  /// Signed in. Scoring and every local feature is available.
  signedIn,
}

class AuthProvider extends ChangeNotifier {
  AuthProvider({AuthService? service}) : _service = service ?? AuthService();

  final AuthService _service;

  AuthStatus _status = AuthStatus.checking;
  AppUser? _user;
  String? _lastError;
  bool _busy = false;
  StreamSubscription<AuthState>? _authSub;

  AuthStatus get status => _status;
  AppUser? get user => _user;
  String? get lastError => _lastError;
  bool get busy => _busy;

  /// True when the user may use the app, whether through an account or because
  /// this build has no backend configured.
  bool get canUseApp =>
      _status == AuthStatus.signedIn || _status == AuthStatus.localOnly;

  String get greetingName => _user?.displayName ?? 'Scorer';

  // ---------------------------------------------------------------------------
  // Start-up
  // ---------------------------------------------------------------------------

  /// Restores any stored session. Safe to call more than once.
  Future<void> initialise() async {
    // Yield to the event loop before touching state.
    //
    // AuthGate starts this from initState, so without this the first
    // notifyListeners() fires while the widget tree is still building and
    // Flutter throws "setState() or markNeedsBuild() called during build".
    // Duration.zero schedules on the event queue, which runs after the
    // current frame rather than inside it (a microtask would not).
    await Future<void>.delayed(Duration.zero);

    if (!AppConfig.isSupabaseConfigured) {
      _set(AuthStatus.localOnly);
      return;
    }

    // supabase_flutter has already rehydrated the session from disk by the
    // time Supabase.initialize() completes, so this does not hit the network
    // and works with no connection.
    final Session? session;
    try {
      session = _service.currentSession;
    } catch (e) {
      // Start-up could not reach the account service. Offline scoring still
      // has to work, so carry on without an account.
      debugPrint('Accounts unavailable: $e');
      _set(AuthStatus.localOnly);
      return;
    }
    if (session != null) {
      _user = AppUser(
        id: session.user.id,
        username: _usernameFromSession(session),
        displayName: _displayNameFromSession(session),
      );
      _set(AuthStatus.signedIn);
      // Refresh the profile in the background; failure is fine offline.
      unawaited(_refreshProfile(session.user.id));
    } else {
      _set(AuthStatus.signedOut);
    }

    _authSub ??= _service.onAuthStateChange.listen(_onAuthStateChange);
  }

  void _onAuthStateChange(AuthState state) {
    switch (state.event) {
      case AuthChangeEvent.signedOut:
        _user = null;
        _set(AuthStatus.signedOut);
        break;
      case AuthChangeEvent.signedIn:
      case AuthChangeEvent.tokenRefreshed:
      case AuthChangeEvent.userUpdated:
        final session = state.session;
        if (session != null) {
          _user ??= AppUser(
            id: session.user.id,
            username: _usernameFromSession(session),
            displayName: _displayNameFromSession(session),
          );
          _set(AuthStatus.signedIn);
        }
        break;
      default:
        break;
    }
  }

  Future<void> _refreshProfile(String userId) async {
    final profile = await _service.fetchProfile(userId);
    if (profile != null) {
      _user = profile;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<bool> signUp({
    required String username,
    required String password,
    String? displayName,
  }) {
    return _run(() async {
      _user = await _service.signUp(
        username: username,
        password: password,
        displayName: displayName,
      );
      _status = AuthStatus.signedIn;
    });
  }

  Future<bool> signIn({
    required String username,
    required String password,
  }) {
    return _run(() async {
      _user = await _service.signIn(username: username, password: password);
      _status = AuthStatus.signedIn;
    });
  }

  Future<void> signOut() async {
    await _service.signOut();
    _user = null;
    _set(AuthStatus.signedOut);
  }

  Future<bool> updateDisplayName(String displayName) {
    final id = _user?.id;
    if (id == null) return Future.value(false);
    return _run(() async {
      await _service.updateDisplayName(id, displayName);
      _user = _user?.copyWith(displayName: displayName.trim());
    });
  }

  Future<bool> changePassword(String newPassword) {
    return _run(() => _service.changePassword(newPassword));
  }

  Future<bool> isUsernameTaken(String username) =>
      _service.isUsernameTaken(username);

  void clearError() {
    if (_lastError == null) return;
    _lastError = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// Runs [action], surfacing an [AuthFailure] as [lastError] rather than
  /// letting it escape into the widget tree.
  Future<bool> _run(Future<void> Function() action) async {
    _busy = true;
    _lastError = null;
    notifyListeners();
    try {
      await action();
      return true;
    } on AuthFailure catch (e) {
      _lastError = e.message;
      return false;
    } catch (e) {
      // Never surface a raw exception: it can carry request details, and in
      // this flow those can include the synthetic email address.
      debugPrint('Auth error: $e');
      _lastError = 'Something went wrong. Please try again.';
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void _set(AuthStatus status) {
    _status = status;
    notifyListeners();
  }

  String _usernameFromSession(Session session) {
    final meta = session.user.userMetadata;
    final fromMeta = meta?['username'] as String?;
    if (fromMeta != null && fromMeta.isNotEmpty) return fromMeta;
    // Fall back to the local part of the synthetic address.
    final email = session.user.email ?? '';
    final at = email.indexOf('@');
    return at > 0 ? email.substring(0, at) : 'scorer';
  }

  String _displayNameFromSession(Session session) {
    final meta = session.user.userMetadata;
    final name = meta?['display_name'] as String?;
    if (name != null && name.isNotEmpty) return name;
    return _usernameFromSession(session);
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}
