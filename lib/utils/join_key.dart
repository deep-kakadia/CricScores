import 'dart:math';

/// The code a viewer types to watch a match live.
///
/// Format: eight characters, shown to the user as `XXXX - XXXX`.
/// The separator (space, dash, space) is drawn by the UI and is never part of
/// the stored or typed value — the user only ever enters the eight characters.
///
/// Rule: the 2nd, 4th and 8th characters are always letters. The rest may be a
/// letter or a digit. Example: `5Y7T-316Y`.
class JoinKey {
  JoinKey._();

  /// Letters used in keys.
  ///
  /// I, L and O are left out: on a phone screen they are too easily read as 1,
  /// 1 and 0. Since the digits 0 and 1 are kept, dropping the three lookalike
  /// letters makes every character unambiguous when read off someone else's
  /// screen, which is exactly how these keys get shared.
  static const String letters = 'ABCDEFGHJKMNPQRSTUVWXYZ';
  static const String digits = '0123456789';
  static const String alphanumeric = '$letters$digits';

  /// Total characters in a key, excluding the separator.
  static const int length = 8;

  /// 1-based positions that must hold a letter.
  static const List<int> letterPositions = [2, 4, 8];

  static bool _mustBeLetter(int indexZeroBased) =>
      letterPositions.contains(indexZeroBased + 1);

  /// Generates one key. Pass [random] in tests for a deterministic result.
  ///
  /// Uses [Random.secure] by default so keys cannot be predicted from one
  /// another — a guessable key would let anyone watch any match.
  static String generate({Random? random}) {
    final rng = random ?? Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      final pool = _mustBeLetter(i) ? letters : alphanumeric;
      buffer.write(pool[rng.nextInt(pool.length)]);
    }
    return buffer.toString();
  }

  /// Generates a key that is not in [taken].
  ///
  /// Gives up after [maxAttempts] and returns the last candidate rather than
  /// looping forever; the caller is expected to enforce real uniqueness with a
  /// database constraint.
  static String generateUnique(
    Set<String> taken, {
    Random? random,
    int maxAttempts = 50,
  }) {
    String key = generate(random: random);
    var attempts = 0;
    while (taken.contains(key) && attempts < maxAttempts) {
      key = generate(random: random);
      attempts++;
    }
    return key;
  }

  /// Strips the separator and any stray spacing, and upper-cases.
  ///
  /// Accepts what a person might realistically type or paste:
  /// `5y7t316y`, `5Y7T-316Y`, `5Y7T - 316Y`.
  static String normalise(String input) {
    return input
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]'), '');
  }

  /// True when [input] is a well-formed key.
  static bool isValid(String input) {
    final key = normalise(input);
    if (key.length != length) return false;
    for (var i = 0; i < length; i++) {
      final ch = key[i];
      if (_mustBeLetter(i)) {
        if (!letters.contains(ch)) return false;
      } else if (!alphanumeric.contains(ch)) {
        return false;
      }
    }
    return true;
  }

  /// A message explaining why [input] is not usable, or null when it is fine.
  static String? validationError(String input) {
    final key = normalise(input);
    if (key.isEmpty) return 'Enter the match key';
    if (key.length < length) return 'The key is 8 characters';
    if (key.length > length) return 'The key is only 8 characters';
    for (final position in letterPositions) {
      final ch = key[position - 1];
      if (!letters.contains(ch)) {
        if (digits.contains(ch)) {
          return 'Character $position must be a letter';
        }
        // A character that is neither: almost always I, L or O.
        return 'Character $position must be a letter (not I, L or O)';
      }
    }
    for (var i = 0; i < length; i++) {
      if (!alphanumeric.contains(key[i])) {
        return 'I, L and O are not used in keys — did you mean 1 or 0?';
      }
    }
    return null;
  }

  /// Formats a stored key for display: `5Y7T - 316Y`.
  static String format(String key) {
    final value = normalise(key);
    if (value.length != length) return value;
    return '${value.substring(0, 4)} - ${value.substring(4)}';
  }

  /// Formats without spaces, for sharing in text: `5Y7T-316Y`.
  static String formatCompact(String key) {
    final value = normalise(key);
    if (value.length != length) return value;
    return '${value.substring(0, 4)}-${value.substring(4)}';
  }
}
