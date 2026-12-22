import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'match.dart';
import 'team.dart';

class Tournament {
  final String id;
  String name;
  List<Team> teams;
  List<CricketMatch> matches; // group stage matches
  List<CricketMatch> knockoutMatches; // QF, SF, Final
  MatchConfig defaultConfig;
  bool isComplete;
  String? winnerId;
  DateTime createdAt;

  // Group stage
  int numberOfGroups; // e.g. 1, 2, 4, 8
  Map<String, List<String>> groups; // {"Group A": [teamId1, teamId2...]}
  int qualifyPerGroup; // how many teams qualify from each group (1 or 2)
  String stage; // 'group', 'quarterfinal', 'semifinal', 'final', 'completed'

  Tournament({
    String? id,
    required this.name,
    List<Team>? teams,
    List<CricketMatch>? matches,
    List<CricketMatch>? knockoutMatches,
    MatchConfig? defaultConfig,
    this.isComplete = false,
    this.winnerId,
    DateTime? createdAt,
    this.numberOfGroups = 1,
    Map<String, List<String>>? groups,
    this.qualifyPerGroup = 2,
    this.stage = 'group',
  })  : id = id ?? const Uuid().v4(),
        teams = teams ?? [],
        matches = matches ?? [],
        knockoutMatches = knockoutMatches ?? [],
        defaultConfig = defaultConfig ?? MatchConfig(),
        groups = groups ?? {},
        createdAt = createdAt ?? DateTime.now();

  Tournament copyWith({
    String? id,
    String? name,
    List<Team>? teams,
    List<CricketMatch>? matches,
    List<CricketMatch>? knockoutMatches,
    MatchConfig? defaultConfig,
    bool? isComplete,
    String? winnerId,
    DateTime? createdAt,
    int? numberOfGroups,
    Map<String, List<String>>? groups,
    int? qualifyPerGroup,
    String? stage,
  }) {
    return Tournament(
      id: id ?? this.id,
      name: name ?? this.name,
      teams: teams ?? this.teams,
      matches: matches ?? this.matches,
      knockoutMatches: knockoutMatches ?? this.knockoutMatches,
      defaultConfig: defaultConfig ?? this.defaultConfig,
      isComplete: isComplete ?? this.isComplete,
      winnerId: winnerId ?? this.winnerId,
      createdAt: createdAt ?? this.createdAt,
      numberOfGroups: numberOfGroups ?? this.numberOfGroups,
      groups: groups ?? this.groups,
      qualifyPerGroup: qualifyPerGroup ?? this.qualifyPerGroup,
      stage: stage ?? this.stage,
    );
  }

  /// Get the group name for a given team ID.
  String? getGroupForTeam(String teamId) {
    for (final entry in groups.entries) {
      if (entry.value.contains(teamId)) {
        return entry.key;
      }
    }
    return null;
  }

  /// Get all group matches for a given group name.
  List<CricketMatch> getGroupMatches(String groupName) {
    final teamIds = groups[groupName] ?? [];
    return matches.where((m) {
      return teamIds.contains(m.team1.id) && teamIds.contains(m.team2.id);
    }).toList();
  }

  /// Get all matches (group + knockout) combined.
  List<CricketMatch> get allMatches => [...matches, ...knockoutMatches];

  /// Get team by ID.
  Team? getTeamById(String teamId) {
    return teams.cast<Team?>().firstWhere(
      (t) => t?.id == teamId,
      orElse: () => null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'teams': teams.map((t) => t.toMap()).toList(),
      'matches': matches.map((m) => m.toMap()).toList(),
      'knockoutMatches': knockoutMatches.map((m) => m.toMap()).toList(),
      'defaultConfig': defaultConfig.toMap(),
      'isComplete': isComplete ? 1 : 0,
      'winnerId': winnerId,
      'createdAt': createdAt.toIso8601String(),
      'numberOfGroups': numberOfGroups,
      'groups': json.encode(groups),
      'qualifyPerGroup': qualifyPerGroup,
      'stage': stage,
    };
  }

  factory Tournament.fromMap(Map<String, dynamic> map) {
    // Parse groups
    Map<String, List<String>> parsedGroups = {};
    if (map['groups'] != null) {
      if (map['groups'] is String) {
        final decoded = json.decode(map['groups'] as String);
        if (decoded is Map) {
          parsedGroups = decoded.map((k, v) =>
              MapEntry(k as String, (v as List).cast<String>()));
        }
      } else if (map['groups'] is Map) {
        parsedGroups = (map['groups'] as Map).map((k, v) =>
            MapEntry(k as String, (v as List).cast<String>()));
      }
    }

    return Tournament(
      id: map['id'] as String,
      name: map['name'] as String,
      teams: (map['teams'] as List<dynamic>?)
              ?.map((t) => Team.fromMap(t as Map<String, dynamic>))
              .toList() ??
          [],
      matches: (map['matches'] as List<dynamic>?)
              ?.map((m) => CricketMatch.fromMap(m as Map<String, dynamic>))
              .toList() ??
          [],
      knockoutMatches: (map['knockoutMatches'] as List<dynamic>?)
              ?.map((m) => CricketMatch.fromMap(m as Map<String, dynamic>))
              .toList() ??
          [],
      defaultConfig: map['defaultConfig'] != null
          ? MatchConfig.fromMap(map['defaultConfig'] as Map<String, dynamic>)
          : MatchConfig(),
      isComplete: (map['isComplete'] as int? ?? 0) == 1,
      winnerId: map['winnerId'] as String?,
      createdAt: map['createdAt'] != null
          ? DateTime.parse(map['createdAt'] as String)
          : DateTime.now(),
      numberOfGroups: map['numberOfGroups'] as int? ?? 1,
      groups: parsedGroups,
      qualifyPerGroup: map['qualifyPerGroup'] as int? ?? 2,
      stage: map['stage'] as String? ?? 'group',
    );
  }

  String toJson() => json.encode(toMap());

  factory Tournament.fromJson(String source) =>
      Tournament.fromMap(json.decode(source) as Map<String, dynamic>);

  @override
  String toString() =>
      'Tournament(id: $id, name: $name, teams: ${teams.length}, matches: ${matches.length}, stage: $stage)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Tournament && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
