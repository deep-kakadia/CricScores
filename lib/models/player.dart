import 'dart:convert';
import 'package:uuid/uuid.dart';

enum PlayerStatus { yetToBat, batting, out, retiredHurt, injured, substitute }

class Player {
  final String id;
  String name;
  String? teamId;
  PlayerStatus status;

  // Batting stats for current innings
  int runsScored;
  int ballsFaced;
  int fours;
  int sixes;
  bool isOnStrike;

  // Bowling stats for current innings
  double oversBowled; // e.g. 3.4 means 3 overs 4 balls
  int runsConceded;
  int wicketsTaken;
  int maidens;
  int widesBowled;
  int noBallsBowled;

  // Career stats (all time)
  int totalMatches;
  int totalRunsScored;
  int totalBallsFaced;
  int totalFours;
  int totalSixes;
  int totalWicketsTaken;
  int totalOversBowled; // in balls
  int totalRunsConceded;
  int totalCatches;
  int totalRunOuts;
  int highestScore;
  int bestBowlingWickets;
  int bestBowlingRuns;
  int fifties;
  int hundreds;

  Player({
    String? id,
    required this.name,
    this.teamId,
    this.status = PlayerStatus.yetToBat,
    this.runsScored = 0,
    this.ballsFaced = 0,
    this.fours = 0,
    this.sixes = 0,
    this.isOnStrike = false,
    this.oversBowled = 0.0,
    this.runsConceded = 0,
    this.wicketsTaken = 0,
    this.maidens = 0,
    this.widesBowled = 0,
    this.noBallsBowled = 0,
    this.totalMatches = 0,
    this.totalRunsScored = 0,
    this.totalBallsFaced = 0,
    this.totalFours = 0,
    this.totalSixes = 0,
    this.totalWicketsTaken = 0,
    this.totalOversBowled = 0,
    this.totalRunsConceded = 0,
    this.totalCatches = 0,
    this.totalRunOuts = 0,
    this.highestScore = 0,
    this.bestBowlingWickets = 0,
    this.bestBowlingRuns = 0,
    this.fifties = 0,
    this.hundreds = 0,
  }) : id = id ?? const Uuid().v4();

  Player copyWith({
    String? id,
    String? name,
    String? teamId,
    PlayerStatus? status,
    int? runsScored,
    int? ballsFaced,
    int? fours,
    int? sixes,
    bool? isOnStrike,
    double? oversBowled,
    int? runsConceded,
    int? wicketsTaken,
    int? maidens,
    int? widesBowled,
    int? noBallsBowled,
    int? totalMatches,
    int? totalRunsScored,
    int? totalBallsFaced,
    int? totalFours,
    int? totalSixes,
    int? totalWicketsTaken,
    int? totalOversBowled,
    int? totalRunsConceded,
    int? totalCatches,
    int? totalRunOuts,
    int? highestScore,
    int? bestBowlingWickets,
    int? bestBowlingRuns,
    int? fifties,
    int? hundreds,
  }) {
    return Player(
      id: id ?? this.id,
      name: name ?? this.name,
      teamId: teamId ?? this.teamId,
      status: status ?? this.status,
      runsScored: runsScored ?? this.runsScored,
      ballsFaced: ballsFaced ?? this.ballsFaced,
      fours: fours ?? this.fours,
      sixes: sixes ?? this.sixes,
      isOnStrike: isOnStrike ?? this.isOnStrike,
      oversBowled: oversBowled ?? this.oversBowled,
      runsConceded: runsConceded ?? this.runsConceded,
      wicketsTaken: wicketsTaken ?? this.wicketsTaken,
      maidens: maidens ?? this.maidens,
      widesBowled: widesBowled ?? this.widesBowled,
      noBallsBowled: noBallsBowled ?? this.noBallsBowled,
      totalMatches: totalMatches ?? this.totalMatches,
      totalRunsScored: totalRunsScored ?? this.totalRunsScored,
      totalBallsFaced: totalBallsFaced ?? this.totalBallsFaced,
      totalFours: totalFours ?? this.totalFours,
      totalSixes: totalSixes ?? this.totalSixes,
      totalWicketsTaken: totalWicketsTaken ?? this.totalWicketsTaken,
      totalOversBowled: totalOversBowled ?? this.totalOversBowled,
      totalRunsConceded: totalRunsConceded ?? this.totalRunsConceded,
      totalCatches: totalCatches ?? this.totalCatches,
      totalRunOuts: totalRunOuts ?? this.totalRunOuts,
      highestScore: highestScore ?? this.highestScore,
      bestBowlingWickets: bestBowlingWickets ?? this.bestBowlingWickets,
      bestBowlingRuns: bestBowlingRuns ?? this.bestBowlingRuns,
      fifties: fifties ?? this.fifties,
      hundreds: hundreds ?? this.hundreds,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'teamId': teamId,
      'status': status.index,
      'runsScored': runsScored,
      'ballsFaced': ballsFaced,
      'fours': fours,
      'sixes': sixes,
      'isOnStrike': isOnStrike ? 1 : 0,
      'oversBowled': oversBowled,
      'runsConceded': runsConceded,
      'wicketsTaken': wicketsTaken,
      'maidens': maidens,
      'widesBowled': widesBowled,
      'noBallsBowled': noBallsBowled,
      'totalMatches': totalMatches,
      'totalRunsScored': totalRunsScored,
      'totalBallsFaced': totalBallsFaced,
      'totalFours': totalFours,
      'totalSixes': totalSixes,
      'totalWicketsTaken': totalWicketsTaken,
      'totalOversBowled': totalOversBowled,
      'totalRunsConceded': totalRunsConceded,
      'totalCatches': totalCatches,
      'totalRunOuts': totalRunOuts,
      'highestScore': highestScore,
      'bestBowlingWickets': bestBowlingWickets,
      'bestBowlingRuns': bestBowlingRuns,
      'fifties': fifties,
      'hundreds': hundreds,
    };
  }

  factory Player.fromMap(Map<String, dynamic> map) {
    return Player(
      id: map['id'] as String,
      name: map['name'] as String,
      teamId: map['teamId'] as String?,
      status: PlayerStatus.values[map['status'] as int],
      runsScored: map['runsScored'] as int? ?? 0,
      ballsFaced: map['ballsFaced'] as int? ?? 0,
      fours: map['fours'] as int? ?? 0,
      sixes: map['sixes'] as int? ?? 0,
      isOnStrike: (map['isOnStrike'] as int? ?? 0) == 1,
      oversBowled: (map['oversBowled'] as num?)?.toDouble() ?? 0.0,
      runsConceded: map['runsConceded'] as int? ?? 0,
      wicketsTaken: map['wicketsTaken'] as int? ?? 0,
      maidens: map['maidens'] as int? ?? 0,
      widesBowled: map['widesBowled'] as int? ?? 0,
      noBallsBowled: map['noBallsBowled'] as int? ?? 0,
      totalMatches: map['totalMatches'] as int? ?? 0,
      totalRunsScored: map['totalRunsScored'] as int? ?? 0,
      totalBallsFaced: map['totalBallsFaced'] as int? ?? 0,
      totalFours: map['totalFours'] as int? ?? 0,
      totalSixes: map['totalSixes'] as int? ?? 0,
      totalWicketsTaken: map['totalWicketsTaken'] as int? ?? 0,
      totalOversBowled: map['totalOversBowled'] as int? ?? 0,
      totalRunsConceded: map['totalRunsConceded'] as int? ?? 0,
      totalCatches: map['totalCatches'] as int? ?? 0,
      totalRunOuts: map['totalRunOuts'] as int? ?? 0,
      highestScore: map['highestScore'] as int? ?? 0,
      bestBowlingWickets: map['bestBowlingWickets'] as int? ?? 0,
      bestBowlingRuns: map['bestBowlingRuns'] as int? ?? 0,
      fifties: map['fifties'] as int? ?? 0,
      hundreds: map['hundreds'] as int? ?? 0,
    );
  }

  String toJson() => json.encode(toMap());

  factory Player.fromJson(String source) =>
      Player.fromMap(json.decode(source) as Map<String, dynamic>);

  @override
  String toString() => 'Player(id: $id, name: $name, status: $status)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Player && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
