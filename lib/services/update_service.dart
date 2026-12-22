import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

enum UpdateStatus { upToDate, available, unavailable }

class UpdateResult {
  final UpdateStatus status;
  final String currentVersion;
  final String? latestVersion;
  final String? notes;
  final String? downloadUrl;
  final String? releasePageUrl;
  final String? message;

  const UpdateResult({
    required this.status,
    required this.currentVersion,
    this.latestVersion,
    this.notes,
    this.downloadUrl,
    this.releasePageUrl,
    this.message,
  });
}

/// Checks GitHub Releases for a newer APK.
///
/// The app is distributed outside the Play Store, so nothing updates it
/// automatically. Without a check like this, everyone stays on whatever
/// version they first installed.
class UpdateService {
  UpdateService._();

  /// Keep in step with `version:` in pubspec.yaml.
  static const String currentVersion = '1.0.0';

  /// Set to the repository that hosts the releases, as "owner/name".
  ///
  /// Left empty deliberately: until it is filled in, the check reports that
  /// updates are not configured rather than silently contacting some other
  /// repository.
  static const String repository =
      String.fromEnvironment('UPDATE_REPO', defaultValue: '');

  static String get _apiUrl =>
      'https://api.github.com/repos/$repository/releases/latest';

  static Future<UpdateResult> check() async {
    if (repository.isEmpty) {
      return const UpdateResult(
        status: UpdateStatus.unavailable,
        currentVersion: currentVersion,
        message: 'Update checking is not set up in this build.',
      );
    }

    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
      final request = await client.getUrl(Uri.parse(_apiUrl));
      // GitHub requires a User-Agent. A generic one is used deliberately: it
      // identifies the app, and carries nothing about who is running it.
      request.headers.set(HttpHeaders.userAgentHeader, 'CricScores');
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');

      final response = await request.close();
      if (response.statusCode != 200) {
        return UpdateResult(
          status: UpdateStatus.unavailable,
          currentVersion: currentVersion,
          message: response.statusCode == 404
              ? 'No releases published yet.'
              : 'Could not check for updates (${response.statusCode}).',
        );
      }

      final body = await response.transform(utf8.decoder).join();
      final json = jsonDecode(body);
      if (json is! Map<String, dynamic>) {
        return const UpdateResult(
          status: UpdateStatus.unavailable,
          currentVersion: currentVersion,
          message: 'Unexpected response from GitHub.',
        );
      }

      final tag = (json['tag_name'] as String?)?.trim() ?? '';
      final latest = tag.startsWith('v') ? tag.substring(1) : tag;
      if (latest.isEmpty) {
        return const UpdateResult(
          status: UpdateStatus.unavailable,
          currentVersion: currentVersion,
          message: 'No releases published yet.',
        );
      }

      String? apkUrl;
      final assets = json['assets'];
      if (assets is List) {
        for (final asset in assets) {
          if (asset is Map && (asset['name'] as String?)?.endsWith('.apk') == true) {
            apkUrl = asset['browser_download_url'] as String?;
            break;
          }
        }
      }

      final newer = isNewer(latest, currentVersion);
      return UpdateResult(
        status: newer ? UpdateStatus.available : UpdateStatus.upToDate,
        currentVersion: currentVersion,
        latestVersion: latest,
        notes: (json['body'] as String?)?.trim(),
        downloadUrl: apkUrl,
        releasePageUrl: json['html_url'] as String?,
      );
    } catch (e) {
      debugPrint('Update check failed: $e');
      return const UpdateResult(
        status: UpdateStatus.unavailable,
        currentVersion: currentVersion,
        message: 'Could not reach GitHub. Check your connection.',
      );
    } finally {
      client?.close(force: true);
    }
  }

  /// Compares dotted version strings numerically, so 1.10.0 beats 1.9.0.
  /// A plain string comparison gets that backwards.
  @visibleForTesting
  static bool isNewer(String candidate, String current) {
    List<int> parts(String v) => v
        .split(RegExp(r'[.+-]'))
        .map((p) => int.tryParse(p) ?? 0)
        .toList();

    final a = parts(candidate);
    final b = parts(current);
    final length = a.length > b.length ? a.length : b.length;

    for (var i = 0; i < length; i++) {
      final x = i < a.length ? a[i] : 0;
      final y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  /// Opens the APK (or the release page) in the browser.
  static Future<void> openDownload(UpdateResult result) async {
    final url = result.downloadUrl ?? result.releasePageUrl;
    if (url == null) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
