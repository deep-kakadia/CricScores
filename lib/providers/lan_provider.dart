import 'dart:async';
import 'package:flutter/material.dart';

import '../engines/lan_server.dart';
import '../engines/lan_client.dart';
import '../models/match.dart';
import '../models/ball.dart';

/// Role of the current device with respect to the live match.
///
///  * [admin]   -- match creator, supreme authority. Always hosts the LAN
///                 server. May transfer scoring control to any viewer.
///  * [scorer]  -- a non-admin device that has been granted scoring control
///                 by the admin. They drive scoring; their actions are sent
///                 to the admin which applies them and broadcasts the result.
///  * [viewer]  -- read-only spectator.
///  * [none]    -- no live session in progress.
enum LanRole { admin, scorer, viewer, none }

/// Provider that manages LAN live-sharing state for both the match creator
/// (server / host) and viewers (clients).
class LanProvider extends ChangeNotifier {
  final LanServer _server = LanServer();
  final LanClient _client = LanClient();

  StreamSubscription<Map<String, dynamic>>? _matchUpdateSub;
  StreamSubscription<Map<String, dynamic>>? _ballEventSub;
  StreamSubscription<Map<String, dynamic>>? _controlSub;

  // Auto-reconnect
  Timer? _reconnectTimer;
  String? _lastServerIp;

  // ---------------------------------------------------------------------------
  // Role state
  // ---------------------------------------------------------------------------

  LanRole _role = LanRole.none;
  LanRole get role => _role;

  /// True when this device is the match admin (the creator who started
  /// hosting). Admins always own the server.
  bool get isAdmin => _role == LanRole.admin;

  /// True when this device should currently show full scoring controls.
  /// The admin is an active scorer unless they have transferred control;
  /// a transferred scorer is also an active scorer.
  bool get isActiveScorer => _role == LanRole.admin
      ? !_hasTransferredControl
      : _role == LanRole.scorer;

  /// True when this device is read-only (either a plain viewer, or the
  /// admin watching after transferring control).
  bool get isViewer =>
      _role == LanRole.viewer ||
      (_role == LanRole.admin && _hasTransferredControl);

  /// Whether the admin has transferred scoring control to another device.
  bool _hasTransferredControl = false;
  bool get hasTransferredControl => _hasTransferredControl;

  /// Identifier of the client that currently holds scoring control while the
  /// admin is hosting (only meaningful on the admin side).
  String? _activeScorerClientId;
  String? get activeScorerClientId => _activeScorerClientId;

  /// Friendly label for the scorer the admin transferred control to.
  String? _activeScorerLabel;
  String? get activeScorerLabel => _activeScorerLabel;

  /// On the scorer / viewer side, the admin's IP (= server IP) for display.
  String? get adminIp => _client.connectedIp;

  // Pending transfer state on the admin side (waiting for accept/reject).
  String? _pendingTransferClientId;
  String? get pendingTransferClientId => _pendingTransferClientId;

  // Pending transfer state on the viewer side (admin asked us to take over).
  bool _hasPendingIncomingTransfer = false;
  bool get hasPendingIncomingTransfer => _hasPendingIncomingTransfer;

  /// Snackbar / toast messages emitted by the role machinery. The UI may
  /// listen for changes and surface them.
  String? _ephemeralNotice;
  String? get ephemeralNotice => _ephemeralNotice;
  void clearEphemeralNotice() {
    _ephemeralNotice = null;
  }

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------

  bool get isHosting => _server.isRunning;
  bool get isViewing => _client.isConnected;
  int get viewerCount => _server.clientCount;
  String? get serverIp => _server.serverIp;

  /// List of currently connected clients (admin side).
  List<ConnectedClient> get connectedClients => _server.clients;

  /// Expose ball events so the UI can react to boundaries/wickets.
  Stream<Map<String, dynamic>> get ballEvents => _client.ballEvents;

  /// The match state rebuilt from server data (viewer side).
  CricketMatch? _viewerMatch;
  CricketMatch? get viewerMatch => _viewerMatch;

  /// Whether the viewer is currently scanning for servers.
  bool _isScanning = false;
  bool get isScanning => _isScanning;

  /// List of discovered server IPs from the last scan.
  List<String> _discoveredServers = [];
  List<String> get discoveredServers => _discoveredServers;

  /// Status message for the UI.
  String _statusMessage = '';
  String get statusMessage => _statusMessage;

  // ---------------------------------------------------------------------------
  // Score-action callback. Set by ScoringScreen on the admin device so that
  // score_action messages received from a transferred scorer can be applied
  // to the local MatchProvider.
  // ---------------------------------------------------------------------------
  void Function(Map<String, dynamic> action)? onRemoteScoreAction;

  /// Callback for when the local device's role changes. Used by
  /// JoinLiveScreen to respond when a viewer is promoted to scorer or
  /// demoted back. Receives the new role.
  void Function(LanRole newRole)? onRoleChanged;

  // ---------------------------------------------------------------------------
  // HOST / CREATOR (ADMIN) methods
  // ---------------------------------------------------------------------------

  /// Start the WebSocket server so viewers can connect. The starting device
  /// becomes the [LanRole.admin].
  Future<void> startSharing() async {
    if (_server.isRunning) return;
    await _server.start();
    _server.onMessage = _handleServerMessage;
    _server.onClientDisconnected = _handleClientDisconnected;
    _role = LanRole.admin;
    _hasTransferredControl = false;
    _activeScorerClientId = null;
    _activeScorerLabel = null;
    _statusMessage =
        'Sharing on ${_server.serverIp ?? "unknown IP"}:${LanServer.port}';
    notifyListeners();
  }

  /// Broadcast the full match state. Call this after every ball/event so
  /// that viewers stay in sync and new viewers get the latest state.
  void broadcastUpdate(CricketMatch match) {
    if (!_server.isRunning) return;
    _server.broadcastMatchState(match.toMap());
    // Notify so the UI can update viewer count badge, etc.
    notifyListeners();
  }

  /// Broadcast a single ball event (lightweight delta).
  void broadcastBall(Ball ball) {
    if (!_server.isRunning) return;
    _server.broadcastBallEvent(ball.toMap());
  }

  /// Stop sharing the match.
  Future<void> stopSharing() async {
    await _server.stop();
    _statusMessage = '';
    _role = LanRole.none;
    _hasTransferredControl = false;
    _activeScorerClientId = null;
    _activeScorerLabel = null;
    _pendingTransferClientId = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Transfer flow -- ADMIN side
  // ---------------------------------------------------------------------------

  /// Send a transfer request to a specific connected client. The client may
  /// accept or reject; the admin should await one of those messages.
  /// Returns true if the request was queued.
  bool requestTransfer(String clientId, {String? label}) {
    if (!isAdmin) return false;
    if (!_server.isRunning) return false;
    _pendingTransferClientId = clientId;
    _activeScorerLabel = label;
    final ok = _server.sendToClient(clientId, 'transfer_request', {
      'adminIp': _server.serverIp,
    });
    _statusMessage = ok ? 'Waiting for acceptance...' : 'Failed to send transfer';
    notifyListeners();
    return ok;
  }

  /// Cancel a pending transfer request (UI dismiss / timeout).
  void cancelPendingTransfer() {
    _pendingTransferClientId = null;
    _activeScorerLabel = null;
    notifyListeners();
  }

  /// Take scoring control back from whatever device currently has it.
  /// The admin becomes the active scorer again.
  void takeBackControl() {
    if (!isAdmin) return;
    if (!_hasTransferredControl) return;
    final scorerId = _activeScorerClientId;
    if (scorerId != null) {
      _server.sendToClient(scorerId, 'transfer_takeback', {
        'reason': 'Admin reclaimed scoring control',
      });
    }
    _hasTransferredControl = false;
    _activeScorerClientId = null;
    _activeScorerLabel = null;
    _broadcastRoleUpdate();
    _ephemeralNotice = 'Scoring control returned to admin';
    notifyListeners();
  }

  /// Internal: broadcast the current role assignment to every connected
  /// client so they can refresh their UI.
  void _broadcastRoleUpdate() {
    if (!_server.isRunning) return;
    _server.broadcastMessage('role_update', {
      'activeScorerClientId': _activeScorerClientId,
      'adminTransferred': _hasTransferredControl,
    });
  }

  /// Handle a client disconnecting from the server.
  void _handleClientDisconnected(ConnectedClient client) {
    if (_pendingTransferClientId == client.id) {
      _pendingTransferClientId = null;
      _activeScorerLabel = null;
      _ephemeralNotice = 'Viewer disconnected before responding';
      notifyListeners();
      return;
    }
    if (_hasTransferredControl && _activeScorerClientId == client.id) {
      _hasTransferredControl = false;
      _activeScorerClientId = null;
      _activeScorerLabel = null;
      _ephemeralNotice = 'Scorer disconnected -- you have control again';
      _broadcastRoleUpdate();
      notifyListeners();
      return;
    }
    notifyListeners();
  }

  /// Handle messages received by the server from a connected client.
  void _handleServerMessage(
      Map<String, dynamic> message, ConnectedClient sender) {
    final type = message['type'] as String?;
    final data =
        (message['data'] as Map<String, dynamic>?) ?? const <String, dynamic>{};

    switch (type) {
      case 'transfer_accept':
        if (_pendingTransferClientId == sender.id) {
          _hasTransferredControl = true;
          _activeScorerClientId = sender.id;
          _activeScorerLabel ??= sender.name ?? sender.deviceId ?? sender.id;
          _pendingTransferClientId = null;
          _broadcastRoleUpdate();
          _ephemeralNotice =
              'Scoring transferred to ${_activeScorerLabel ?? "viewer"}';
          notifyListeners();
        }
        break;

      case 'transfer_reject':
        if (_pendingTransferClientId == sender.id) {
          _pendingTransferClientId = null;
          _activeScorerLabel = null;
          _ephemeralNotice = 'Transfer was rejected';
          notifyListeners();
        } else if (_hasTransferredControl &&
            sender.id == _activeScorerClientId) {
          // The active scorer voluntarily released control.
          _hasTransferredControl = false;
          _activeScorerClientId = null;
          _activeScorerLabel = null;
          _broadcastRoleUpdate();
          _ephemeralNotice = 'Scorer released control';
          notifyListeners();
        }
        break;

      case 'score_action':
        // The transferred scorer just performed a scoring action. Apply it
        // locally via the registered callback; the screen will broadcast
        // the resulting match_update to all clients.
        if (_hasTransferredControl &&
            sender.id == _activeScorerClientId &&
            onRemoteScoreAction != null) {
          onRemoteScoreAction!(data);
        }
        break;

      case 'client_register':
        // The server already stored the deviceId/name; just notify so the
        // UI list refreshes.
        notifyListeners();
        break;
    }
  }

  // ---------------------------------------------------------------------------
  // VIEWER / CLIENT methods
  // ---------------------------------------------------------------------------

  /// Scan the local network for live match servers.
  Future<List<String>> discoverMatches() async {
    _isScanning = true;
    _statusMessage = 'Scanning network...';
    notifyListeners();

    try {
      _discoveredServers = await _client.discoverServers();
    } catch (_) {
      _discoveredServers = [];
    }

    _isScanning = false;
    _statusMessage = _discoveredServers.isEmpty
        ? 'No live matches found'
        : 'Found ${_discoveredServers.length} match(es)';
    notifyListeners();
    return _discoveredServers;
  }

  /// Connect to a specific server and start receiving live updates. The
  /// connecting device becomes a [LanRole.viewer] until promoted.
  Future<bool> joinMatch(String serverIp, {String? deviceId, String? name})
      async {
    _statusMessage = 'Connecting to $serverIp...';
    notifyListeners();

    final success = await _client.connect(serverIp);
    if (success) {
      _lastServerIp = serverIp;
      _statusMessage = 'Connected';
      _role = LanRole.viewer;
      _hasPendingIncomingTransfer = false;
      _listenForUpdates();
      // Register ourselves with the server so the admin sees a friendly id.
      _client.sendMessage('client_register', {
        'deviceId': deviceId ?? '',
        'name': name ?? '',
      });
      notifyListeners();
      return true;
    } else {
      _statusMessage = 'Failed to connect';
      notifyListeners();
      return false;
    }
  }

  /// Disconnect from the server.
  Future<void> leaveMatch() async {
    _stopReconnectTimer();
    _matchUpdateSub?.cancel();
    _matchUpdateSub = null;
    _ballEventSub?.cancel();
    _ballEventSub = null;
    _controlSub?.cancel();
    _controlSub = null;
    await _client.disconnect();
    _viewerMatch = null;
    _lastServerIp = null;
    _statusMessage = '';
    _role = LanRole.none;
    _hasPendingIncomingTransfer = false;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Transfer flow -- VIEWER / SCORER side
  // ---------------------------------------------------------------------------

  /// Accept an incoming transfer request: this device becomes the scorer.
  void acceptTransfer() {
    _hasPendingIncomingTransfer = false;
    _client.sendMessage('transfer_accept', {});
    _role = LanRole.scorer;
    _ephemeralNotice = 'You are now scoring this match';
    onRoleChanged?.call(_role);
    notifyListeners();
  }

  /// Reject an incoming transfer request.
  void rejectTransfer() {
    _hasPendingIncomingTransfer = false;
    _client.sendMessage('transfer_reject', {});
    notifyListeners();
  }

  /// Voluntarily release scoring control back to the admin (called by a
  /// transferred scorer).
  void releaseControl() {
    if (_role != LanRole.scorer) return;
    _client.sendMessage('transfer_reject', {
      'reason': 'released',
    });
    _role = LanRole.viewer;
    _ephemeralNotice = 'Control returned to admin';
    onRoleChanged?.call(_role);
    notifyListeners();
  }

  /// Send a score-action payload to the admin (called by the transferred
  /// scorer when they record a ball or other scoring event). The admin
  /// applies the action and broadcasts the resulting match state.
  bool sendScoreAction(Map<String, dynamic> action) {
    if (_role != LanRole.scorer) return false;
    return _client.sendMessage('score_action', action);
  }

  // ---------------------------------------------------------------------------
  // Internal: listen for updates from the server
  // ---------------------------------------------------------------------------

  void _listenForUpdates() {
    _matchUpdateSub?.cancel();
    _ballEventSub?.cancel();
    _controlSub?.cancel();

    _matchUpdateSub = _client.matchUpdates.listen(
      (data) {
        try {
          _viewerMatch = CricketMatch.fromMap(data);
          _statusMessage = 'Connected';
          notifyListeners();
        } catch (e) {
          print('LanProvider: failed to parse match update: $e');
        }
      },
      onDone: () {
        _handleDisconnect();
      },
      onError: (_) {
        _handleDisconnect();
      },
    );

    _ballEventSub = _client.ballEvents.listen(
      (data) {
        // Ball events are informational; the full match_update that follows
        // each ball on the host side will rebuild _viewerMatch. But we can
        // use this to show a quick ball animation or notification in the UI.
        // For now, we just notify listeners so the UI refreshes.
        notifyListeners();
      },
      onDone: () {
        _handleDisconnect();
      },
      onError: (_) {
        _handleDisconnect();
      },
    );

    _controlSub = _client.controlMessages.listen((envelope) {
      _handleControlMessage(envelope);
    });
  }

  void _handleControlMessage(Map<String, dynamic> envelope) {
    final type = envelope['type'] as String?;
    final data = (envelope['data'] as Map<String, dynamic>?) ??
        const <String, dynamic>{};
    switch (type) {
      case 'transfer_request':
        // Admin is asking us to take over scoring.
        if (_role == LanRole.viewer) {
          _hasPendingIncomingTransfer = true;
          notifyListeners();
        }
        break;
      case 'transfer_takeback':
        // Admin reclaimed control. Drop back to viewer mode.
        if (_role == LanRole.scorer) {
          _role = LanRole.viewer;
          _ephemeralNotice = 'Admin has taken back scoring';
          onRoleChanged?.call(_role);
          notifyListeners();
        }
        break;
      case 'role_update':
        // Informational broadcast describing who currently scores. Just
        // notify for UI refresh; the local _role is already correct.
        final transferred = data['adminTransferred'] as bool? ?? false;
        if (!transferred && _role == LanRole.scorer) {
          // Admin took back without an explicit takeback (defensive).
          _role = LanRole.viewer;
          onRoleChanged?.call(_role);
        }
        notifyListeners();
        break;
    }
  }

  void _handleDisconnect() {
    if (!_client.isConnected && _lastServerIp != null) {
      _statusMessage = 'Disconnected -- reconnecting...';
      notifyListeners();
      _startReconnectTimer();
    }
  }

  void _startReconnectTimer() {
    _stopReconnectTimer();
    _reconnectTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) async {
        if (_client.isConnected || _lastServerIp == null) {
          _stopReconnectTimer();
          return;
        }
        final success = await _client.connect(_lastServerIp!);
        if (success) {
          _statusMessage = 'Reconnected';
          _listenForUpdates();
          _stopReconnectTimer();
          notifyListeners();
        }
      },
    );
  }

  void _stopReconnectTimer() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    _stopReconnectTimer();
    _matchUpdateSub?.cancel();
    _ballEventSub?.cancel();
    _controlSub?.cancel();
    _server.stop();
    _client.dispose();
    super.dispose();
  }
}
