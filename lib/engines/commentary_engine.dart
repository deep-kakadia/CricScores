import 'dart:math';
import '../models/ball.dart';

class CommentaryEngine {
  static final _rng = Random();

  // ---------------------------------------------------------------------------
  // Main entry point -- generate a full commentary string for a delivery.
  // ---------------------------------------------------------------------------
  static String generate({
    required String batsmanName,
    required String bowlerName,
    required int runs,
    required String? shotZone,
    required bool isWide,
    required bool isNoBall,
    required bool isWicket,
    WicketType? wicketType,
    String? caughtByName,
    String? runOutByName,
    String? outBatsmanName,
    bool isFreeHit = false,
    bool isPowerOver = false,
    bool isHitBox = false,
  }) {
    final buf = StringBuffer();

    // --- Free-hit prefix ---
    if (isFreeHit && !isWicket) {
      buf.write('FREE HIT! ');
    }

    // --- Wicket ---
    if (isWicket) {
      buf.write(_wicketCommentary(
        batsmanName: outBatsmanName ?? batsmanName,
        bowlerName: bowlerName,
        wicketType: wicketType,
        caughtByName: caughtByName,
        runOutByName: runOutByName,
        isFreeHit: isFreeHit,
      ));
    }
    // --- Wide ---
    else if (isWide) {
      buf.write(_pick(_wideVariations(bowlerName)));
    }
    // --- No-ball ---
    else if (isNoBall) {
      buf.write(_pick(_noBallVariations(bowlerName, batsmanName, runs)));
    }
    // --- Runs (including dot balls) ---
    else {
      buf.write(_runCommentary(batsmanName, bowlerName, runs, shotZone));
    }

    // --- Power-over suffix ---
    if (isPowerOver) {
      buf.write(' POWER OVER!');
    }

    // --- Hit-box suffix ---
    if (isHitBox) {
      buf.write(' HIT THE BOX! Runs doubled!');
    }

    return buf.toString();
  }

  // ---------------------------------------------------------------------------
  // Zone maps
  // ---------------------------------------------------------------------------

  /// Zones for a normal (circular) ground.
  static const Map<String, String> normalGroundZones = {
    'cover': 'through covers',
    'extraCover': 'through extra cover',
    'midOff': 'past mid-off',
    'longOff': 'over long-off',
    'straight': 'straight down the ground',
    'midOn': 'past mid-on',
    'longOn': 'over long-on',
    'midWicket': 'through mid-wicket',
    'squareLeg': 'past square leg',
    'fineLeg': 'down to fine leg',
    'thirdMan': 'past third man',
    'point': 'through point',
    'gully': 'through gully',
    'slips': 'through the slips',
    'behindWicket': 'behind the wicket',
    'deepMidWicket': 'over deep mid-wicket',
    'deepSquareLeg': 'over deep square leg',
    'deepPoint': 'over deep point',
    'coverSweeper': 'past cover sweeper',
    'sweeper': 'past sweeper',
  };

  /// Zones for a turf (rectangular) ground -- fewer zones.
  static const Map<String, String> turfGroundZones = {
    'straight': 'straight down',
    'offSide': 'on the off side',
    'legSide': 'on the leg side',
    'behindWicket': 'behind the wicket',
    'coverSide': 'through the cover region',
    'midWicketSide': 'through mid-wicket area',
  };

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  static String _pick(List<String> options) {
    return options[_rng.nextInt(options.length)];
  }

  static String _zoneDescription(String? zone) {
    if (zone == null) return '';
    return normalGroundZones[zone] ??
        turfGroundZones[zone] ??
        'into the field';
  }

  // ---- Runs commentary ----

  static String _runCommentary(
    String batsman,
    String bowler,
    int runs,
    String? zone,
  ) {
    final zoneDesc = _zoneDescription(zone);

    if (runs == 0) {
      return _pick(_dotBallVariations(batsman, bowler, zoneDesc));
    } else if (runs == 1) {
      return _pick(_singleVariations(batsman, zoneDesc));
    } else if (runs == 2) {
      return _pick(_twoRunVariations(batsman, zoneDesc));
    } else if (runs == 3) {
      return _pick(_threeRunVariations(batsman, zoneDesc));
    } else if (runs == 4) {
      return _pick(_fourVariations(batsman, zoneDesc));
    } else if (runs == 6) {
      return _pick(_sixVariations(batsman, zoneDesc));
    } else {
      // Unusual run count (5, 7, etc. -- can happen with overthrows).
      return '$batsman picks up $runs runs $zoneDesc. Excellent running!';
    }
  }

  // ---- Dot ball ----
  static List<String> _dotBallVariations(
      String batsman, String bowler, String zone) {
    return [
      '$bowler to $batsman, no run. Solid delivery.',
      'Dot ball! $bowler keeps it tight to $batsman.',
      'Defended by $batsman, no run off $bowler.',
      '$batsman plays and misses. Dot ball from $bowler.',
      'Good length from $bowler, $batsman can\'t score. No run.',
    ];
  }

  // ---- Single ----
  static List<String> _singleVariations(String batsman, String zone) {
    return [
      '$batsman nudges it $zone for a quick single.',
      'Pushed $zone by $batsman, they take a single.',
      '$batsman works it $zone and rotates the strike. One run.',
      'Tapped $zone for one by $batsman.',
      'Single taken! $batsman places it $zone.',
    ];
  }

  // ---- Two runs ----
  static List<String> _twoRunVariations(String batsman, String zone) {
    return [
      '$batsman drives $zone and they come back for two.',
      'Placed $zone by $batsman, good running between the wickets! Two runs.',
      'Two runs! $batsman finds the gap $zone.',
      '$batsman pushes $zone and the batsmen scamper through for a couple.',
      'Nicely played $zone for two by $batsman.',
    ];
  }

  // ---- Three runs ----
  static List<String> _threeRunVariations(String batsman, String zone) {
    return [
      '$batsman drives hard $zone and they run three! Great effort.',
      'Three runs! $batsman finds the boundary rider $zone and they push for the third.',
      'Excellent running! $batsman plays $zone for three.',
      '$batsman cracks it $zone, the fielder chases but they come back for three.',
    ];
  }

  // ---- Four ----
  static List<String> _fourVariations(String batsman, String zone) {
    return [
      'FOUR! $batsman drives beautifully $zone. Races to the boundary!',
      'Boundary! $batsman cracks it $zone for FOUR!',
      'That\'s FOUR! $batsman pierces the gap $zone. Superb shot!',
      'FOUR runs! $batsman sends it racing $zone to the fence.',
      '$batsman leans into the drive $zone and it\'s FOUR! Elegant batting.',
    ];
  }

  // ---- Six ----
  static List<String> _sixVariations(String batsman, String zone) {
    return [
      'SIX! $batsman launches it $zone into the crowd! Massive!',
      'That\'s HUGE! $batsman smashes it $zone for a maximum!',
      'SIX! $batsman clears the ropes $zone with ease! What a strike!',
      'Into the stands! $batsman hammers it $zone for SIX!',
      'MAXIMUM! $batsman goes big $zone and the ball sails over the boundary!',
    ];
  }

  // ---- Wide ----
  static List<String> _wideVariations(String bowler) {
    return [
      'Wide ball called by the umpire. Extra run conceded by $bowler.',
      'That\'s wide! $bowler strays down the leg side. One extra.',
      'Wide! $bowler misses the channel. A run added to the total.',
      'Called wide by the umpire. $bowler needs to tighten up.',
      'Too wide outside off, the umpire signals wide. Extra run.',
    ];
  }

  // ---- No ball ----
  static List<String> _noBallVariations(
      String bowler, String batsman, int runs) {
    final runsText = runs > 0 ? ' $batsman scores $runs off it as well!' : '';
    return [
      'No ball from $bowler! Free hit coming up.$runsText',
      'The umpire calls no ball! $bowler has overstepped.$runsText',
      'No ball! $bowler bowled a front-foot no ball. Free hit next.$runsText',
      'That\'s a no ball from $bowler! One run penalty plus a free hit.$runsText',
    ];
  }

  // ---- Wicket ----
  static String _wicketCommentary({
    required String batsmanName,
    required String bowlerName,
    WicketType? wicketType,
    String? caughtByName,
    String? runOutByName,
    bool isFreeHit = false,
  }) {
    // On a free hit only run-outs are valid.  If something else was recorded
    // (shouldn't happen with correct rule engine usage), note it.
    if (isFreeHit && wicketType != WicketType.runOut) {
      return 'Not out! It was a free-hit delivery. $batsmanName survives.';
    }

    switch (wicketType) {
      case WicketType.bowled:
        return _pick([
          'BOWLED! $bowlerName knocks over the stumps! $batsmanName has to go!',
          'Timber! $bowlerName bowls $batsmanName! The stumps are shattered!',
          'CLEAN BOWLED! $batsmanName is beaten all ends up by $bowlerName!',
          'What a delivery from $bowlerName! $batsmanName is bowled! The middle stump is pegged back!',
          'OUT! Bowled! $bowlerName goes through the defence of $batsmanName!',
        ]);

      case WicketType.caught:
        final catcher = caughtByName ?? 'the fielder';
        if (catcher == bowlerName) {
          return _pick([
            'CAUGHT AND BOWLED! $bowlerName takes a sharp return catch to dismiss $batsmanName!',
            'OUT! Caught and bowled! $bowlerName completes a fine double act to send $batsmanName back!',
            '$batsmanName is caught and bowled by $bowlerName! Brilliant reflexes!',
          ]);
        }
        return _pick([
          'CAUGHT! $batsmanName edges it and $catcher takes the catch off $bowlerName!',
          'OUT! $batsmanName is caught by $catcher off the bowling of $bowlerName!',
          'He\'s gone! $catcher holds on to the catch and $batsmanName departs. Great bowling from $bowlerName.',
          'TAKEN! $catcher pouches it cleanly. $batsmanName caught off $bowlerName!',
          'In the air and taken! $batsmanName caught by $catcher, $bowlerName strikes!',
        ]);

      case WicketType.runOut:
        final effector = runOutByName ?? 'the fielder';
        return _pick([
          'RUN OUT! $batsmanName is short of the crease! $effector with a direct hit!',
          'OUT! Run out! $effector fires the throw at the stumps and $batsmanName is gone!',
          'Brilliant fielding by $effector! $batsmanName is run out! Had to go for that run.',
          'RUN OUT! $batsmanName sacrificed for the cause. $effector was quick with the throw.',
        ]);

      case WicketType.lbw:
        return _pick([
          'LBW! $bowlerName traps $batsmanName in front! The umpire raises the finger!',
          'OUT! Leg before wicket! $batsmanName is struck on the pads and $bowlerName gets the decision!',
          'PLUMB! $batsmanName is given out LBW to $bowlerName. Dead in front of the stumps!',
          'That looked out and it IS out! $batsmanName LBW to $bowlerName!',
        ]);

      case WicketType.stumped:
        return _pick([
          'STUMPED! $batsmanName is out of the crease and the keeper whips the bails off! $bowlerName gets the wicket.',
          'OUT! Stumped! $batsmanName dances down the track but misses. Quick work behind the stumps.',
          'Sharp stumping! $batsmanName went for the big shot but missed, and the keeper does the rest off $bowlerName.',
        ]);

      case WicketType.hitWicket:
        return _pick([
          'HIT WICKET! Oh no, $batsmanName has dislodged the bails while playing the shot! Out!',
          'Unfortunate! $batsmanName hits the stumps with the bat. Hit wicket! $bowlerName gets a lucky one.',
          'OUT! Hit wicket! $batsmanName steps back onto the stumps. What a way to get out!',
        ]);

      case WicketType.retiredHurt:
        return _pick([
          '$batsmanName walks off the field retired hurt. Hope it\'s nothing serious.',
          '$batsmanName retires hurt and leaves the field. A replacement will come in.',
          'The physio is on the field and $batsmanName has decided to retire hurt.',
        ]);

      case WicketType.retiredOut:
        return _pick([
          '$batsmanName retires out. A tactical decision by the batting side.',
          '$batsmanName walks off, retired out. An interesting call.',
        ]);

      case null:
        return 'OUT! $batsmanName has been dismissed by $bowlerName!';
    }
  }
}
