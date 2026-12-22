import 'dart:io';
import 'dart:convert';
import 'dart:async';

/// WebSocket client that runs on the VIEWER's phone.
/// Connects to a LanServer on the local network to receive live match updates.
///
/// In addition to the read-only viewer protocol the client can also receive
/// scoring-control messages (transfer requests, role updates, etc.) and send
/// messages back to the server.
class LanClient {
  static const int port = 8484;

  WebSocket? _socket;
  bool _isConnected = false;
  String? _connectedIp;
  StreamController<Map<String, dynamic>> _matchUpdates =
      StreamController<Map<String, dynamic>>.broadcast();
  StreamController<Map<String, dynamic>> _ballEvents =
      StreamController<Map<String, dynamic>>.broadcast();
  StreamController<Map<String, dynamic>> _controlMessages =
      StreamController<Map<String, dynamic>>.broadcast();

  bool get isConnected => _isConnected;
  String? get connectedIp => _connectedIp;
  Stream<Map<String, dynamic>> get matchUpdates => _matchUpdates.stream;
  Stream<Map<String, dynamic>> get ballEvents => _ballEvents.stream;

  /// Stream of control / role / transfer messages emitted by the server.
  /// Each event is the full decoded JSON envelope, e.g.
  ///   { 'type': 'transfer_request', 'data': {...}, 'timestamp': '...' }
  Stream<Map<String, dynamic>> get controlMessages => _controlMessages.stream;

  /// Discover LanServer instances on the local network.
  ///
  /// Scans the local subnet (e.g. 192.168.1.1-254) for devices with port 8484
  /// open and responding. Returns a list of server IP addresses.
  Future<List<String>> discoverServers() async {
    final foundServers = <String>[];

    // Determine local IP to figure out the subnet
    String? localIp;
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback) {
            localIp = addr.address;
            break;
          }
        }
        if (localIp != null) break;
      }
    } catch (_) {}

    if (localIp == null) return foundServers;

    // Extract subnet prefix (e.g. "192.168.1")
    final parts = localIp.split('.');
    if (parts.length != 4) return foundServers;
    final subnet = '${parts[0]}.${parts[1]}.${parts[2]}';

    // Scan the subnet in parallel batches of 25
    const batchSize = 25;
    for (int start = 1; start <= 254; start += batchSize) {
      final futures = <Future<void>>[];
      for (int i = start; i < start + batchSize && i <= 254; i++) {
        final ip = '$subnet.$i';
        futures.add(_probeServer(ip, foundServers));
      }
      await Future.wait(futures);
    }

    return foundServers;
  }

  Future<void> _probeServer(String ip, List<String> results) async {
    try {
      final socket = await Socket.connect(
        ip,
        port,
        timeout: const Duration(milliseconds: 300),
      );
      await socket.close();
      results.add(ip);
    } catch (_) {
      // Not a server or not reachable -- ignore
    }
  }

  /// Connect to a specific server by IP address.
  Future<bool> connect(String serverIp) async {
    try {
      // Ensure previous streams are fresh
      if (_matchUpdates.isClosed) {
        _matchUpdates = StreamController<Map<String, dynamic>>.broadcast();
      }
      if (_ballEvents.isClosed) {
        _ballEvents = StreamController<Map<String, dynamic>>.broadcast();
      }
      if (_controlMessages.isClosed) {
        _controlMessages = StreamController<Map<String, dynamic>>.broadcast();
      }

      _socket = await WebSocket.connect(
        'ws://$serverIp:$port',
      ).timeout(const Duration(seconds: 5));

      _isConnected = true;
      _connectedIp = serverIp;

      _socket!.listen(
        (data) {
          try {
            final json = jsonDecode(data as String) as Map<String, dynamic>;
            final type = json['type'] as String?;
            final payload = json['data'] as Map<String, dynamic>?;

            if (type == 'match_update') {
              if (payload != null && !_matchUpdates.isClosed) {
                _matchUpdates.add(payload);
              }
            } else if (type == 'ball_event') {
              if (payload != null && !_ballEvents.isClosed) {
                _ballEvents.add(payload);
              }
            } else if (type != null) {
              // Forward all other (control) messages on the dedicated stream.
              if (!_controlMessages.isClosed) {
                _controlMessages.add(json);
              }
            }
          } catch (_) {}
        },
        onDone: () {
          _isConnected = false;
        },
        onError: (_) {
          _isConnected = false;
        },
      );

      return true;
    } catch (_) {
      _isConnected = false;
      _connectedIp = null;
      return false;
    }
  }

  /// Send an arbitrary control message to the server. Returns true on
  /// success, false if the socket is not connected.
  bool sendMessage(String type, Map<String, dynamic> data) {
    if (_socket == null || !_isConnected) return false;
    try {
      _socket!.add(jsonEncode({
        'type': type,
        'data': data,
        'timestamp': DateTime.now().toIso8601String(),
      }));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Disconnect from the server.
  Future<void> disconnect() async {
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
    _isConnected = false;
    _connectedIp = null;
  }

  /// Clean up resources.
  void dispose() {
    disconnect();
    if (!_matchUpdates.isClosed) _matchUpdates.close();
    if (!_ballEvents.isClosed) _ballEvents.close();
    if (!_controlMessages.isClosed) _controlMessages.close();
  }
}
