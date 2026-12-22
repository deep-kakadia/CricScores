import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';

/// Exports and restores everything the app has stored.
///
/// Matters because the entire history lives in one SQLite file in the app's
/// private storage: uninstalling the app, or losing the phone, loses every
/// match and every career stat with no recovery. A backup is the difference
/// between an app people trust with a season and one they do not.
class BackupService {
  BackupService._();

  /// Bumped when the shape of the backup changes, so a restore can refuse a
  /// file it does not understand rather than corrupting the database.
  static const int formatVersion = 1;

  static const List<String> _tables = [
    'players',
    'teams',
    'team_players',
    'tournaments',
    'tournament_teams',
    'matches',
    'match_config',
    'match_players',
    'balls',
  ];

  // ---------------------------------------------------------------------------
  // Export
  // ---------------------------------------------------------------------------

  /// Writes every table to a JSON file and returns it, ready to share or save.
  static Future<File> export() async {
    final db = await DatabaseHelper.instance.database;

    final data = <String, dynamic>{};
    for (final table in _tables) {
      data[table] = await db.query(table);
    }

    final payload = {
      'format': formatVersion,
      'app': 'CricScores',
      'schemaVersion': await db.getVersion(),
      'exportedAt': DateTime.now().toIso8601String(),
      'counts': {for (final t in _tables) t: (data[t] as List).length},
      'data': data,
    };

    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now());
    final file = File('${dir.path}/CricScores_backup_$stamp.json');
    await file.writeAsString(jsonEncode(payload));
    return file;
  }

  /// A short human summary of what a backup file holds, for the confirm
  /// dialog — restoring is destructive, so the user should see what they are
  /// about to swap in.
  static Future<BackupSummary> inspect(File file) async {
    final raw = await file.readAsString();
    final decoded = jsonDecode(raw);

    if (decoded is! Map<String, dynamic>) {
      throw const BackupException('That file is not a CricScores backup.');
    }
    if (decoded['app'] != 'CricScores') {
      throw const BackupException('That file is not a CricScores backup.');
    }
    final format = decoded['format'];
    if (format is! int || format > formatVersion) {
      throw const BackupException(
        'That backup was made by a newer version of the app. Update first.',
      );
    }

    final counts = (decoded['counts'] as Map?)?.cast<String, dynamic>() ?? {};
    return BackupSummary(
      exportedAt: DateTime.tryParse(decoded['exportedAt'] as String? ?? ''),
      matches: (counts['matches'] as int?) ?? 0,
      teams: (counts['teams'] as int?) ?? 0,
      players: (counts['players'] as int?) ?? 0,
      tournaments: (counts['tournaments'] as int?) ?? 0,
    );
  }

  // ---------------------------------------------------------------------------
  // Restore
  // ---------------------------------------------------------------------------

  /// Replaces everything in the database with the contents of [file].
  ///
  /// Destructive, and deliberately all-or-nothing: the whole restore runs in
  /// one transaction, so a malformed file leaves the existing data untouched
  /// rather than half-replaced.
  static Future<void> restore(File file) async {
    final raw = await file.readAsString();
    final decoded = jsonDecode(raw);

    if (decoded is! Map<String, dynamic> || decoded['app'] != 'CricScores') {
      throw const BackupException('That file is not a CricScores backup.');
    }
    final data = decoded['data'];
    if (data is! Map) {
      throw const BackupException('That backup is missing its data.');
    }

    final db = await DatabaseHelper.instance.database;

    await db.transaction((txn) async {
      // Foreign keys are ON, so delete children before parents and insert in
      // the reverse order.
      for (final table in _tables.reversed) {
        await txn.delete(table);
      }

      for (final table in _tables) {
        final rows = data[table];
        if (rows is! List) continue;
        for (final row in rows) {
          if (row is! Map) continue;
          await txn.insert(
            table,
            Map<String, Object?>.from(row),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
  }
}

class BackupSummary {
  final DateTime? exportedAt;
  final int matches;
  final int teams;
  final int players;
  final int tournaments;

  const BackupSummary({
    required this.exportedAt,
    required this.matches,
    required this.teams,
    required this.players,
    required this.tournaments,
  });

  String get description {
    final when = exportedAt == null
        ? 'unknown date'
        : DateFormat('d MMM yyyy, HH:mm').format(exportedAt!);
    return '$matches matches, $teams teams, $players players, '
        '$tournaments tournaments\nBacked up $when';
  }
}

class BackupException implements Exception {
  final String message;
  const BackupException(this.message);

  @override
  String toString() => message;
}
