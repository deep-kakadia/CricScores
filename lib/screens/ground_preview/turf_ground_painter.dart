import 'package:flutter/material.dart';

/// CustomPainter that draws a rectangular turf/box cricket ground with:
/// - Green rectangle (the turf box)
/// - Thin net/fence lines around edges
/// - Pitch strip at the TOP of the rectangle
/// - Clean, simple design
///
/// Also exposes [zoneFromPoint] to map a tap to a zone name.
class TurfGroundPainter extends CustomPainter {
  final Offset? tapPoint;

  TurfGroundPainter({this.tapPoint});

  // ---------------------------------------------------------------------------
  // Color palette
  // ---------------------------------------------------------------------------
  static const _turfGreenDark = Color(0xFF2E7D32);
  static const _turfGreenLight = Color(0xFF388E3C);
  static const _fenceColor = Color(0xFF90A4AE);
  static const _netColor = Color(0x55FFFFFF);
  static const _pitchGreen = Color(0xFF1B5E20);
  static const _pitchStrip = Color(0xFFC49A6C);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final margin = 6.0;
    final groundRect = Rect.fromLTRB(
      rect.left + margin,
      rect.top + margin,
      rect.right - margin,
      rect.bottom - margin,
    );
    final rr = RRect.fromRectAndRadius(groundRect, const Radius.circular(6));

    // -- Base green fill with alternating strips --
    canvas.save();
    canvas.clipRRect(rr);

    const stripCount = 10;
    final stripHeight = groundRect.height / stripCount;
    for (int i = 0; i < stripCount; i++) {
      final paint = Paint()
        ..color = i.isEven ? _turfGreenDark : _turfGreenLight
        ..style = PaintingStyle.fill;
      canvas.drawRect(
        Rect.fromLTWH(
          groundRect.left,
          groundRect.top + i * stripHeight,
          groundRect.width,
          stripHeight,
        ),
        paint,
      );
    }

    // -- Pitch strip at top --
    final pitchWidth = groundRect.width * 0.08;
    final pitchHeight = groundRect.height * 0.22;
    final pitchLeft = groundRect.center.dx - pitchWidth / 2;
    final pitchTop = groundRect.top + groundRect.height * 0.04;

    // Dark base for pitch area
    final pitchAreaRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(pitchLeft - 4, pitchTop - 2, pitchWidth + 8, pitchHeight + 4),
      const Radius.circular(3),
    );
    canvas.drawRRect(pitchAreaRect, Paint()..color = _pitchGreen);

    // Pitch strip (brown/tan)
    final pitchRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(pitchLeft, pitchTop, pitchWidth, pitchHeight),
      const Radius.circular(2),
    );
    canvas.drawRRect(pitchRect, Paint()..color = _pitchStrip);

    // Crease lines on pitch
    final creasePaint = Paint()
      ..color = Colors.white.withOpacity(0.7)
      ..strokeWidth = 1.0;
    canvas.drawLine(
      Offset(pitchLeft - 2, pitchTop + 5),
      Offset(pitchLeft + pitchWidth + 2, pitchTop + 5),
      creasePaint,
    );
    canvas.drawLine(
      Offset(pitchLeft - 2, pitchTop + pitchHeight - 5),
      Offset(pitchLeft + pitchWidth + 2, pitchTop + pitchHeight - 5),
      creasePaint,
    );

    canvas.restore();

    // -- Fence / net border --
    final fencePaint = Paint()
      ..color = _fenceColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;
    canvas.drawRRect(rr, fencePaint);

    // Net pattern lines (vertical dashes along top/bottom)
    final netPaint = Paint()
      ..color = _netColor
      ..strokeWidth = 0.8;

    // Vertical net lines along top edge
    for (double x = groundRect.left + 12; x < groundRect.right; x += 12) {
      canvas.drawLine(
        Offset(x, groundRect.top),
        Offset(x, groundRect.top + 5),
        netPaint,
      );
      canvas.drawLine(
        Offset(x, groundRect.bottom - 5),
        Offset(x, groundRect.bottom),
        netPaint,
      );
    }
    // Horizontal net lines along sides
    for (double y = groundRect.top + 12; y < groundRect.bottom; y += 12) {
      canvas.drawLine(
        Offset(groundRect.left, y),
        Offset(groundRect.left + 5, y),
        netPaint,
      );
      canvas.drawLine(
        Offset(groundRect.right - 5, y),
        Offset(groundRect.right, y),
        netPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant TurfGroundPainter oldDelegate) {
    return oldDelegate.tapPoint != tapPoint;
  }

  // ---------------------------------------------------------------------------
  // Zone detection
  // ---------------------------------------------------------------------------

  /// Given a tap point in the painter's coordinate space, returns a zone name.
  ///
  /// Zones (pitch is at top):
  ///   - top center: behindWicket
  ///   - top-left: coverSide
  ///   - top-right: midWicketSide
  ///   - middle-left: offSide
  ///   - middle-right: legSide
  ///   - bottom: straight
  static String zoneFromPoint(Offset point, Size size) {
    final margin = 6.0;
    final groundRect = Rect.fromLTRB(
      margin, margin, size.width - margin, size.height - margin,
    );

    // Normalise to 0..1 within the ground rect
    final nx = (point.dx - groundRect.left) / groundRect.width;
    final ny = (point.dy - groundRect.top) / groundRect.height;

    // Clamp
    final x = nx.clamp(0.0, 1.0);
    final y = ny.clamp(0.0, 1.0);

    // Top third (y < 0.33) -- near the pitch
    if (y < 0.33) {
      if (x < 0.35) return 'coverSide';
      if (x > 0.65) return 'midWicketSide';
      return 'behindWicket';
    }

    // Bottom third (y > 0.66)
    if (y > 0.66) {
      return 'straight';
    }

    // Middle section
    if (x < 0.40) return 'offSide';
    if (x > 0.60) return 'legSide';

    // Center of the ground -- default to straight
    return 'straight';
  }
}
