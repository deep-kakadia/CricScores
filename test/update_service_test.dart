import 'package:flutter_test/flutter_test.dart';
import 'package:cric_scores/services/update_service.dart';

void main() {
  group('UpdateService.isNewer', () {
    test('detects a straightforward newer version', () {
      expect(UpdateService.isNewer('1.0.1', '1.0.0'), isTrue);
      expect(UpdateService.isNewer('1.1.0', '1.0.9'), isTrue);
      expect(UpdateService.isNewer('2.0.0', '1.9.9'), isTrue);
    });

    test('compares numerically, not as strings', () {
      // The case a plain string comparison gets wrong: "1.10.0" < "1.9.0"
      // alphabetically, but 10 is a later minor than 9.
      expect(UpdateService.isNewer('1.10.0', '1.9.0'), isTrue);
      expect(UpdateService.isNewer('1.9.0', '1.10.0'), isFalse);
    });

    test('is false for the same version', () {
      expect(UpdateService.isNewer('1.0.0', '1.0.0'), isFalse);
    });

    test('is false for an older version', () {
      expect(UpdateService.isNewer('0.9.0', '1.0.0'), isFalse);
      expect(UpdateService.isNewer('1.0.0', '1.0.1'), isFalse);
    });

    test('handles differing numbers of parts', () {
      expect(UpdateService.isNewer('1.0.1', '1.0'), isTrue);
      expect(UpdateService.isNewer('1.0', '1.0.0'), isFalse);
      expect(UpdateService.isNewer('1.1', '1.0.9'), isTrue);
    });

    test('ignores a build suffix', () {
      expect(UpdateService.isNewer('1.0.0+5', '1.0.0+4'), isTrue);
      expect(UpdateService.isNewer('1.0.0', '1.0.0+1'), isFalse);
    });

    test('treats unparseable parts as zero rather than throwing', () {
      expect(() => UpdateService.isNewer('x.y.z', '1.0.0'), returnsNormally);
      expect(UpdateService.isNewer('x.y.z', '1.0.0'), isFalse);
    });
  });

  group('UpdateService.check without a repository configured', () {
    test('reports unavailable instead of contacting anything', () async {
      final result = await UpdateService.check();
      expect(result.status, UpdateStatus.unavailable);
      expect(result.message, contains('not set up'));
    });
  });
}
