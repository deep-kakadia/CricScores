import 'dart:io';
import 'dart:convert';
import 'dart:async';

/// Information about a connected client.
class ConnectedClient {
  final String id; // typically the remote IP:port pair
  final String ip;
  final WebSocket socket;
  String? deviceId; // optional device identifier sent on registration
  String? name; // optional friendly name

  ConnectedClient({
    required this.id,
    required this.ip,
    required this.socket,
    this.deviceId,
    this.name,
  });
}

/// WebSocket server that runs on the match CREATOR (admin) phone OR on the
/// currently-active scorer when scoring control has been transferred.
///
/// In addition to broadcasting match data this server understands a small
/// control protocol used to transfer scoring control between the admin and
/// other connected viewers (clients).
class LanServer {
  static const int port = 8484;
  HttpServer? _server;
  final List<ConnectedClient> _clients = [];
  bool _isRunning = false;
  Map<String, dynamic>? _latestMatchState;

  /// Optional callback fired when a control-protocol message arrives.
  /// The handler receives the raw JSON map and the client that sent it.
  void Function(Map<String, dynamic> message, ConnectedClient sender)?
      onMessage;

  /// Optional callback fired when a client disconnects.
  void Function(ConnectedClient client)? onClientDisconnected;

  bool get isRunning => _isRunning;
  int get clientCount => _clients.length;
  List<ConnectedClient> get clients => List.unmodifiable(_clients);
  String? _serverIp;
  String? get serverIp => _serverIp;

  /// Start the WebSocket server on port 8484.
  Future<void> start() async {
    if (_isRunning) return;

    // Determine this device's local IPv4 address
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback) {
            _serverIp = addr.address;
            break;
          }
        }
        if (_serverIp != null) break;
      }
    } catch (_) {
      // If we can't determine IP, server still binds to anyIPv4
    }

    _server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    _isRunning = true;

    _server!.transform(WebSocketTransformer()).listen(
      _handleClient,
      onError: (e) => print('LanServer error: $e'),
      onDone: () => _isRunning = false,
    );
  }

  void _handleClient(WebSocket socket) {
    // Best-effort remote identification. HttpServer doesn't expose the remote
    // address through the WebSocketTransformer, so derive an id from the
    // socket's hashcode when nothing else is available.
    final id = 'client_${socket.hashCode}';
    final client = ConnectedClient(
      id: id,
      ip: id,
      socket: socket,
    );
    _clients.add(client);

    // Send the latest full match state immediately so the new viewer
    // doesn't have to wait for the next ball event.
    if (_latestMatchState != null) {
      try {
        socket.add(jsonEncode({
          'type': 'match_update',
          'data': _latestMatchState,
          'timestamp': DateTime.now().toIso8601String(),
        }));
      } catch (_) {
        _clients.remove(client);
        return;
      }
    }

    socket.listen(
      (data) {
        // Try to parse incoming control messages. Anything that fails to parse
        // is silently ignored.
        try {
          final json = jsonDecode(data as String) as Map<String, dynamic>;
          final type = json['type'] as String?;
          if (type == 'client_register') {
            final payload = json['data'] as Map<String, dynamic>?;
            if (payload != null) {
              client.deviceId = payload['deviceId'] as String?;
              client.name = payload['name'] as String?;
            }
          }
          onMessage?.call(json, client);
        } catch (_) {
          // Non-JSON message -- ignore.
        }
      },
      onDone: () {
        _clients.remove(client);
        onClientDisconnected?.call(client);
      },
      onError: (_) {
        _clients.remove(client);
        onClientDisconnected?.call(client);
      },
    );
  }

  /// Broadcast full match state to all connected viewers.
  void broadcastMatchState(Map<String, dynamic> matchData) {
    _latestMatchState = matchData;
    final payload = jsonEncode({
      'type': 'match_update',
      'data': matchData,
      'timestamp': DateTime.now().toIso8601String(),
    });
    _broadcast(payload);
  }

  /// Broadcast a single ball event (lightweight incremental update).
  void broadcastBallEvent(Map<String, dynamic> ballData) {
    final payload = jsonEncode({
      'type': 'ball_event',
      'data': ballData,
      'timestamp': DateTime.now().toIso8601String(),
    });
    _broadcast(payload);
  }

  /// Broadcast an arbitrary control message (e.g. role updates, takeback
  /// notifications) to ALL connected clients.
  void broadcastMessage(String type, Map<String, dynamic> data) {
    final payload = jsonEncode({
      'type': type,
      'data': data,
      'timestamp': DateTime.now().toIso8601String(),
    });
    _broadcast(payload);
  }

  /// Send a control message to a single client identified by [clientId].
  /// Returns true if the message was queued, false if the client was not
  /// found.
  bool sendToClient(String clientId, String type, Map<String, dynamic> data) {
    final client = _findClient(clientId);
    if (client == null) return false;
    final payload = jsonEncode({
      'type': type,
      'data': data,
      'timestamp': DateTime.now().toIso8601String(),
    });
    try {
      client.socket.add(payload);
      return true;
    } catch (_) {
      _clients.remove(client);
      return false;
    }
  }

  ConnectedClient? _findClient(String id) {
    for (final c in _clients) {
      if (c.id == id) return c;
    }
    return null;
  }

  void _broadcast(String payload) {
    for (final client in _clients.toList()) {
      try {
        client.socket.add(payload);
      } catch (_) {
        _clients.remove(client);
      }
    }
  }

  /// Stop the server and disconnect all clients.
  Future<void> stop() async {
    for (final client in _clients.toList()) {
      try {
        await client.socket.close();
      } catch (_) {}
    }
    _clients.clear();
    await _server?.close();
    _server = null;
    _isRunning = false;
    _latestMatchState = null;
    _serverIp = null;
  }
}
