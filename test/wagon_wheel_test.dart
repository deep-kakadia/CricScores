import 'package:flutter_test/flutter_test.dart';
import 'package:cric_scores/models/ball.dart';
import 'package:cric_scores/widgets/wagon_wheel.dart';

Ball _ball({
  String? zone,
  int baseRuns = 1,
  bool isWide = false,
}) {
  return Ball(
    matchId: 'm',
    innings: 1,
    overNumber: 0,
    ballNumber: 1,
    batsmanId: 'b1',
    bowlerId: 'bo1',
    baseRuns: baseRuns,
    runsScored: baseRuns,
    shotZone: zone,
    isWide: isWide,
  );
}

void main() {
  group('WagonShot.fromBall', () {
    test('returns null when no shot zone was recorded', () {
      expect(WagonShot.fromBall(_ball(zone: null)), isNull);
      expect(WagonShot.fromBall(_ball(zone: '')), isNull);
    });

    test('returns null for an unknown zone name', () {
      expect(WagonShot.fromBall(_ball(zone: 'somewhereElse')), isNull);
    });

    test('returns null for a wide, which the batter did not hit', () {
      expect(WagonShot.fromBall(_ball(zone: 'cover', isWide: true)), isNull);
    });

    test('maps a known zone to an angle and distance', () {
      final shot = WagonShot.fromBall(_ball(zone: 'cover'));
      expect(shot, isNotNull);
      expect(shot!.angleDeg, greaterThan(90));
      expect(shot.angleDeg, lessThan(180));
      expect(shot.distance, inInclusiveRange(0, 1));
    });

    test('sixes reach the rope regardless of the fielding position', () {
      final six = WagonShot.fromBall(_ball(zone: 'cover', baseRuns: 6));
      expect(six!.isSix, isTrue);
      expect(six.distance, 1.0);
    });

    test('fours are drawn almost to the rope', () {
      final four = WagonShot.fromBall(_ball(zone: 'point', baseRuns: 4));
      expect(four!.isFour, isTrue);
      expect(four.distance, greaterThan(0.9));
    });

    test('handles the turf ground zone names too', () {
      for (final zone in ['offSide', 'legSide', 'straight', 'behindWicket']) {
        expect(WagonShot.fromBall(_ball(zone: zone)), isNotNull, reason: zone);
      }
    });

    test('leg-side zones sit in the second half of the circle', () {
      final leg = WagonShot.fromBall(_ball(zone: 'midWicket'))!;
      final off = WagonShot.fromBall(_ball(zone: 'cover'))!;
      expect(leg.angleDeg, greaterThan(180));
      expect(off.angleDeg, lessThan(180));
    });
  });

  group('prettyZoneName', () {
    test('splits camelCase into words', () {
      expect(prettyZoneName('deepMidWicket'), 'Deep mid wicket');
      expect(prettyZoneName('cover'), 'Cover');
    });
  });
}
