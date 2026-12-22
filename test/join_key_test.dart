import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:cric_scores/utils/join_key.dart';

void main() {
  group('JoinKey.generate', () {
    test('produces 8 characters', () {
      for (var i = 0; i < 200; i++) {
        expect(JoinKey.generate().length, 8);
      }
    });

    test('2nd, 4th and 8th characters are always letters', () {
      for (var i = 0; i < 500; i++) {
        final key = JoinKey.generate();
        for (final pos in JoinKey.letterPositions) {
          expect(
            JoinKey.letters.contains(key[pos - 1]),
            isTrue,
            reason: 'position $pos of $key should be a letter',
          );
        }
      }
    });

    test('never uses the lookalike letters I, L or O', () {
      for (var i = 0; i < 500; i++) {
        final key = JoinKey.generate();
        expect(key.contains('I'), isFalse, reason: key);
        expect(key.contains('L'), isFalse, reason: key);
        expect(key.contains('O'), isFalse, reason: key);
      }
    });

    test('every generated key validates', () {
      for (var i = 0; i < 500; i++) {
        expect(JoinKey.isValid(JoinKey.generate()), isTrue);
      }
    });

    test('is deterministic with a seeded Random', () {
      expect(
        JoinKey.generate(random: Random(42)),
        JoinKey.generate(random: Random(42)),
      );
    });

    test('generateUnique avoids keys already taken', () {
      final taken = <String>{};
      for (var i = 0; i < 100; i++) {
        final key = JoinKey.generateUnique(taken);
        expect(taken.contains(key), isFalse);
        taken.add(key);
      }
    });
  });

  group('JoinKey.normalise', () {
    test('accepts the formats a person might type or paste', () {
      for (final input in ['5Y7T316Y', '5y7t316y', '5Y7T-316Y', '5Y7T - 316Y']) {
        expect(JoinKey.normalise(input), '5Y7T316Y', reason: input);
      }
    });
  });

  group('JoinKey.isValid', () {
    test('accepts the documented example', () {
      expect(JoinKey.isValid('5Y7T-316Y'), isTrue);
    });

    test('rejects a digit in a letter-only position', () {
      // 2nd character is a digit.
      expect(JoinKey.isValid('557T316Y'), isFalse);
      // 4th character is a digit.
      expect(JoinKey.isValid('5Y73316Y'), isFalse);
      // 8th character is a digit.
      expect(JoinKey.isValid('5Y7T3167'), isFalse);
    });

    test('rejects wrong lengths', () {
      expect(JoinKey.isValid('5Y7T316'), isFalse);
      expect(JoinKey.isValid('5Y7T316YZ'), isFalse);
      expect(JoinKey.isValid(''), isFalse);
    });

    test('rejects the excluded lookalike letters', () {
      expect(JoinKey.isValid('5I7T316Y'), isFalse);
      expect(JoinKey.isValid('5Y7T316O'), isFalse);
    });
  });

  group('JoinKey.validationError', () {
    test('names the offending position for a digit where a letter is needed', () {
      expect(JoinKey.validationError('557T316Y'), contains('2'));
      expect(JoinKey.validationError('5Y73316Y'), contains('4'));
      expect(JoinKey.validationError('5Y7T3167'), contains('8'));
    });

    test('is null for a valid key', () {
      expect(JoinKey.validationError('5Y7T-316Y'), isNull);
    });

    test('complains about length before anything else', () {
      expect(JoinKey.validationError('5Y7'), contains('8 characters'));
    });
  });

  group('JoinKey.format', () {
    test('inserts the separator with spaces for display', () {
      expect(JoinKey.format('5Y7T316Y'), '5Y7T - 316Y');
    });

    test('compact form uses a bare dash', () {
      expect(JoinKey.formatCompact('5Y7T316Y'), '5Y7T-316Y');
    });

    test('round-trips through normalise', () {
      final key = JoinKey.generate();
      expect(JoinKey.normalise(JoinKey.format(key)), key);
    });
  });
}
