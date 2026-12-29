import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'ball.dart';
import 'team.dart';

enum GroundType { normal, turf }
enum MatchType { tournament, random }
enum InningsStatus { notStarted, inProgress, completed }

class MatchConfig {
  int totalOvers;
  int playersPerTeam; // any number (e.g. 5, 7, 9, 10, 11, 12, 15...)
  GroundType groundType;
  bool extrasEnabled; // wide, no ball, leg bye, bye
  bool hitBoxEnabled; // turf only
  bool powerOverEnabled; // turf only
  int powerOverCount; // 1 or 2
  bool bowlerLimitEnabled;
  int maxOversPerBowler;
  bool lastManStandingEnabled;
  bool superOverEnabled;

  MatchConfig({
    this.totalOvers = 20,
    this.playersPerTeam = 11,
    this.groundType = GroundType.normal,
    this.extrasEnabled = true,
    this.hitBoxEnabled = false,
    this.powerOverEnabled = false,
    this.powerOverCount = 1,
    this.bowlerLimitEnabled = true,
    this.maxOversPerBowler = 4,
    this.lastManStandingEnabled = false,
    this.superOverEnabled = true,
  });

  MatchConfig copyWith({
    int? totalOvers,
    int? playersPerTeam,
    GroundType? groundType,
    bool? extrasEnabled,
    bool? hitBoxEnabled,
    bool? powerOverEnabled,
    int? powerOverCount,
    bool? bowlerLimitEnabled,
    int? maxOversPerBowler,
    bool? lastManStandingEnabled,
    bool? superOverEnabled,
  }) {
    return MatchConfig(
      totalOvers: totalOvers ?? this.totalOvers,
      playersPerTeam: playersPerTeam ?? this.playersPerTeam,
      groundType: groundType ?? this.groundType,
      extrasEnabled: extrasEnabled ?? this.extrasEnabled,
      hitBoxEnabled: hitBoxEnabled ?? this.hitBoxEnabled,
      powerOverEnabled: powerOverEnabled ?? this.powerOverEnabled,
      powerOverCount: powerOverCount ?? this.powerOverCount,
      bowlerLimitEnabled: bowlerLimitEnabled ?? this.bowlerLimitEnabled,
      maxOversPerBowler: maxOversPerBowler ?? this.maxOversPerBowler,
      lastManStandingEnabled:
          lastManStandingEnabled ?? this.lastManStandingEnabled,
      superOverEnabled: superOverEnabled ?? this.superOverEnabled,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'totalOvers': totalOvers,
      'playersPerTeam': playersPerTeam,
      'groundType': groundType.index,
      'extrasEnabled': extrasEnabled ? 1 : 0,
      'hitBoxEnabled': hitBoxEnabled ? 1 : 0,
      'powerOverEnabled': powerOverEnabled ? 1 : 0,
      'powerOverCount': powerOverCount,
      'bowlerLimitEnabled': bowlerLimitEnabled ? 1 : 0,
      'maxOversPerBowler': maxOversPerBowler,
      'lastManStandingEnabled': lastManStandingEnabled ? 1 : 0,
      'superOverEnabled': superOverEnabled ? 1 : 0,
    };
  }

  factory MatchConfig.fromMap(Map<String, dynamic> map) {
    return MatchConfig(
      totalOvers: map['totalOvers'] as int? ?? 20,
      playersPerTeam: map['playersPerTeam'] as int? ?? 11,
      groundType: GroundType.values[map['groundType'] as int? ?? 0],
      extrasEnabled: (map['extrasEnabled'] as int? ?? 1) == 1,
      hitBoxEnabled: (map['hitBoxEnabled'] as int? ?? 0) == 1,
      powerOverEnabled: (map['powerOverEnabled'] as int? ?? 0) == 1,
      powerOverCount: map['powerOverCount'] as int? ?? 1,
      bowlerLimitEnabled: (map['bowlerLimitEnabled'] as int? ?? 1) == 1,
      maxOversPerBowler: map['maxOversPerBowler'] as int? ?? 4,
      lastManStandingEnabled:
          (map['lastManStandingEnabled'] as int? ?? 0) == 1,
      superOverEnabled: (map['superOverEnabled'] as int? ?? 1) == 1,
    );
  }

  String toJson() => json.encode(toMap());

  factory MatchConfig.fromJson(String source) =>
      MatchConfig.fromMap(json.decode(source) as Map<String, dynamic>);
}

class CricketMatch {
  final String id;
  String? tournamentId;
  MatchType matchType;
  MatchConfig config;
  Team team1;
  Team team2;
  String? tossWonByTeamId;
  String? tossDecision; // "bat" or "bowl"
  Team? battingTeam;
  Team? bowlingTeam;

  /// The team that batted in the FIRST innings. Fixed for the life of the
  /// match.
  ///
  /// [battingTeam] means "the side batting right now" and is swapped when the
  /// second innings starts, so it must never be used to work out who batted
  /// first — doing so reverses every result string and inverts tournament NRR.
  String? battedFirstTeamId;

  /// Eight-character code another device types to watch this match live.
  ///
  /// Generated when the match (or a tournament fixture) is created, so it is
  /// ready to share before a ball is bowled. See [JoinKey] for the format.
  String? joinKey;

  /// True when the match was abandoned without a result — rain, bad light, a
  /// ground becoming unplayable. Distinct from a tie: a no-result awards one
  /// point to each side in a tournament and is excluded from NRR entirely.
  bool isNoResult;
  int currentInnings; // 1 or 2
  InningsStatus innings1Status;
  InningsStatus innings2Status;

  // Innings 1 score
  int innings1Runs;
  int innings1Wickets;
  int innings1Overs; // in balls count
  List<Ball> innings1Balls;

  // Innings 2 score
  int innings2Runs;
  int innings2Wickets;
  int innings2Overs; // in balls count
  List<Ball> innings2Balls;

  // Current state
  String? currentBatsmanStrikeId;
  String? currentBatsmanNonStrikeId;
  String? currentBowlerId;
  int currentOverBalls; // balls in current over (legal balls)
  bool isMatchComplete;
  String? winnerTeamId;
  String? result; // "Team A won by 5 runs" etc
  DateTime createdAt;

  // Power over tracking
  List<int> team1PowerOversUsed;
  List<int> team2PowerOversUsed;
  bool currentOverIsPowerOver;

  // Super over
  bool isSuperOver;
  int superOverCount;

  /// True once this match's figures have been folded into the players' career
  /// totals. Persisted so that completing a match, undoing and completing it
  /// again cannot count a career twice — including across an app restart.
  bool careerStatsApplied;
  // Saved regular-match data (preserved when super over starts)
  List<Ball> regularInnings1Balls;
  List<Ball> regularInnings2Balls;
  int regularInnings1Runs;
  int regularInnings1Wickets;
  int regularInnings1Overs;
  int regularInnings2Runs;
  int regularInnings2Wickets;
  int regularInnings2Overs;

  CricketMatch({
    String? id,
    this.tournamentId,
    this.matchType = MatchType.random,
    MatchConfig? config,
    required this.team1,
    required this.team2,
    this.tossWonByTeamId,
    this.tossDecision,
    this.battingTeam,
    this.bowlingTeam,
    this.battedFirstTeamId,
    this.joinKey,
    this.isNoResult = false,
    this.currentInnings = 1,
    this.innings1Status = InningsStatus.notStarted,
    this.innings2Status = InningsStatus.notStarted,
    this.innings1Runs = 0,
    this.innings1Wickets = 0,
    this.innings1Overs = 0,
    List<Ball>? innings1Balls,
    this.innings2Runs = 0,
    this.innings2Wickets = 0,
    this.innings2Overs = 0,
    List<Ball>? innings2Balls,
    this.currentBatsmanStrikeId,
    this.currentBatsmanNonStrikeId,
    this.currentBowlerId,
    this.currentOverBalls = 0,
    this.isMatchComplete = false,
    this.winnerTeamId,
    this.result,
    DateTime? createdAt,
    List<int>? team1PowerOversUsed,
    List<int>? team2PowerOversUsed,
    this.currentOverIsPowerOver = false,
    this.isSuperOver = false,
    this.superOverCount = 0,
    this.careerStatsApplied = false,
    List<Ball>? regularInnings1Balls,
    List<Ball>? regularInnings2Balls,
    this.regularInnings1Runs = 0,
    this.regularInnings1Wickets = 0,
    this.regularInnings1Overs = 0,
    this.regularInnings2Runs = 0,
    this.regularInnings2Wickets = 0,
    this.regularInnings2Overs = 0,
  })  : id = id ?? const Uuid().v4(),
        config = config ?? MatchConfig(),
        innings1Balls = innings1Balls ?? [],
        innings2Balls = innings2Balls ?? [],
        createdAt = createdAt ?? DateTime.now(),
        team1PowerOversUsed = team1PowerOversUsed ?? [],
        team2PowerOversUsed = team2PowerOversUsed ?? [],
        regularInnings1Balls = regularInnings1Balls ?? [],
        regularInnings2Balls = regularInnings2Balls ?? [];

  CricketMatch copyWith({
    String? id,
    String? tournamentId,
    MatchType? matchType,
    MatchConfig? config,
    Team? team1,
    Team? team2,
    String? tossWonByTeamId,
    String? tossDecision,
    Team? battingTeam,
    Team? bowlingTeam,
    String? battedFirstTeamId,
    String? joinKey,
    bool? isNoResult,
    int? currentInnings,
    InningsStatus? innings1Status,
    InningsStatus? innings2Status,
    int? innings1Runs,
    int? innings1Wickets,
    int? innings1Overs,
    List<Ball>? innings1Balls,
    int? innings2Runs,
    int? innings2Wickets,
    int? innings2Overs,
    List<Ball>? innings2Balls,
    String? currentBatsmanStrikeId,
    String? currentBatsmanNonStrikeId,
    String? currentBowlerId,
    int? currentOverBalls,
    bool? isMatchComplete,
    String? winnerTeamId,
    String? result,
    DateTime? createdAt,
    List<int>? team1PowerOversUsed,
    List<int>? team2PowerOversUsed,
    bool? currentOverIsPowerOver,
    bool? isSuperOver,
    int? superOverCount,
    bool? careerStatsApplied,
    List<Ball>? regularInnings1Balls,
    List<Ball>? regularInnings2Balls,
    int? regularInnings1Runs,
    int? regularInnings1Wickets,
    int? regularInnings1Overs,
    int? regularInnings2Runs,
    int? regularInnings2Wickets,
    int? regularInnings2Overs,
  }) {
    return CricketMatch(
      id: id ?? this.id,
      tournamentId: tournamentId ?? this.tournamentId,
      matchType: matchType ?? this.matchType,
      config: config ?? this.config,
      team1: team1 ?? this.team1,
      team2: team2 ?? this.team2,
      tossWonByTeamId: tossWonByTeamId ?? this.tossWonByTeamId,
      tossDecision: tossDecision ?? this.tossDecision,
      battingTeam: battingTeam ?? this.battingTeam,
      bowlingTeam: bowlingTeam ?? this.bowlingTeam,
      battedFirstTeamId: battedFirstTeamId ?? this.battedFirstTeamId,
      joinKey: joinKey ?? this.joinKey,
      isNoResult: isNoResult ?? this.isNoResult,
      currentInnings: currentInnings ?? this.currentInnings,
      innings1Status: innings1Status ?? this.innings1Status,
      innings2Status: innings2Status ?? this.innings2Status,
      innings1Runs: innings1Runs ?? this.innings1Runs,
      innings1Wickets: innings1Wickets ?? this.innings1Wickets,
      innings1Overs: innings1Overs ?? this.innings1Overs,
      innings1Balls: innings1Balls ?? this.innings1Balls,
      innings2Runs: innings2Runs ?? this.innings2Runs,
      innings2Wickets: innings2Wickets ?? this.innings2Wickets,
      innings2Overs: innings2Overs ?? this.innings2Overs,
      innings2Balls: innings2Balls ?? this.innings2Balls,
      currentBatsmanStrikeId:
          currentBatsmanStrikeId ?? this.currentBatsmanStrikeId,
      currentBatsmanNonStrikeId:
          currentBatsmanNonStrikeId ?? this.currentBatsmanNonStrikeId,
      currentBowlerId: currentBowlerId ?? this.currentBowlerId,
      currentOverBalls: currentOverBalls ?? this.currentOverBalls,
      isMatchComplete: isMatchComplete ?? this.isMatchComplete,
      winnerTeamId: winnerTeamId ?? this.winnerTeamId,
      result: result ?? this.result,
      createdAt: createdAt ?? this.createdAt,
      team1PowerOversUsed: team1PowerOversUsed ?? this.team1PowerOversUsed,
      team2PowerOversUsed: team2PowerOversUsed ?? this.team2PowerOversUsed,
      currentOverIsPowerOver:
          currentOverIsPowerOver ?? this.currentOverIsPowerOver,
      isSuperOver: isSuperOver ?? this.isSuperOver,
      superOverCount: superOverCount ?? this.superOverCount,
      careerStatsApplied: careerStatsApplied ?? this.careerStatsApplied,
      // These preserve the pre-super-over match. Omitting them here used to
      // silently wipe the regular scorecard on any copyWith during a super over.
      regularInnings1Balls: regularInnings1Balls ?? this.regularInnings1Balls,
      regularInnings2Balls: regularInnings2Balls ?? this.regularInnings2Balls,
      regularInnings1Runs: regularInnings1Runs ?? this.regularInnings1Runs,
      regularInnings1Wickets:
          regularInnings1Wickets ?? this.regularInnings1Wickets,
      regularInnings1Overs: regularInnings1Overs ?? this.regularInnings1Overs,
      regularInnings2Runs: regularInnings2Runs ?? this.regularInnings2Runs,
      regularInnings2Wickets:
          regularInnings2Wickets ?? this.regularInnings2Wickets,
      regularInnings2Overs: regularInnings2Overs ?? this.regularInnings2Overs,
    );
  }

  /// False for a tournament fixture whose toss has not happened yet.
  bool get hasStarted => tossWonByTeamId != null || innings1Balls.isNotEmpty;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'tournamentId': tournamentId,
      'matchType': matchType.index,
      'config': config.toMap(),
      'team1': team1.toMap(),
      'team2': team2.toMap(),
      'tossWonByTeamId': tossWonByTeamId,
      'tossDecision': tossDecision,
      'battingTeamId': battingTeam?.id,
      'bowlingTeamId': bowlingTeam?.id,
      'battedFirstTeamId': battedFirstTeamId,
      'joinKey': joinKey,
      'isNoResult': isNoResult ? 1 : 0,
      'currentInnings': currentInnings,
      'innings1Status': innings1Status.index,
      'innings2Status': innings2Status.index,
      'innings1Runs': innings1Runs,
      'innings1Wickets': innings1Wickets,
      'innings1Overs': innings1Overs,
      'innings1Balls': innings1Balls.map((b) => b.toMap()).toList(),
      'innings2Runs': innings2Runs,
      'innings2Wickets': innings2Wickets,
      'innings2Overs': innings2Overs,
      'innings2Balls': innings2Balls.map((b) => b.toMap()).toList(),
      'currentBatsmanStrikeId': currentBatsmanStrikeId,
      'currentBatsmanNonStrikeId': currentBatsmanNonStrikeId,
      'currentBowlerId': currentBowlerId,
      'currentOverBalls': currentOverBalls,
      'isMatchComplete': isMatchComplete ? 1 : 0,
      'winnerTeamId': winnerTeamId,
      'result': result,
      'createdAt': createdAt.toIso8601String(),
      'team1PowerOversUsed': team1PowerOversUsed,
      'team2PowerOversUsed': team2PowerOversUsed,
      'currentOverIsPowerOver': currentOverIsPowerOver ? 1 : 0,
      'isSuperOver': isSuperOver ? 1 : 0,
      'superOverCount': superOverCount,
      'careerStatsApplied': careerStatsApplied ? 1 : 0,
      'regularInnings1Balls':
          regularInnings1Balls.map((b) => b.toMap()).toList(),
      'regularInnings2Balls':
          regularInnings2Balls.map((b) => b.toMap()).toList(),
      'regularInnings1Runs': regularInnings1Runs,
      'regularInnings1Wickets': regularInnings1Wickets,
      'regularInnings1Overs': regularInnings1Overs,
      'regularInnings2Runs': regularInnings2Runs,
      'regularInnings2Wickets': regularInnings2Wickets,
      'regularInnings2Overs': regularInnings2Overs,
    };
  }

  factory CricketMatch.fromMap(Map<String, dynamic> map) {
    final team1 = Team.fromMap(map['team1'] as Map<String, dynamic>);
    final team2 = Team.fromMap(map['team2'] as Map<String, dynamic>);
    final battingTeamId = map['battingTeamId'] as String?;
    final bowlingTeamId = map['bowlingTeamId'] as String?;

    return CricketMatch(
      id: map['id'] as String,
      tournamentId: map['tournamentId'] as String?,
      matchType: MatchType.values[map['matchType'] as int? ?? 1],
      config: map['config'] != null
          ? MatchConfig.fromMap(map['config'] as Map<String, dynamic>)
          : MatchConfig(),
      team1: team1,
      team2: team2,
      tossWonByTeamId: map['tossWonByTeamId'] as String?,
      tossDecision: map['tossDecision'] as String?,
      battingTeam: battingTeamId == team1.id
          ? team1
          : battingTeamId == team2.id
              ? team2
              : null,
      bowlingTeam: bowlingTeamId == team1.id
          ? team1
          : bowlingTeamId == team2.id
              ? team2
              : null,
      // Matches saved before this field existed fall back to the batting side,
      // which is correct for any match still in its first innings.
      battedFirstTeamId: map['battedFirstTeamId'] as String? ??
          ((map['currentInnings'] as int? ?? 1) == 1 ? battingTeamId : null),
      joinKey: map['joinKey'] as String?,
      isNoResult: (map['isNoResult'] as int? ?? 0) == 1,
      currentInnings: map['currentInnings'] as int? ?? 1,
      innings1Status:
          InningsStatus.values[map['innings1Status'] as int? ?? 0],
      innings2Status:
          InningsStatus.values[map['innings2Status'] as int? ?? 0],
      innings1Runs: map['innings1Runs'] as int? ?? 0,
      innings1Wickets: map['innings1Wickets'] as int? ?? 0,
      innings1Overs: map['innings1Overs'] as int? ?? 0,
      innings1Balls: (map['innings1Balls'] as List<dynamic>?)
              ?.map((b) => Ball.fromMap(b as Map<String, dynamic>))
              .toList() ??
          [],
      innings2Runs: map['innings2Runs'] as int? ?? 0,
      innings2Wickets: map['innings2Wickets'] as int? ?? 0,
      innings2Overs: map['innings2Overs'] as int? ?? 0,
      innings2Balls: (map['innings2Balls'] as List<dynamic>?)
              ?.map((b) => Ball.fromMap(b as Map<String, dynamic>))
              .toList() ??
          [],
      currentBatsmanStrikeId: map['currentBatsmanStrikeId'] as String?,
      currentBatsmanNonStrikeId: map['currentBatsmanNonStrikeId'] as String?,
      currentBowlerId: map['currentBowlerId'] as String?,
      currentOverBalls: map['currentOverBalls'] as int? ?? 0,
      isMatchComplete: (map['isMatchComplete'] as int? ?? 0) == 1,
      winnerTeamId: map['winnerTeamId'] as String?,
      result: map['result'] as String?,
      createdAt: map['createdAt'] != null
          ? DateTime.parse(map['createdAt'] as String)
          : DateTime.now(),
      team1PowerOversUsed:
          (map['team1PowerOversUsed'] as List<dynamic>?)?.cast<int>() ?? [],
      team2PowerOversUsed:
          (map['team2PowerOversUsed'] as List<dynamic>?)?.cast<int>() ?? [],
      currentOverIsPowerOver:
          (map['currentOverIsPowerOver'] as int? ?? 0) == 1,
      isSuperOver: (map['isSuperOver'] as int? ?? 0) == 1,
      superOverCount: map['superOverCount'] as int? ?? 0,
      careerStatsApplied:
          (map['careerStatsApplied'] as int? ?? 0) == 1,
      regularInnings1Balls: (map['regularInnings1Balls'] as List<dynamic>?)
              ?.map((b) => Ball.fromMap(b as Map<String, dynamic>))
              .toList() ??
          [],
      regularInnings2Balls: (map['regularInnings2Balls'] as List<dynamic>?)
              ?.map((b) => Ball.fromMap(b as Map<String, dynamic>))
              .toList() ??
          [],
      regularInnings1Runs: map['regularInnings1Runs'] as int? ?? 0,
      regularInnings1Wickets: map['regularInnings1Wickets'] as int? ?? 0,
      regularInnings1Overs: map['regularInnings1Overs'] as int? ?? 0,
      regularInnings2Runs: map['regularInnings2Runs'] as int? ?? 0,
      regularInnings2Wickets: map['regularInnings2Wickets'] as int? ?? 0,
      regularInnings2Overs: map['regularInnings2Overs'] as int? ?? 0,
    );
  }

  String toJson() => json.encode(toMap());

  factory CricketMatch.fromJson(String source) =>
      CricketMatch.fromMap(json.decode(source) as Map<String, dynamic>);

  @override
  String toString() =>
      'CricketMatch(id: $id, ${team1.name} vs ${team2.name}, innings: $currentInnings)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is CricketMatch && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
