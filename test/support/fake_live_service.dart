import 'dart:async';
import 'dart:convert';

import 'package:cric_scores/models/ball.dart';
import 'package:cric_scores/models/match.dart';
import 'package:cric_scores/services/live_match_service.dart';
import 'package:cric_scores/utils/join_key.dart';

/// Stands in for Supabase. Everything crosses as JSON, exactly as it would over
/// the network, so nothing can leak between phones by sharing an object.
class FakeLiveServer {
  bool online = true;
  final snapshots = <String, String>{};
  final keys = <String, String>{};
  final balls = <String>{};
  final matchChanges = StreamController<String>.broadcast(sync: true);
  final ballInserts = StreamController<String>.broadcast(sync: true);

  void check() {
    if (!online) throw const LiveException(LiveError.network, 'No signal');
  }
}

class FakeLiveService extends LiveMatchService {
  FakeLiveService(this.server);
  final FakeLiveServer server;

  static CricketMatch _decode(String s) =>
      CricketMatch.fromMap(jsonDecode(s) as Map<String, dynamic>);

  @override
  Future<void> publishMatch(CricketMatch match) async {
    server.check();
    server.keys[JoinKey.normalise(match.joinKey!)] = match.id;
    server.snapshots[match.id] = jsonEncode(match.toMap());
    server.matchChanges.add(match.id);
  }

  @override
  Future<void> pushBall(CricketMatch match, Ball ball) async {
    await publishMatch(match);
    if (server.balls.add(ball.id)) {
      server.ballInserts.add(jsonEncode(ball.toMap()));
    }
  }

  @override
  Future<void> removeBall(String ballId) async => server.balls.remove(ballId);

  @override
  Future<void> unpublishMatch(String matchId) async {
    server.check();
    server.snapshots.remove(matchId);
  }

  @override
  Future<int> viewerCount(String matchId) async => 1;

  @override
  Future<String> joinByKey(String key) async {
    server.check();
    final id = server.keys[JoinKey.normalise(key)];
    if (id == null || !server.snapshots.containsKey(id)) {
      throw const LiveException(
          LiveError.noSuchKey, 'No live match found with that key.');
    }
    return id;
  }

  @override
  Future<CricketMatch?> fetchMatch(String matchId) async {
    server.check();
    final s = server.snapshots[matchId];
    return s == null ? null : _decode(s);
  }

  @override
  Stream<CricketMatch> watchMatch(String matchId) => server.matchChanges.stream
      .where((id) => id == matchId && server.online)
      .map((id) => _decode(server.snapshots[id]!));

  @override
  Stream<Ball> watchBalls(String matchId) => server.ballInserts.stream
      .map((s) => Ball.fromMap(jsonDecode(s) as Map<String, dynamic>))
      .where((b) => b.matchId == matchId);

  @override
  Future<void> leaveMatch(String matchId) async {}
}
