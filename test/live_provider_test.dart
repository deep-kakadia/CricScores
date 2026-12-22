import 'package:flutter_test/flutter_test.dart';
import 'package:cric_scores/providers/live_provider.dart';

void main() {
  group('LiveProvider without Supabase configured', () {
    late LiveProvider provider;

    setUp(() => provider = LiveProvider());
    tearDown(() => provider.dispose());

    test('reports itself unavailable', () {
      // No SUPABASE_URL / SUPABASE_ANON_KEY is passed in a test build, so the
      // whole live feature must present as off rather than half-working.
      expect(provider.isAvailable, isFalse);
    });

    test('starts idle and offline', () {
      expect(provider.role, LiveRole.idle);
      expect(provider.connection, LiveConnection.offline);
      expect(provider.isBroadcasting, isFalse);
      expect(provider.isWatching, isFalse);
      expect(provider.viewerMatch, isNull);
    });

    test('watching by key fails with a message instead of throwing', () async {
      final ok = await provider.watchByKey('5Y7T316Y');
      expect(ok, isFalse);
      expect(provider.errorMessage, isNotNull);
      expect(provider.role, LiveRole.idle);
    });

    test('broadcast calls are no-ops when not broadcasting', () {
      // Scoring must never depend on live sharing being on.
      expect(() => provider.broadcastBallRemoved('x'), returnsNormally);
      expect(provider.pendingPushes, 0);
    });

    test('clearError removes the message', () async {
      await provider.watchByKey('5Y7T316Y');
      expect(provider.errorMessage, isNotNull);
      provider.clearError();
      expect(provider.errorMessage, isNull);
    });
  });
}
