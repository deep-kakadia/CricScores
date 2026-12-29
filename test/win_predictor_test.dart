import 'package:flutter_test/flutter_test.dart';

import 'package:cric_scores/engines/win_predictor.dart';

void main() {
  double first(int overs, int runs1, int out1, int balls1,
          [int? runs2, int out2 = 0, int balls2 = 0, int wickets = 10]) =>
      WinPredictor.firstTeamChance(
          totalBalls: overs * 6, wickets: wickets,
          runs1: runs1, out1: out1, balls1: balls1,
          runs2: runs2, out2: out2, balls2: balls2);
  double chase(int overs, int runs1, int runs2, int out2, int balls2) =>
      1 - first(overs, runs1, 5, overs * 6, runs2, out2, balls2);

  test('it starts level, whatever the length of match', () {
    for (final overs in [1, 5, 8, 10, 20, 50]) {
      expect(first(overs, 0, 0, 0), closeTo(.5, .01), reason: '$overs overs');
    }
  });

  test('a finished match is certain, and a tie is even', () {
    expect(chase(20, 150, 151, 4, 110), 1);
    expect(chase(20, 150, 149, 4, 120), 0);
    expect(chase(20, 150, 150, 4, 120), .5);
    expect(chase(20, 150, 120, 10, 90), 0, reason: 'all out');
  });

  test('sensible chances for familiar positions', () {
    expect(chase(20, 160, 60, 2, 60), inInclusiveRange(.08, .3));
    expect(chase(20, 160, 100, 2, 60), greaterThan(.85));
    expect(chase(20, 160, 60, 7, 60), lessThan(.1));
    expect(chase(20, 150, 145, 5, 119), lessThan(.12), reason: '6 off 1');
    expect(chase(20, 150, 149, 5, 114), greaterThan(.95), reason: '2 off 6');
    expect(chase(8, 94, 35, 2, 20), inInclusiveRange(.12, .35));
    // A short match is not judged by twenty-over totals.
    expect(first(5, 60, 2, 30), inInclusiveRange(.6, .95));
    expect(first(20, 60, 2, 30), greaterThan(.6));
  });

  test('runs always help and wickets always hurt', () {
    for (var b = 6; b < 80; b += 18) {
      expect(chase(20, 160, b + 10, 3, b), greaterThan(chase(20, 160, b, 3, b)));
      expect(chase(20, 160, b, 3, b), greaterThan(chase(20, 160, b, 5, b)));
      expect(first(20, b + 10, 2, b), greaterThan(first(20, b, 2, b)));
      expect(first(20, b, 2, b), greaterThan(first(20, b, 5, b)));
    }
  });

  test('quick enough to work out after every ball', () {
    final clock = Stopwatch()..start();
    for (var i = 0; i < 10; i++) {
      first(50, 30 + i * 9, 1, 40 + i);
    }
    expect(clock.elapsedMilliseconds / 10, lessThan(400));
    printOnFailure('${clock.elapsedMilliseconds / 10} ms each');
  });
}
