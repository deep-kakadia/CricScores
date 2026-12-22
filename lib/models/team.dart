import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'player.dart';

class Team {
  final String id;
  String name;
  List<Player> squad; // 11-18 players
  List<Player> playingXI;
  Player? twelfthMan;
  List<Player>? bench;

  // Tournament stats
  int matchesPlayed;
  int wins;
  int losses;
  int ties;
  int noResults;
  int points;
  double nrr;
  int totalRunsScored;
  int totalOversFaced; // in balls
  int totalRunsConceded;
  int totalOversBowled; // in balls

  Team({
    String? id,
    required this.name,
    List<Player>? squad,
    List<Player>? playingXI,
    this.twelfthMan,
    this.bench,
    this.matchesPlayed = 0,
    this.wins = 0,
    this.losses = 0,
    this.ties = 0,
    this.noResults = 0,
    this.points = 0,
    this.nrr = 0.0,
    this.totalRunsScored = 0,
    this.totalOversFaced = 0,
    this.totalRunsConceded = 0,
    this.totalOversBowled = 0,
  })  : id = id ?? const Uuid().v4(),
        squad = squad ?? [],
        playingXI = playingXI ?? [];

  Team copyWith({
    String? id,
    String? name,
    List<Player>? squad,
    List<Player>? playingXI,
    Player? twelfthMan,
    List<Player>? bench,
    int? matchesPlayed,
    int? wins,
    int? losses,
    int? ties,
    int? noResults,
    int? points,
    double? nrr,
    int? totalRunsScored,
    int? totalOversFaced,
    int? totalRunsConceded,
    int? totalOversBowled,
  }) {
    return Team(
      id: id ?? this.id,
      name: name ?? this.name,
      squad: squad ?? this.squad,
      playingXI: playingXI ?? this.playingXI,
      twelfthMan: twelfthMan ?? this.twelfthMan,
      bench: bench ?? this.bench,
      matchesPlayed: matchesPlayed ?? this.matchesPlayed,
      wins: wins ?? this.wins,
      losses: losses ?? this.losses,
      ties: ties ?? this.ties,
      noResults: noResults ?? this.noResults,
      points: points ?? this.points,
      nrr: nrr ?? this.nrr,
      totalRunsScored: totalRunsScored ?? this.totalRunsScored,
      totalOversFaced: totalOversFaced ?? this.totalOversFaced,
      totalRunsConceded: totalRunsConceded ?? this.totalRunsConceded,
      totalOversBowled: totalOversBowled ?? this.totalOversBowled,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'squad': squad.map((p) => p.toMap()).toList(),
      'playingXI': playingXI.map((p) => p.toMap()).toList(),
      'twelfthMan': twelfthMan?.toMap(),
      'bench': bench?.map((p) => p.toMap()).toList(),
      'matchesPlayed': matchesPlayed,
      'wins': wins,
      'losses': losses,
      'ties': ties,
      'noResults': noResults,
      'points': points,
      'nrr': nrr,
      'totalRunsScored': totalRunsScored,
      'totalOversFaced': totalOversFaced,
      'totalRunsConceded': totalRunsConceded,
      'totalOversBowled': totalOversBowled,
    };
  }

  factory Team.fromMap(Map<String, dynamic> map) {
    return Team(
      id: map['id'] as String,
      name: map['name'] as String,
      squad: (map['squad'] as List<dynamic>?)
              ?.map((p) => Player.fromMap(p as Map<String, dynamic>))
              .toList() ??
          [],
      playingXI: (map['playingXI'] as List<dynamic>?)
              ?.map((p) => Player.fromMap(p as Map<String, dynamic>))
              .toList() ??
          [],
      twelfthMan: map['twelfthMan'] != null
          ? Player.fromMap(map['twelfthMan'] as Map<String, dynamic>)
          : null,
      bench: (map['bench'] as List<dynamic>?)
          ?.map((p) => Player.fromMap(p as Map<String, dynamic>))
          .toList(),
      matchesPlayed: map['matchesPlayed'] as int? ?? 0,
      wins: map['wins'] as int? ?? 0,
      losses: map['losses'] as int? ?? 0,
      ties: map['ties'] as int? ?? 0,
      noResults: map['noResults'] as int? ?? 0,
      points: map['points'] as int? ?? 0,
      nrr: (map['nrr'] as num?)?.toDouble() ?? 0.0,
      totalRunsScored: map['totalRunsScored'] as int? ?? 0,
      totalOversFaced: map['totalOversFaced'] as int? ?? 0,
      totalRunsConceded: map['totalRunsConceded'] as int? ?? 0,
      totalOversBowled: map['totalOversBowled'] as int? ?? 0,
    );
  }

  String toJson() => json.encode(toMap());

  factory Team.fromJson(String source) =>
      Team.fromMap(json.decode(source) as Map<String, dynamic>);

  @override
  String toString() =>
      'Team(id: $id, name: $name, squad: ${squad.length} players)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Team && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
