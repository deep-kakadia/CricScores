import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/ball.dart';
import '../models/match.dart';
import '../utils/join_key.dart';

/// Why a live operation failed, in terms the UI can act on.
enum LiveError { notSignedIn, notConfigured, noSuchKey, network, server }

class LiveException implements Exception {
  final LiveError kind;
  final String message;
  const LiveException(this.kind, this.message);

  @override
  String toString() => message;
}

/// Publishes and follows matches over the internet, through Supabase.
///
/// Replaces the LAN server/client pair: viewers no longer need to be on the
/// same Wi-Fi, only to know the match's join key.
///
/// Everything here is best-effort by design. The scorer's own SQLite database
/// is the source of truth; if a push fails the match carries on locally and
/// the next successful push carries the full snapshot, so a dropped delivery
/// repairs itself rather than leaving viewers permanently behind.
class LiveMatchService {
  SupabaseClient get _client => Supabase.instance.client;

  static const String _matchesTable = 'live_matches';
  static const String _ballsTable = 'live_balls';

  String? get _userId => _client.auth.currentUser?.id;

  // ---------------------------------------------------------------------------
  // Scorer side
  // ---------------------------------------------------------------------------

  /// Creates or refreshes the shared copy of [match].
  ///
  /// Idempotent: calling it again for the same match updates the existing row,
  /// so re-sharing after a disconnect is safe.
  Future<void> publishMatch(CricketMatch match) async {
    final userId = _requireUser();
    final key = match.joinKey;
    if (key == null || !JoinKey.isValid(key)) {
      throw const LiveException(
        LiveError.server,
        'This match has no valid join key.',
      );
    }

    try {
      await _client.from(_matchesTable).upsert({
        'id': match.id,
        'join_key': JoinKey.normalise(key),
        'scorer_id': userId,
        'team1_name': match.team1.name,
        'team2_name': match.team2.name,
        'summary': _summaryOf(match),
        'is_complete': match.isMatchComplete,
        'snapshot': match.toMap(),
      });
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    } catch (e) {
      throw LiveException(LiveError.network, 'Could not reach the server. $e');
    }
  }

  /// Pushes the latest state after a delivery.
  ///
  /// The snapshot is what viewers render; the ball row is what triggers their
  /// animations.
  Future<void> pushBall(CricketMatch match, Ball ball) async {
    _requireUser();
    try {
      await _client.from(_matchesTable).update({
        'summary': _summaryOf(match),
        'is_complete': match.isMatchComplete,
        'snapshot': match.toMap(),
      }).eq('id', match.id);

      await _client.from(_ballsTable).upsert({
        'id': ball.id,
        'match_id': match.id,
        'innings': ball.innings,
        'over_number': ball.overNumber,
        'ball_number': ball.ballNumber,
        'payload': ball.toMap(),
      });
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    } catch (e) {
      throw LiveException(LiveError.network, 'Could not reach the server. $e');
    }
  }

  /// Pushes state after something that is not a new delivery — an undo, the
  /// innings break, a penalty.
  Future<void> pushState(CricketMatch match) async {
    _requireUser();
    try {
      await _client.from(_matchesTable).update({
        'summary': _summaryOf(match),
        'is_complete': match.isMatchComplete,
        'snapshot': match.toMap(),
      }).eq('id', match.id);
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    } catch (e) {
      throw LiveException(LiveError.network, 'Could not reach the server. $e');
    }
  }

  /// Removes a ball that was undone, so a viewer joining later does not replay
  /// a delivery that no longer happened.
  Future<void> removeBall(String ballId) async {
    _requireUser();
    try {
      await _client.from(_ballsTable).delete().eq('id', ballId);
    } catch (_) {
      // The snapshot is authoritative; a stale ball row only affects
      // animations, so this is not worth surfacing.
    }
  }

  /// Stops sharing. The match stays in the local database.
  Future<void> unpublishMatch(String matchId) async {
    _requireUser();
    try {
      await _client.from(_matchesTable).delete().eq('id', matchId);
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    }
  }

  /// How many people are watching.
  Future<int> viewerCount(String matchId) async {
    try {
      final rows = await _client
          .from('live_viewers')
          .select('user_id')
          .eq('match_id', matchId);
      return (rows as List).length;
    } catch (_) {
      return 0;
    }
  }

  // ---------------------------------------------------------------------------
  // Viewer side
  // ---------------------------------------------------------------------------

  /// Exchanges a join key for access, returning the match id.
  ///
  /// Throws [LiveError.noSuchKey] when no live match has that key.
  Future<String> joinByKey(String key) async {
    _requireUser();
    if (!JoinKey.isValid(key)) {
      throw const LiveException(
        LiveError.noSuchKey,
        'That key is not valid. Check the 8 characters.',
      );
    }
    try {
      final result = await _client.rpc(
        'join_live_match',
        params: {'key': JoinKey.normalise(key)},
      );
      if (result == null) {
        throw const LiveException(
          LiveError.noSuchKey,
          'No live match found with that key.',
        );
      }
      return result as String;
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    } on LiveException {
      rethrow;
    } catch (e) {
      throw LiveException(LiveError.network, 'Could not reach the server. $e');
    }
  }

  /// Reads the current state of a joined match.
  Future<CricketMatch?> fetchMatch(String matchId) async {
    try {
      final row = await _client
          .from(_matchesTable)
          .select('snapshot')
          .eq('id', matchId)
          .maybeSingle();
      if (row == null) return null;
      return _decodeSnapshot(row['snapshot']);
    } catch (e) {
      debugPrint('fetchMatch failed: $e');
      return null;
    }
  }

  /// Live state of a joined match. Emits on every scorer update.
  Stream<CricketMatch> watchMatch(String matchId) {
    return _client
        .from(_matchesTable)
        .stream(primaryKey: ['id'])
        .eq('id', matchId)
        .map((rows) {
          if (rows.isEmpty) return null;
          return _decodeSnapshot(rows.first['snapshot']);
        })
        .where((m) => m != null)
        .cast<CricketMatch>();
  }

  /// Deliveries as they are bowled, for animations.
  ///
  /// Emits only balls that arrive AFTER subscribing — a viewer joining at the
  /// 15th over should not be shown fifteen overs of replayed celebrations.
  Stream<Ball> watchBalls(String matchId) {
    final subscribedAt = DateTime.now().toUtc();
    final seen = <String>{};

    return _client
        .from(_ballsTable)
        .stream(primaryKey: ['id'])
        .eq('match_id', matchId)
        .expand<Ball>((rows) {
          final fresh = <Ball>[];
          for (final row in rows) {
            final id = row['id'] as String?;
            if (id == null || seen.contains(id)) continue;

            final created = DateTime.tryParse(
              (row['created_at'] as String?) ?? '',
            )?.toUtc();
            seen.add(id);
            if (created != null && created.isBefore(subscribedAt)) continue;

            final ball = _decodeBall(row['payload']);
            if (ball != null) fresh.add(ball);
          }
          return fresh;
        });
  }

  /// Stops watching, so the scorer's viewer count is accurate.
  Future<void> leaveMatch(String matchId) async {
    final userId = _userId;
    if (userId == null) return;
    try {
      await _client
          .from('live_viewers')
          .delete()
          .eq('match_id', matchId)
          .eq('user_id', userId);
    } catch (_) {
      // Leaving is cosmetic; failing to record it changes nothing for the user.
    }
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  String _requireUser() {
    final id = _userId;
    if (id == null) {
      throw const LiveException(
        LiveError.notSignedIn,
        'Sign in to share or watch a live match.',
      );
    }
    return id;
  }

  static String _summaryOf(CricketMatch m) {
    final runs = m.currentInnings == 1 ? m.innings1Runs : m.innings2Runs;
    final wickets =
        m.currentInnings == 1 ? m.innings1Wickets : m.innings2Wickets;
    final balls = m.currentInnings == 1 ? m.innings1Overs : m.innings2Overs;
    final safeRuns = runs < 0 ? 0 : runs;
    return '$safeRuns/$wickets (${balls ~/ 6}.${balls % 6})';
  }

  CricketMatch? _decodeSnapshot(dynamic snapshot) {
    try {
      if (snapshot is Map) {
        return CricketMatch.fromMap(Map<String, dynamic>.from(snapshot));
      }
    } catch (e) {
      // A snapshot written by a newer version of the app could fail to parse.
      // Dropping it leaves the previous state on screen, which is far better
      // than tearing down the viewer.
      debugPrint('Could not decode live snapshot: $e');
    }
    return null;
  }

  Ball? _decodeBall(dynamic payload) {
    try {
      if (payload is Map) {
        return Ball.fromMap(Map<String, dynamic>.from(payload));
      }
    } catch (e) {
      debugPrint('Could not decode live ball: $e');
    }
    return null;
  }

  LiveException _mapPostgrest(PostgrestException e) {
    // 42501 = insufficient privilege, i.e. an RLS policy refused this.
    if (e.code == '42501') {
      return const LiveException(
        LiveError.server,
        'You do not have access to that match.',
      );
    }
    if (e.code == 'PGRST301' || (e.message).contains('JWT')) {
      return const LiveException(
        LiveError.notSignedIn,
        'Your session expired. Sign in again.',
      );
    }
    return LiveException(LiveError.server, e.message);
  }
}
