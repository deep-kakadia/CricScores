import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/ball.dart';
import '../models/match.dart';
import '../services/live_match_service.dart';
import '../utils/join_key.dart';

/// What this device is doing with live scoring.
enum LiveRole {
  /// Not sharing, not watching.
  idle,

  /// Sharing the match being scored here.
  broadcasting,

  /// Watching someone else's match.
  watching,
}

/// Connection state of the current session, shown to the user.
enum LiveConnection { offline, connecting, live, retrying }

/// Live match sharing over the internet.
///
/// Replaces [LanProvider] for remote viewers: anyone with the join key can
/// watch from anywhere, not just from the same Wi-Fi.
///
/// Scoring NEVER waits on this. Every push is fire-and-forget with a retry
/// queue behind it, because the one thing that must not happen is the scorer
/// being unable to record a delivery because a ground has no signal.
class LiveProvider extends ChangeNotifier {
  LiveProvider({LiveMatchService? service, bool? available})
      : _service = service ?? LiveMatchService(),
        _available = available ?? AppConfig.isSupabaseConfigured;

  final LiveMatchService _service;
  final bool _available;

  LiveRole _role = LiveRole.idle;
  LiveConnection _connection = LiveConnection.offline;
  String? _statusMessage;
  String? _errorMessage;

  // Broadcasting state
  CricketMatch? _sharedMatch;
  int _viewerCount = 0;
  Timer? _viewerPoll;

  // Watching state
  String? _watchedMatchId;
  CricketMatch? _viewerMatch;
  Timer? _refresh;
  bool _sharingEnded = false;
  StreamSubscription<CricketMatch>? _matchSub;
  StreamSubscription<Ball>? _ballSub;
  final StreamController<Ball> _ballEvents = StreamController<Ball>.broadcast();

  // Outbound queue: pushes that failed and should be retried.
  final List<_PendingPush> _queue = [];
  Timer? _retryTimer;
  bool _flushing = false;

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------

  LiveRole get role => _role;
  LiveConnection get connection => _connection;
  bool get isBroadcasting => _role == LiveRole.broadcasting;
  bool get isWatching => _role == LiveRole.watching;
  bool get isAvailable => _available;

  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;

  CricketMatch? get sharedMatch => _sharedMatch;
  String? get shareKey => _sharedMatch?.joinKey;
  String get shareKeyFormatted =>
      _sharedMatch?.joinKey == null ? '' : JoinKey.format(_sharedMatch!.joinKey!);
  int get viewerCount => _viewerCount;

  /// The match being watched, rebuilt on every update from the scorer.
  CricketMatch? get viewerMatch => _viewerMatch;

  /// The scorer stopped sharing. The last score stays on screen.
  bool get sharingEnded => _sharingEnded;

  /// Deliveries as they happen, for celebration overlays.
  Stream<Ball> get ballEvents => _ballEvents.stream;

  /// Pushes still waiting to reach the server.
  int get pendingPushes => _queue.length;

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Broadcasting
  // ---------------------------------------------------------------------------

  /// Starts sharing [match]. Returns false if it could not be started.
  Future<bool> startBroadcast(CricketMatch match) async {
    if (!isAvailable) {
      _fail('Live sharing is not set up in this build.');
      return false;
    }
    if (match.joinKey == null || !JoinKey.isValid(match.joinKey!)) {
      _fail('This match has no join key.');
      return false;
    }

    _sharedMatch = match;
    _role = LiveRole.broadcasting;
    _connection = LiveConnection.connecting;
    _statusMessage = 'Starting...';
    _errorMessage = null;
    notifyListeners();

    try {
      await _service.publishMatch(match);
      _connection = LiveConnection.live;
      _statusMessage = 'Live';
      _startViewerPolling(match.id);
      notifyListeners();
      return true;
    } on LiveException catch (e) {
      // Keep the role: the match is still "meant" to be shared, and queued
      // pushes will carry it up as soon as the connection returns.
      _connection = LiveConnection.retrying;
      _statusMessage = 'Waiting for connection';
      _errorMessage = e.message;
      _enqueue(_PendingPush.state(match));
      _startViewerPolling(match.id);
      _scheduleRetry();
      notifyListeners();
      return false;
    }
  }

  /// Called after each delivery. Never throws and never blocks scoring.
  void broadcastBall(CricketMatch match, Ball ball) {
    if (!isBroadcasting) return;
    _sharedMatch = match;
    _push(_PendingPush.ball(match, ball));
  }

  /// Called after an undo, innings change, penalty — anything that changes
  /// state without adding a delivery.
  void broadcastState(CricketMatch match) {
    if (!isBroadcasting) return;
    _sharedMatch = match;
    _push(_PendingPush.state(match));
  }

  /// Called when a delivery is undone, so late joiners do not replay it.
  void broadcastBallRemoved(String ballId) {
    if (!isBroadcasting) return;
    _push(_PendingPush.removeBall(ballId));
  }

  Future<void> stopBroadcast({bool deleteRemote = true}) async {
    final match = _sharedMatch;
    _viewerPoll?.cancel();
    _viewerPoll = null;
    _queue.clear();
    _retryTimer?.cancel();
    _retryTimer = null;

    if (deleteRemote && match != null) {
      try {
        await _service.unpublishMatch(match.id);
      } on LiveException {
        // Nothing useful to do: sharing has stopped on this device either way.
      }
    }

    _sharedMatch = null;
    _viewerCount = 0;
    _role = LiveRole.idle;
    _connection = LiveConnection.offline;
    _statusMessage = null;
    notifyListeners();
  }

  void _startViewerPolling(String matchId) {
    _viewerPoll?.cancel();
    // Polled rather than subscribed: the count is informational, and a
    // realtime subscription per scorer would be a lot of sockets for a number
    // nobody acts on.
    _viewerPoll = Timer.periodic(const Duration(seconds: 20), (_) async {
      final count = await _service.viewerCount(matchId);
      if (count != _viewerCount) {
        _viewerCount = count;
        notifyListeners();
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Watching
  // ---------------------------------------------------------------------------

  /// Joins a match with its key. Returns false and sets [errorMessage] if it
  /// could not be joined.
  Future<bool> watchByKey(String key) async {
    if (!isAvailable) {
      _fail('Live viewing is not set up in this build.');
      return false;
    }

    _connection = LiveConnection.connecting;
    _statusMessage = 'Looking for the match...';
    _errorMessage = null;
    notifyListeners();

    try {
      final matchId = await _service.joinByKey(key);
      _watchedMatchId = matchId;

      // Load once so something is on screen immediately, rather than an empty
      // view until the scorer's next delivery.
      final initial = await _service.fetchMatch(matchId);
      if (initial != null) _viewerMatch = initial;
      _sharingEnded = false;
      _subscribe(matchId);
      // Instant updates can drop when the phone sleeps or changes network, so
      // check for a newer score regularly as well.
      _refresh?.cancel();
      _refresh = Timer.periodic(
          const Duration(seconds: 10), (_) => unawaited(refresh()));

      _role = LiveRole.watching;
      _connection = LiveConnection.live;
      _statusMessage = 'Live';
      notifyListeners();
      return true;
    } on LiveException catch (e) {
      _role = LiveRole.idle;
      _connection = LiveConnection.offline;
      _statusMessage = null;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    }
  }

  void _subscribe(String matchId) {
    _matchSub?.cancel();
    _matchSub = _service.watchMatch(matchId).listen(
          _showMatch,
          onError: (Object _) => _setConnection(LiveConnection.retrying),
        );
    _ballSub?.cancel();
    _ballSub = _service.watchBalls(matchId).listen((ball) {
      if (!_ballEvents.isClosed) _ballEvents.add(ball);
    }, onError: (Object _) {});
  }

  void _showMatch(CricketMatch match) {
    _viewerMatch = match;
    _sharingEnded = false;
    _connection = LiveConnection.live;
    _statusMessage = 'Live';
    notifyListeners();
  }

  void _setConnection(LiveConnection c) {
    if (_connection == c) return;
    _connection = c;
    _statusMessage = c == LiveConnection.live ? 'Live' : 'Reconnecting...';
    notifyListeners();
  }

  /// Fetches the latest score, reconnecting instant updates if they dropped.
  Future<void> refresh() async {
    final id = _watchedMatchId;
    if (id == null) return;
    final wasDown = _connection != LiveConnection.live;
    try {
      final latest = await _service.fetchMatch(id);
      if (id != _watchedMatchId) return; // left while waiting
      if (latest == null) {
        if (!_sharingEnded) {
          _sharingEnded = true;
          _connection = LiveConnection.offline;
          _statusMessage = 'Sharing ended';
          notifyListeners();
        }
        return;
      }
      if (wasDown) _subscribe(id);
      _showMatch(latest);
    } on LiveException {
      _setConnection(LiveConnection.retrying);
    }
  }

  Future<void> stopWatching() async {
    _refresh?.cancel();
    _refresh = null;
    final id = _watchedMatchId;
    await _matchSub?.cancel();
    await _ballSub?.cancel();
    _matchSub = null;
    _ballSub = null;
    if (id != null) await _service.leaveMatch(id);

    _watchedMatchId = null;
    _sharingEnded = false;
    _viewerMatch = null;
    _role = LiveRole.idle;
    _connection = LiveConnection.offline;
    _statusMessage = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Outbound queue
  // ---------------------------------------------------------------------------

  void _push(_PendingPush push) {
    _enqueue(push);
    unawaited(_flush());
  }

  void _enqueue(_PendingPush push) {
    // Only the newest state matters, so collapse older state-only pushes.
    // Without this a long outage would queue hundreds of identical snapshots
    // and then replay all of them.
    if (push.kind == _PushKind.state) {
      _queue.removeWhere((p) => p.kind == _PushKind.state);
    }
    _queue.add(push);
  }

  Future<void> _flush() async {
    if (_flushing || _queue.isEmpty) return;
    _flushing = true;

    try {
      while (_queue.isNotEmpty) {
        final push = _queue.first;
        try {
          switch (push.kind) {
            case _PushKind.ball:
              await _service.pushBall(push.match!, push.ball!);
              break;
            case _PushKind.state:
              await _service.pushState(push.match!);
              break;
            case _PushKind.removeBall:
              await _service.removeBall(push.ballId!);
              break;
          }
          _queue.removeAt(0);

          if (_connection != LiveConnection.live) {
            _connection = LiveConnection.live;
            _statusMessage = 'Live';
            _errorMessage = null;
            notifyListeners();
          }
        } on LiveException catch (e) {
          // Leave it queued and try again shortly. Scoring continues either
          // way; the snapshot in the next successful push is complete, so no
          // delivery is ever lost to viewers.
          _connection = LiveConnection.retrying;
          _statusMessage = 'Waiting for connection';
          _errorMessage = e.kind == LiveError.notSignedIn ? e.message : null;
          notifyListeners();
          _scheduleRetry();
          break;
        }
      }
    } finally {
      _flushing = false;
      if (_queue.isEmpty) notifyListeners();
    }
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 10), () {
      unawaited(_flush());
    });
  }

  void _fail(String message) {
    _errorMessage = message;
    notifyListeners();
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _viewerPoll?.cancel();
    _retryTimer?.cancel();
    _matchSub?.cancel();
    _ballSub?.cancel();
    _ballEvents.close();
    super.dispose();
  }
}

enum _PushKind { ball, state, removeBall }

class _PendingPush {
  final _PushKind kind;
  final CricketMatch? match;
  final Ball? ball;
  final String? ballId;

  _PendingPush._(this.kind, {this.match, this.ball, this.ballId});

  factory _PendingPush.ball(CricketMatch match, Ball ball) =>
      _PendingPush._(_PushKind.ball, match: match, ball: ball);

  factory _PendingPush.state(CricketMatch match) =>
      _PendingPush._(_PushKind.state, match: match);

  factory _PendingPush.removeBall(String ballId) =>
      _PendingPush._(_PushKind.removeBall, ballId: ballId);
}
