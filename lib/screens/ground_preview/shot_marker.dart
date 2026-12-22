import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

/// A widget that draws an animated glowing shot marker at a given position,
/// with an optional trajectory line from the pitch center to the tap point.
class ShotMarker extends StatefulWidget {
  /// Position of the marker in local coordinates of the parent.
  final Offset position;

  /// The pitch center (start of trajectory line) in local coordinates.
  final Offset pitchCenter;

  /// Runs scored -- determines marker color.
  final int runs;

  /// Whether to draw a trajectory line from pitch to tap point.
  final bool showTrajectory;

  const ShotMarker({
    super.key,
    required this.position,
    required this.pitchCenter,
    required this.runs,
    this.showTrajectory = true,
  });

  @override
  State<ShotMarker> createState() => _ShotMarkerState();
}

class _ShotMarkerState extends State<ShotMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.3)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 60,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.3, end: 1.0)
            .chain(CurveTween(curve: Curves.bounceOut)),
        weight: 40,
      ),
    ]).animate(_controller);

    _glowAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );

    _controller.forward();
  }

  @override
  void didUpdateWidget(covariant ShotMarker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position != widget.position) {
      _controller.reset();
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color get _markerColor {
    switch (widget.runs) {
      case 4:
        return AppColors.four;
      case 6:
        return AppColors.six;
      default:
        return Colors.white;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return CustomPaint(
          painter: _ShotMarkerPainter(
            position: widget.position,
            pitchCenter: widget.pitchCenter,
            color: _markerColor,
            scale: _scaleAnimation.value,
            glowOpacity: _glowAnimation.value,
            showTrajectory: widget.showTrajectory,
          ),
        );
      },
    );
  }
}

class _ShotMarkerPainter extends CustomPainter {
  final Offset position;
  final Offset pitchCenter;
  final Color color;
  final double scale;
  final double glowOpacity;
  final bool showTrajectory;

  _ShotMarkerPainter({
    required this.position,
    required this.pitchCenter,
    required this.color,
    required this.scale,
    required this.glowOpacity,
    required this.showTrajectory,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final markerRadius = 8.0 * scale;

    // -- Trajectory line --
    if (showTrajectory && glowOpacity > 0.3) {
      final linePaint = Paint()
        ..color = color.withOpacity(0.4 * glowOpacity)
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final path = Path();
      path.moveTo(pitchCenter.dx, pitchCenter.dy);

      // Slight curve for visual appeal
      final midX = (pitchCenter.dx + position.dx) / 2;
      final midY = (pitchCenter.dy + position.dy) / 2;
      final controlOffset = Offset(
        midX + (position.dx - pitchCenter.dx) * 0.1,
        midY - 15,
      );
      path.quadraticBezierTo(
        controlOffset.dx,
        controlOffset.dy,
        position.dx,
        position.dy,
      );
      canvas.drawPath(path, linePaint);
    }

    // -- Outer glow --
    if (glowOpacity > 0) {
      final glowPaint = Paint()
        ..color = color.withOpacity(0.25 * glowOpacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
      canvas.drawCircle(position, markerRadius * 2.2, glowPaint);
    }

    // -- Inner glow ring --
    final ringPaint = Paint()
      ..color = color.withOpacity(0.5 * glowOpacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(position, markerRadius * 1.5, ringPaint);

    // -- Solid dot --
    final dotPaint = Paint()..color = color;
    canvas.drawCircle(position, markerRadius, dotPaint);

    // -- White center highlight --
    final highlightPaint = Paint()..color = Colors.white.withOpacity(0.7);
    canvas.drawCircle(
      position - Offset(markerRadius * 0.25, markerRadius * 0.25),
      markerRadius * 0.35,
      highlightPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ShotMarkerPainter oldDelegate) {
    return oldDelegate.position != position ||
        oldDelegate.scale != scale ||
        oldDelegate.glowOpacity != glowOpacity ||
        oldDelegate.color != color;
  }
}
