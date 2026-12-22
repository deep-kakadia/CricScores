import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/ball.dart';
import '../theme/app_colors.dart';

/// Where each shot zone sits on the field, as (angle in degrees, distance from
/// the middle as a fraction of the radius).
///
/// The angles mirror `NormalGroundPainter.zoneFromPoint`, which is what
/// recorded them in the first place: 0 degrees is behind the wicket, 180 is
/// straight down the ground. The distance separates a catching position from a
/// boundary one in the same direction.
const Map<String, (double, double)> _zoneGeometry = {
  // Behind square, off side
  'behindWicket': (0, 0.42),
  'thirdMan': (25, 0.92),
  'slips': (35, 0.34),
  'gully': (55, 0.50),

  // Square, off side
  'point': (95, 0.58),
  'deepPoint': (95, 0.92),

  // Cover region
  'cover': (125, 0.52),
  'extraCover': (130, 0.68),
  'coverSweeper': (125, 0.92),

  // Straight
  'midOff': (155, 0.60),
  'longOff': (172, 0.92),
  'straight': (180, 0.70),
  'longOn': (192, 0.92),
  'midOn': (205, 0.60),

  // Leg side
  'midWicket': (235, 0.58),
  'deepMidWicket': (235, 0.92),
  'squareLeg': (265, 0.58),
  'deepSquareLeg': (265, 0.92),
  'fineLeg': (310, 0.80),

  // Turf ground uses a coarser set of zones.
  'offSide': (110, 0.70),
  'legSide': (250, 0.70),
  'coverSide': (125, 0.70),
  'midWicketSide': (235, 0.70),
};

/// Human-readable zone names for the legend and tooltips.
String prettyZoneName(String zone) {
  final spaced = zone.replaceAllMapped(
    RegExp(r'([a-z])([A-Z])'),
    (m) => '${m[1]} ${m[2]}',
  );
  return spaced[0].toUpperCase() + spaced.substring(1).toLowerCase();
}

/// A shot to draw.
class WagonShot {
  final double angleDeg;
  final double distance; // 0..1
  final int runs;
  final bool isSix;
  final bool isFour;

  const WagonShot({
    required this.angleDeg,
    required this.distance,
    required this.runs,
    required this.isSix,
    required this.isFour,
  });

  /// Returns null when the delivery has no usable shot zone — a dot ball, a
  /// wide, or a zone the painters never produce.
  static WagonShot? fromBall(Ball ball) {
    final zone = ball.shotZone;
    if (zone == null || zone.isEmpty) return null;
    final geometry = _zoneGeometry[zone];
    if (geometry == null) return null;
    if (ball.isWide) return null;

    // Boundaries are drawn all the way to the rope regardless of the fielding
    // position recorded, because that is where the ball actually finished.
    final isFour = ball.baseRuns == 4;
    final isSix = ball.baseRuns == 6;
    final distance = isSix ? 1.0 : (isFour ? 0.95 : geometry.$2);

    return WagonShot(
      angleDeg: geometry.$1,
      distance: distance,
      runs: ball.baseRuns,
      isFour: isFour,
      isSix: isSix,
    );
  }
}

/// Classic wagon wheel: every scoring shot drawn from the middle outwards.
class WagonWheel extends StatelessWidget {
  const WagonWheel({
    super.key,
    required this.balls,
    this.batsmanName,
    this.size = 280,
  });

  /// Deliveries to plot. Filter by batter before passing them in.
  final List<Ball> balls;
  final String? batsmanName;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final shots = <WagonShot>[];
    for (final b in balls) {
      final shot = WagonShot.fromBall(b);
      if (shot != null && shot.runs > 0) shots.add(shot);
    }

    if (shots.isEmpty) {
      return SizedBox(
        height: size,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              batsmanName == null
                  ? 'No shot data yet.\nTap the ground while scoring to record '
                      'where a shot went.'
                  : 'No scoring shots recorded for $batsmanName yet.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _WagonWheelPainter(shots: shots, isDark: isDark),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            _LegendDot(colour: AppColors.six, label: 'Six'),
            _LegendDot(colour: AppColors.four, label: 'Four'),
            _LegendDot(colour: AppColors.three, label: '2-3 runs'),
            _LegendDot(colour: AppColors.dotBall, label: 'Single'),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${shots.length} scoring shot${shots.length == 1 ? '' : 's'}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.colour, required this.label});
  final Color colour;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 3,
          decoration: BoxDecoration(
            color: colour,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _WagonWheelPainter extends CustomPainter {
  _WagonWheelPainter({required this.shots, required this.isDark});

  final List<WagonShot> shots;
  final bool isDark;

  static Color _colourFor(WagonShot shot) {
    if (shot.isSix) return AppColors.six;
    if (shot.isFour) return AppColors.four;
    if (shot.runs >= 2) return AppColors.three;
    return AppColors.dotBall;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 6;

    // Outfield
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..color = isDark
            ? const Color(0xFF1B3A1E)
            : const Color(0xFFDCEFD8)
        ..style = PaintingStyle.fill,
    );
    // Boundary rope
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..color = isDark ? Colors.white24 : Colors.black26
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    // 30-yard circle
    canvas.drawCircle(
      centre,
      radius * 0.55,
      Paint()
        ..color = isDark ? Colors.white12 : Colors.black12
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Pitch
    final pitchWidth = radius * 0.12;
    final pitchHeight = radius * 0.34;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: centre,
          width: pitchWidth,
          height: pitchHeight,
        ),
        const Radius.circular(2),
      ),
      Paint()
        ..color = isDark ? const Color(0xFF8D7B5A) : const Color(0xFFD9C79B),
    );

    // Shots, drawn thickest for boundaries so they read first.
    for (final shot in shots) {
      // The painters measure 0 degrees as behind the wicket (upwards on
      // screen), increasing clockwise; canvas angles start at 3 o'clock and
      // increase anticlockwise, hence the -90 and the sign flip.
      final radians = (shot.angleDeg - 90) * math.pi / 180;
      final end = Offset(
        centre.dx + math.cos(radians) * radius * shot.distance,
        centre.dy + math.sin(radians) * radius * shot.distance,
      );

      final colour = _colourFor(shot);
      canvas.drawLine(
        centre,
        end,
        Paint()
          ..color = colour.withValues(alpha: 0.85)
          ..strokeWidth = shot.isSix ? 2.6 : (shot.isFour ? 2.2 : 1.4)
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(
        end,
        shot.isSix ? 4.0 : (shot.isFour ? 3.2 : 2.2),
        Paint()..color = colour,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WagonWheelPainter old) =>
      old.shots.length != shots.length || old.isDark != isDark;
}
