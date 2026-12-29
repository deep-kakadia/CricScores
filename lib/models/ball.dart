import 'dart:convert';
import 'package:uuid/uuid.dart';

enum WicketType {
  bowled,
  caught,
  runOut,
  lbw,
  stumped,
  hitWicket,
  retiredHurt,
  retiredOut,
}

class Ball {
  final String id;
  String matchId;
  int innings; // 1 or 2
  int overNumber;
  int ballNumber;
  String batsmanId;
  String nonStrikerId;
  String bowlerId;
  int runsScored; // actual runs added to score (after multipliers)
  int baseRuns; // raw runs before multipliers (0,1,2,3,4,6)
  bool isWide;
  bool isNoBall;
  bool isLegBye;
  bool isBye;
  bool isWicket;
  WicketType? wicketType;
  String? outBatsmanId;
  String? caughtById;
  String? runOutById;
  String? newBatsmanId;
  bool isPowerOver;
  bool isHitBox;
  bool isFreeHit;
  /// 0 = regular match. 1 = first super over, 2 = second, and so on.
  /// Keeps super-over deliveries from colliding with the regular innings they
  /// share innings numbers with.
  int superOverNumber;
  String? shotZone;
  String? commentary;
  DateTime timestamp;

  Ball({
    String? id,
    required this.matchId,
    required this.innings,
    required this.overNumber,
    required this.ballNumber,
    required this.batsmanId,
    this.nonStrikerId = '',
    required this.bowlerId,
    this.runsScored = 0,
    this.baseRuns = 0,
    this.isWide = false,
    this.isNoBall = false,
    this.isLegBye = false,
    this.isBye = false,
    this.isWicket = false,
    this.wicketType,
    this.outBatsmanId,
    this.caughtById,
    this.runOutById,
    this.newBatsmanId,
    this.isPowerOver = false,
    this.isHitBox = false,
    this.isFreeHit = false,
    this.superOverNumber = 0,
    this.shotZone,
    this.commentary,
    DateTime? timestamp,
  })  : id = id ?? const Uuid().v4(),
        timestamp = timestamp ?? DateTime.now();

  // ---------------------------------------------------------------------------
  // Who gets credited with what. Every scorecard, chart and career total reads
  // these, so the rules live in one place.
  // ---------------------------------------------------------------------------

  /// Counts towards the six balls of an over.
  bool get isLegal => !isWide && !isNoBall;

  bool get _isByeOfAnyKind => isBye || isLegBye;

  /// A batter faces everything except a wide. A no-ball does count as faced.
  bool get isFaced => !isWide;

  /// The one-run penalty for a no-ball. Zero when extras are switched off.
  int get noBallPenalty => isNoBall && runsScored > 0 ? 1 : 0;

  /// Runs credited to the batter.
  int get batterRuns =>
      isWide || _isByeOfAnyKind ? 0 : runsScored - noBallPenalty;

  bool get isFour => batterRuns > 0 && baseRuns == 4;
  bool get isSix => batterRuns > 0 && baseRuns == 6;

  /// Runs charged to the bowler: everything except byes and leg byes.
  int get bowlerRuns => _isByeOfAnyKind ? noBallPenalty : runsScored;

  int get wideRuns => isWide ? runsScored : 0;
  int get byeRuns => isBye ? runsScored - noBallPenalty : 0;
  int get legByeRuns => isLegBye ? runsScored - noBallPenalty : 0;
  int get extraRuns => runsScored - batterRuns;

  /// Run outs and retirements are not credited to the bowler.
  bool get isBowlerWicket =>
      isWicket &&
      wicketType != WicketType.runOut &&
      wicketType != WicketType.retiredHurt &&
      wicketType != WicketType.retiredOut;

  /// Whoever was dismissed on this ball, if anyone.
  String? get dismissedId => isWicket ? (outBatsmanId ?? batsmanId) : null;

  /// The same delivery with no dismissal on it.
  Ball withoutWicket() {
    final map = toMap()
      ..addAll({
        'isWicket': 0,
        'wicketType': null,
        'outBatsmanId': null,
        'caughtById': null,
        'runOutById': null,
        'newBatsmanId': null,
      });
    return Ball.fromMap(map);
  }

  Ball copyWith({
    String? id,
    String? matchId,
    int? innings,
    int? overNumber,
    int? ballNumber,
    String? batsmanId,
    String? nonStrikerId,
    String? bowlerId,
    int? runsScored,
    int? baseRuns,
    bool? isWide,
    bool? isNoBall,
    bool? isLegBye,
    bool? isBye,
    bool? isWicket,
    WicketType? wicketType,
    String? outBatsmanId,
    String? caughtById,
    String? runOutById,
    String? newBatsmanId,
    bool? isPowerOver,
    bool? isHitBox,
    bool? isFreeHit,
    int? superOverNumber,
    String? shotZone,
    String? commentary,
    DateTime? timestamp,
  }) {
    return Ball(
      id: id ?? this.id,
      matchId: matchId ?? this.matchId,
      innings: innings ?? this.innings,
      overNumber: overNumber ?? this.overNumber,
      ballNumber: ballNumber ?? this.ballNumber,
      batsmanId: batsmanId ?? this.batsmanId,
      nonStrikerId: nonStrikerId ?? this.nonStrikerId,
      bowlerId: bowlerId ?? this.bowlerId,
      runsScored: runsScored ?? this.runsScored,
      baseRuns: baseRuns ?? this.baseRuns,
      isWide: isWide ?? this.isWide,
      isNoBall: isNoBall ?? this.isNoBall,
      isLegBye: isLegBye ?? this.isLegBye,
      isBye: isBye ?? this.isBye,
      isWicket: isWicket ?? this.isWicket,
      wicketType: wicketType ?? this.wicketType,
      outBatsmanId: outBatsmanId ?? this.outBatsmanId,
      caughtById: caughtById ?? this.caughtById,
      runOutById: runOutById ?? this.runOutById,
      newBatsmanId: newBatsmanId ?? this.newBatsmanId,
      isPowerOver: isPowerOver ?? this.isPowerOver,
      isHitBox: isHitBox ?? this.isHitBox,
      isFreeHit: isFreeHit ?? this.isFreeHit,
      superOverNumber: superOverNumber ?? this.superOverNumber,
      shotZone: shotZone ?? this.shotZone,
      commentary: commentary ?? this.commentary,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'matchId': matchId,
      'innings': innings,
      'overNumber': overNumber,
      'ballNumber': ballNumber,
      'batsmanId': batsmanId,
      'nonStrikerId': nonStrikerId,
      'bowlerId': bowlerId,
      'runsScored': runsScored,
      'baseRuns': baseRuns,
      'isWide': isWide ? 1 : 0,
      'isNoBall': isNoBall ? 1 : 0,
      'isLegBye': isLegBye ? 1 : 0,
      'isBye': isBye ? 1 : 0,
      'isWicket': isWicket ? 1 : 0,
      'wicketType': wicketType?.index,
      'outBatsmanId': outBatsmanId,
      'caughtById': caughtById,
      'runOutById': runOutById,
      'newBatsmanId': newBatsmanId,
      'isPowerOver': isPowerOver ? 1 : 0,
      'isHitBox': isHitBox ? 1 : 0,
      'isFreeHit': isFreeHit ? 1 : 0,
      'superOverNumber': superOverNumber,
      'shotZone': shotZone,
      'commentary': commentary,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory Ball.fromMap(Map<String, dynamic> map) {
    return Ball(
      id: map['id'] as String,
      matchId: map['matchId'] as String,
      innings: map['innings'] as int,
      overNumber: map['overNumber'] as int,
      ballNumber: map['ballNumber'] as int,
      batsmanId: map['batsmanId'] as String,
      nonStrikerId: map['nonStrikerId'] as String? ?? '',
      bowlerId: map['bowlerId'] as String,
      runsScored: map['runsScored'] as int? ?? 0,
      baseRuns: map['baseRuns'] as int? ?? 0,
      isWide: (map['isWide'] as int? ?? 0) == 1,
      isNoBall: (map['isNoBall'] as int? ?? 0) == 1,
      isLegBye: (map['isLegBye'] as int? ?? 0) == 1,
      isBye: (map['isBye'] as int? ?? 0) == 1,
      isWicket: (map['isWicket'] as int? ?? 0) == 1,
      wicketType: map['wicketType'] != null
          ? WicketType.values[map['wicketType'] as int]
          : null,
      outBatsmanId: map['outBatsmanId'] as String?,
      caughtById: map['caughtById'] as String?,
      runOutById: map['runOutById'] as String?,
      newBatsmanId: map['newBatsmanId'] as String?,
      isPowerOver: (map['isPowerOver'] as int? ?? 0) == 1,
      isHitBox: (map['isHitBox'] as int? ?? 0) == 1,
      isFreeHit: (map['isFreeHit'] as int? ?? 0) == 1,
      superOverNumber: map['superOverNumber'] as int? ?? 0,
      shotZone: map['shotZone'] as String?,
      commentary: map['commentary'] as String?,
      timestamp: DateTime.parse(map['timestamp'] as String),
    );
  }

  String toJson() => json.encode(toMap());

  factory Ball.fromJson(String source) =>
      Ball.fromMap(json.decode(source) as Map<String, dynamic>);

  @override
  String toString() =>
      'Ball(id: $id, over: $overNumber.$ballNumber, runs: $runsScored)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Ball && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
