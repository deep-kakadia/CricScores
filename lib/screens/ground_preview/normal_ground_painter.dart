import 'dart:math';

import 'package:flutter/material.dart';

/// CustomPainter that draws a circular cricket ground with:
/// - Alternating green strip pattern on the outfield
/// - Inner 30-yard circle
/// - Brown pitch rectangle at center
/// - No text labels (clean design)
///
/// Also exposes [zoneFromPoint] to map a tap position to a zone name string
/// that the commentary engine can consume.
class NormalGroundPainter extends CustomPainter {
  /// The point where the user tapped (nullable -- no marker if null).
  final Offset? tapPoint;

  NormalGroundPainter({this.tapPoint});

  // ---------------------------------------------------------------------------
  // Color palette
  // ---------------------------------------------------------------------------
  static const _outfieldDark = Color(0xFF2E7D32);
  static const _outfieldLight = Color(0xFF388E3C);
  static const _innerCircle = Color(0xFF43A047);
  static const _pitchBrown = Color(0xFFC49A6C);
  static const _pitchDarkBrown = Color(0xFFAA7B4B);
  static const _boundaryLine = Color(0xFFE0E0E0);
  static const _innerCircleLine = Color(0xBBFFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) / 2 - 4;
    final innerRadius = radius * 0.52;

    // -- Clip to circle --
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: radius)));

    // -- Alternating outfield strips --
    const stripCount = 14;
    final stripWidth = (radius * 2) / stripCount;
    for (int i = 0; i < stripCount; i++) {
      final paint = Paint()
        ..color = i.isEven ? _outfieldDark : _outfieldLight
        ..style = PaintingStyle.fill;
      final left = center.dx - radius + i * stripWidth;
      canvas.drawRect(
        Rect.fromLTWH(left, center.dy - radius, stripWidth, radius * 2),
        paint,
      );
    }

    // -- Inner circle (30-yard) fill --
    final innerPaint = Paint()
      ..color = _innerCircle
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, innerRadius, innerPaint);

    // -- Inner circle strips (slightly different shade) --
    const innerStripCount = 10;
    final innerStripWidth = (innerRadius * 2) / innerStripCount;
    canvas.save();
    canvas.clipPath(
        Path()..addOval(Rect.fromCircle(center: center, radius: innerRadius)));
    for (int i = 0; i < innerStripCount; i++) {
      final paint = Paint()
        ..color = i.isEven
            ? _innerCircle
            : _innerCircle.withOpacity(0.85)
        ..style = PaintingStyle.fill;
      final left = center.dx - innerRadius + i * innerStripWidth;
      canvas.drawRect(
        Rect.fromLTWH(
            left, center.dy - innerRadius, innerStripWidth, innerRadius * 2),
        paint,
      );
    }
    canvas.restore();

    canvas.restore(); // end outer clip

    // -- Boundary line --
    final boundaryPaint = Paint()
      ..color = _boundaryLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawCircle(center, radius, boundaryPaint);

    // -- Inner circle line --
    final innerLinePaint = Paint()
      ..color = _innerCircleLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, innerRadius, innerLinePaint);

    // -- Pitch rectangle --
    final pitchWidth = radius * 0.06;
    final pitchHeight = radius * 0.30;
    final pitchRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
          center: center, width: pitchWidth, height: pitchHeight),
      const Radius.circular(2),
    );

    final pitchPaint = Paint()..color = _pitchBrown;
    canvas.drawRRect(pitchRect, pitchPaint);

    // Darker center strip on pitch
    final stripRect = Rect.fromCenter(
      center: center,
      width: pitchWidth * 0.4,
      height: pitchHeight,
    );
    canvas.drawRect(stripRect, Paint()..color = _pitchDarkBrown);

    // Crease lines
    final creasePaint = Paint()
      ..color = Colors.white.withOpacity(0.7)
      ..strokeWidth = 1.0;
    final creaseY1 = center.dy - pitchHeight / 2 + 4;
    final creaseY2 = center.dy + pitchHeight / 2 - 4;
    canvas.drawLine(
      Offset(center.dx - pitchWidth * 0.8, creaseY1),
      Offset(center.dx + pitchWidth * 0.8, creaseY1),
      creasePaint,
    );
    canvas.drawLine(
      Offset(center.dx - pitchWidth * 0.8, creaseY2),
      Offset(center.dx + pitchWidth * 0.8, creaseY2),
      creasePaint,
    );
  }

  @override
  bool shouldRepaint(covariant NormalGroundPainter oldDelegate) {
    return oldDelegate.tapPoint != tapPoint;
  }

  // ---------------------------------------------------------------------------
  // Zone detection
  // ---------------------------------------------------------------------------

  /// Given a tap point in the painter's coordinate space, returns a zone name.
  /// [size] is the size of the canvas used to paint.
  static String zoneFromPoint(Offset point, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) / 2 - 4;
    final innerRadius = radius * 0.52;

    final dx = point.dx - center.dx;
    final dy = center.dy - point.dy; // flip Y so up is positive

    final distance = sqrt(dx * dx + dy * dy);

    // Angle in degrees: 0 = straight up (bowler end), positive clockwise
    var angleDeg = atan2(dx, dy) * 180 / pi; // atan2(x,y) gives angle from +Y
    if (angleDeg < 0) angleDeg += 360;

    // Determine depth tier
    final bool isDeep = distance > innerRadius;
    final bool isNearBoundary = distance > radius * 0.78;

    // Determine zone based on angle
    // Ground viewed from BATSMAN's perspective:
    // TOP of screen = behind batsman (keeper/slips/fine leg)
    // BOTTOM of screen = straight down the ground (long on/long off)
    //
    // Angle 0 = top of screen, going clockwise:
    //   0-20: behindWicket/slips (behind batsman)
    //  20-50: slips/thirdMan
    //  50-80: gully/point (off side behind square)
    //  80-110: point/cover (off side square)
    // 110-140: cover/extraCover
    // 140-170: midOff
    // 170-190: straight/longOff
    // 190-220: midOn
    // 220-250: midWicket
    // 250-280: squareLeg (leg side square)
    // 280-310: fineLeg/legSide behind square
    // 310-340: fineLeg
    // 340-360: behindWicket/legSlip

    if (angleDeg <= 20 || angleDeg > 340) {
      return isDeep ? 'thirdMan' : 'behindWicket';
    } else if (angleDeg <= 50) {
      return isNearBoundary ? 'thirdMan' : (isDeep ? 'gully' : 'slips');
    } else if (angleDeg <= 80) {
      return isNearBoundary ? 'deepPoint' : (isDeep ? 'point' : 'gully');
    } else if (angleDeg <= 110) {
      return isNearBoundary ? 'deepPoint' : (isDeep ? 'point' : 'point');
    } else if (angleDeg <= 140) {
      if (isNearBoundary) return 'coverSweeper';
      return isDeep ? 'extraCover' : 'cover';
    } else if (angleDeg <= 170) {
      return isNearBoundary ? 'longOff' : (isDeep ? 'midOff' : 'midOff');
    } else if (angleDeg <= 190) {
      return isNearBoundary ? 'longOff' : (isDeep ? 'longOff' : 'straight');
    } else if (angleDeg <= 220) {
      return isNearBoundary ? 'longOn' : (isDeep ? 'midOn' : 'midOn');
    } else if (angleDeg <= 250) {
      return isNearBoundary
          ? 'deepMidWicket'
          : (isDeep ? 'midWicket' : 'midWicket');
    } else if (angleDeg <= 280) {
      return isNearBoundary
          ? 'deepSquareLeg'
          : (isDeep ? 'squareLeg' : 'squareLeg');
    } else if (angleDeg <= 310) {
      return isNearBoundary ? 'fineLeg' : (isDeep ? 'fineLeg' : 'fineLeg');
    } else {
      return isDeep ? 'fineLeg' : 'behindWicket';
    }
  }
}
