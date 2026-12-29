import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:cric_scores/models/ball.dart';
import 'package:cric_scores/models/match.dart';
import 'package:cric_scores/providers/live_provider.dart';
import 'package:cric_scores/providers/match_provider.dart';
import 'package:cric_scores/services/live_match_service.dart';

import 'support/app_harness.dart';
import 'support/fake_live_service.dart';

void main() {
  setUpAll(setUpHarness);

  group('without Supabase configured', () {
    test('is off, and scoring calls are harmless', () async {
      final p = LiveProvider();
      expect([p.isAvailable, p.role], [false, LiveRole.idle]);
      expect(await p.watchByKey('5Y7T316Y'), isFalse);
      expect(p.errorMessage, isNotNull);
      p.clearError();
      expect(p.errorMessage, isNull);
      expect(() => p.broadcastBallRemoved('x'), returnsNormally);
      expect(p.pendingPushes, 0);
      p.dispose();
    });
  });

  group('scorer to viewer', () {
    late FakeLiveServer server;
    late LiveProvider scorer, viewer;
    late MatchProvider scoring;
    late CricketMatch match;

    setUp(() async {
      server = FakeLiveServer();
      scorer = LiveProvider(service: FakeLiveService(server), available: true);
      viewer = LiveProvider(service: FakeLiveService(server), available: true);
      scoring = MatchProvider();
      match = await startMatch(scoring);
    });
    tearDown(() {
      scorer.dispose();
      viewer.dispose();
    });

    Future<void> bowl(int runs) async {
      await playBalls(scoring, '$runs');
      scorer.broadcastBall(match, scoring.currentBalls.last);
      await pumpEventQueue();
    }

    test('every ball arrives, with the same score on both phones', () async {
      expect(await scorer.startBroadcast(match), isTrue);
      expect(await viewer.watchByKey(match.joinKey!), isTrue);
      final seen = <Ball>[];
      viewer.ballEvents.listen(seen.add);
      await bowl(4);
      await bowl(1);
      expect(viewer.viewerMatch!.innings1Runs, 5);
      expect(seen.map((b) => b.runsScored), [4, 1]);
      expect(scorer.pendingPushes, 0);
      expect(viewer.connection, LiveConnection.live);
    });

    test('lost signal catches up by itself', () async {
      await scorer.startBroadcast(match);
      await viewer.watchByKey(match.joinKey!);
      server.online = false;
      await bowl(6);
      await viewer.refresh();
      expect(scorer.connection, LiveConnection.retrying);
      expect(viewer.connection, LiveConnection.retrying);
      server.online = true;
      await bowl(2);
      await viewer.refresh();
      expect(viewer.viewerMatch!.innings1Runs, 8);
      expect(viewer.connection, LiveConnection.live);
      expect(scorer.pendingPushes, 0);
    });

    test('sharing started with no signal still goes live later', () async {
      server.online = false;
      expect(await scorer.startBroadcast(match), isFalse);
      server.online = true;
      await bowl(3);
      expect(await viewer.watchByKey(match.joinKey!), isTrue);
      expect(viewer.viewerMatch!.innings1Runs, 3);
    });

    test('viewer is told when sharing stops, and keeps the last score', () async {
      await scorer.startBroadcast(match);
      await viewer.watchByKey(match.joinKey!);
      await bowl(4);
      await scorer.stopBroadcast();
      await viewer.refresh();
      expect([viewer.sharingEnded, viewer.viewerMatch!.innings1Runs], [true, 4]);
    });

    test('a wrong key is refused', () async {
      await scorer.startBroadcast(match);
      expect(await viewer.watchByKey('AAAA111A'), isFalse);
      expect(viewer.errorMessage, contains('No live match'));
      expect(viewer.role, LiveRole.idle);
    });
  });

  test('LiveException shows its message', () {
    expect('${const LiveException(LiveError.network, 'No signal')}', 'No signal');
  });
}
