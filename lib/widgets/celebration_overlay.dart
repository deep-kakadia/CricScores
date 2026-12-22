import 'dart:math';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// The type of cricket celebration event.
enum CelebrationType { four, six, wicket }

/// A full-screen overlay that plays a celebration animation when a batsman
/// hits a FOUR, SIX, or a WICKET falls.
///
/// Usage:
/// ```dart
/// showDialog(
///   context: context,
///   barrierColor: Colors.transparent,
///   builder: (_) => CelebrationOverlay(
///     type: CelebrationType.six,
///     onComplete: () => Navigator.of(context).pop(),
///   ),
/// );
/// ```
class CelebrationOverlay extends StatefulWidget {
  final CelebrationType type;
  final VoidCallback onComplete;

  const CelebrationOverlay({
    super.key,
    required this.type,
    required this.onComplete,
  });

  @override
  State<CelebrationOverlay> createState() => _CelebrationOverlayState();
}

class _CelebrationOverlayState extends State<CelebrationOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _masterController;
  late final AnimationController _textController;
  late final AnimationController _particleController;
  late final AnimationController _flashController;
  late final AnimationController _iconController;

  // Animations
  late final Animation<double> _overlayFadeIn;
  late final Animation<double> _overlayFadeOut;
  late final Animation<double> _textScale;
  late final Animation<double> _textOpacity;
  late final Animation<double> _flashOpacity;
  late final Animation<double> _iconAnimation;

  // Particle data generated once
  late final List<_Particle> _particles;
  final _random = Random();

  Duration get _totalDuration {
    switch (widget.type) {
      case CelebrationType.six:
        return const Duration(milliseconds: 3000);
      case CelebrationType.four:
      case CelebrationType.wicket:
        return const Duration(milliseconds: 2500);
    }
  }

  Color get _eventColor {
    switch (widget.type) {
      case CelebrationType.four:
        return AppColors.four;
      case CelebrationType.six:
        return AppColors.six;
      case CelebrationType.wicket:
        return AppColors.wicket;
    }
  }

  Color get _secondaryColor {
    switch (widget.type) {
      case CelebrationType.four:
        return AppColors.four.withValues(alpha: 0.7);
      case CelebrationType.six:
        return AppColors.accent; // gold
      case CelebrationType.wicket:
        return AppColors.wicket.withValues(alpha: 0.7);
    }
  }

  String get _eventText {
    switch (widget.type) {
      case CelebrationType.four:
        return 'FOUR!';
      case CelebrationType.six:
        return 'SIX!';
      case CelebrationType.wicket:
        return 'OUT!';
    }
  }

  @override
  void initState() {
    super.initState();
    _initParticles();
    _initAnimations();
  }

  void _initParticles() {
    final count = widget.type == CelebrationType.six ? 60 : 40;
    _particles = List.generate(count, (_) {
      final angle = _random.nextDouble() * 2 * pi;
      final speed = 0.3 + _random.nextDouble() * 0.7;
      final radius = _random.nextDouble() * 4 + 2;
      final useSecondary = _random.nextBool();
      return _Particle(
        angle: angle,
        speed: speed,
        radius: radius,
        color: useSecondary ? _secondaryColor : _eventColor,
        rotationSpeed: (_random.nextDouble() - 0.5) * 4,
        gravity: 0.4 + _random.nextDouble() * 0.6,
        initialDelay: _random.nextDouble() * 0.15,
      );
    });
  }

  void _initAnimations() {
    final totalMs = _totalDuration.inMilliseconds;

    // Master controller drives auto-dismiss.
    _masterController = AnimationController(
      vsync: this,
      duration: _totalDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onComplete();
        }
      });

    // Flash (short bright burst at start).
    _flashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _flashOpacity = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.6), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.6, end: 0.0), weight: 70),
    ]).animate(CurvedAnimation(
      parent: _flashController,
      curve: Curves.easeOut,
    ));

    // Text scale with bounce.
    _textController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (totalMs * 0.85).round()),
    );

    final bounceCurve = widget.type == CelebrationType.six
        ? Curves.elasticOut
        : Curves.bounceOut;

    _textScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.3)
            .chain(CurveTween(curve: bounceCurve)),
        weight: 50,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.3, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 20,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 1.0),
        weight: 10,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 20,
      ),
    ]).animate(_textController);

    _textOpacity = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 15),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 60),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 25),
    ]).animate(_textController);

    // Particle controller.
    _particleController = AnimationController(
      vsync: this,
      duration: _totalDuration,
    );

    // Overlay fade.
    _overlayFadeIn = Tween(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _masterController,
        curve: const Interval(0.0, 0.1, curve: Curves.easeIn),
      ),
    );
    _overlayFadeOut = Tween(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _masterController,
        curve: const Interval(0.85, 1.0, curve: Curves.easeOut),
      ),
    );

    // Icon animation (varies by type).
    _iconController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (totalMs * 0.7).round()),
    );

    if (widget.type == CelebrationType.wicket) {
      // Shake effect for broken stumps.
      _iconAnimation = TweenSequence<double>([
        TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.08), weight: 10),
        TweenSequenceItem(tween: Tween(begin: 0.08, end: -0.08), weight: 10),
        TweenSequenceItem(tween: Tween(begin: -0.08, end: 0.06), weight: 10),
        TweenSequenceItem(tween: Tween(begin: 0.06, end: -0.06), weight: 10),
        TweenSequenceItem(tween: Tween(begin: -0.06, end: 0.03), weight: 10),
        TweenSequenceItem(tween: Tween(begin: 0.03, end: 0.0), weight: 10),
        TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.0), weight: 40),
      ]).animate(CurvedAnimation(
        parent: _iconController,
        curve: Curves.easeOut,
      ));
    } else if (widget.type == CelebrationType.six) {
      // Arc upward for flying ball.
      _iconAnimation = Tween(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _iconController, curve: Curves.easeOut),
      );
    } else {
      // Subtle swing for bat icon.
      _iconAnimation = TweenSequence<double>([
        TweenSequenceItem(tween: Tween(begin: 0.0, end: -0.4), weight: 30),
        TweenSequenceItem(tween: Tween(begin: -0.4, end: 0.1), weight: 30),
        TweenSequenceItem(tween: Tween(begin: 0.1, end: 0.0), weight: 40),
      ]).animate(CurvedAnimation(
        parent: _iconController,
        curve: Curves.easeInOut,
      ));
    }

    // Start all animations.
    _masterController.forward();
    _flashController.forward();
    _textController.forward();
    _particleController.forward();
    _iconController.forward();
  }

  @override
  void dispose() {
    _masterController.dispose();
    _textController.dispose();
    _particleController.dispose();
    _flashController.dispose();
    _iconController.dispose();
    super.dispose();
  }

  void _dismiss() {
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _dismiss,
      child: AnimatedBuilder(
        animation: Listenable.merge([
          _masterController,
          _flashController,
          _textController,
          _particleController,
          _iconController,
        ]),
        builder: (context, _) {
          final overlayOpacity = _masterController.value < 0.85
              ? _overlayFadeIn.value
              : _overlayFadeOut.value;

          return Material(
            color: Colors.transparent,
            child: SizedBox.expand(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Semi-transparent dark overlay.
                  Positioned.fill(
                    child: Opacity(
                      opacity: overlayOpacity * 0.55,
                      child: const ColoredBox(color: Colors.black),
                    ),
                  ),

                  // Color flash burst.
                  if (_flashController.isAnimating || _flashOpacity.value > 0)
                    Positioned.fill(
                      child: Opacity(
                        opacity: _flashOpacity.value,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              colors: [
                                _eventColor.withValues(alpha: 0.8),
                                _eventColor.withValues(alpha: 0.0),
                              ],
                              radius: 1.2,
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Burst ring.
                  if (_flashController.isAnimating || _flashOpacity.value > 0)
                    Opacity(
                      opacity: _flashOpacity.value,
                      child: Transform.scale(
                        scale: 0.5 + _flashController.value * 3,
                        child: Container(
                          width: 120,
                          height: 120,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _eventColor.withValues(alpha: 0.6),
                              width: 3 - _flashController.value * 2.5,
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Particles / confetti.
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _ParticlePainter(
                        particles: _particles,
                        progress: _particleController.value,
                        overallOpacity: overlayOpacity,
                      ),
                    ),
                  ),

                  // Icon (positioned above text).
                  Positioned(
                    top: MediaQuery.of(context).size.height * 0.32,
                    child: _buildIcon(),
                  ),

                  // Main text.
                  Opacity(
                    opacity: _textOpacity.value.clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: _textScale.value.clamp(0.0, 2.0),
                      child: _buildText(),
                    ),
                  ),

                  // Subtitle below main text.
                  Positioned(
                    top: MediaQuery.of(context).size.height * 0.57,
                    child: Opacity(
                      opacity: (_textOpacity.value * 0.7).clamp(0.0, 1.0),
                      child: Transform.scale(
                        scale:
                            (_textScale.value * 0.6).clamp(0.0, 1.0),
                        child: _buildSubtitle(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildText() {
    return Text(
      _eventText,
      style: TextStyle(
        fontSize: widget.type == CelebrationType.six ? 80 : 72,
        fontWeight: FontWeight.w900,
        color: Colors.white,
        letterSpacing: 6,
        shadows: [
          Shadow(
            color: _eventColor,
            blurRadius: 30,
          ),
          Shadow(
            color: _eventColor.withValues(alpha: 0.6),
            blurRadius: 60,
          ),
        ],
      ),
    );
  }

  Widget _buildSubtitle() {
    String subtitle;
    switch (widget.type) {
      case CelebrationType.four:
        subtitle = 'Boundary!';
      case CelebrationType.six:
        subtitle = 'Maximum!';
      case CelebrationType.wicket:
        subtitle = 'Wicket!';
    }

    return Text(
      subtitle,
      style: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w500,
        color: _eventColor.withValues(alpha: 0.9),
        letterSpacing: 4,
      ),
    );
  }

  Widget _buildIcon() {
    switch (widget.type) {
      case CelebrationType.four:
        // Cricket bat icon with swing animation.
        return Transform.rotate(
          angle: _iconAnimation.value,
          child: Opacity(
            opacity: _textOpacity.value.clamp(0.0, 1.0),
            child: Icon(
              Icons.sports_cricket,
              size: 48,
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
        );

      case CelebrationType.six:
        // Cricket ball flying upward in an arc.
        final progress = _iconAnimation.value;
        final dy = -120 * progress; // moves up
        final dx = 30 * sin(progress * pi); // slight arc
        final ballOpacity =
            progress < 0.8 ? 1.0 : (1.0 - (progress - 0.8) / 0.2);
        return Transform.translate(
          offset: Offset(dx, dy),
          child: Opacity(
            opacity: (ballOpacity * _textOpacity.value).clamp(0.0, 1.0),
            child: Transform.scale(
              scale: 1.0 - progress * 0.3,
              child: Icon(
                Icons.sports_cricket,
                size: 44,
                color: AppColors.accent,
              ),
            ),
          ),
        );

      case CelebrationType.wicket:
        // Broken stumps with shake effect.
        return Transform.rotate(
          angle: _iconAnimation.value,
          child: Opacity(
            opacity: _textOpacity.value.clamp(0.0, 1.0),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Stumps represented by vertical bars.
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Transform.rotate(
                      angle: _iconAnimation.value * 2,
                      child: Container(
                        width: 6,
                        height: 50,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Container(
                      width: 6,
                      height: 50,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Transform.rotate(
                      angle: -_iconAnimation.value * 2,
                      child: Container(
                        width: 6,
                        height: 50,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ),
                // Bail flying off.
                Transform.translate(
                  offset: Offset(
                    _iconAnimation.value * 200,
                    -_iconAnimation.value * 150,
                  ),
                  child: Transform.rotate(
                    angle: _iconAnimation.value * 6,
                    child: Container(
                      width: 24,
                      height: 5,
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
    }
  }
}

// ---------------------------------------------------------------------------
// Particle data model
// ---------------------------------------------------------------------------

class _Particle {
  final double angle;
  final double speed;
  final double radius;
  final Color color;
  final double rotationSpeed;
  final double gravity;
  final double initialDelay;

  const _Particle({
    required this.angle,
    required this.speed,
    required this.radius,
    required this.color,
    required this.rotationSpeed,
    required this.gravity,
    required this.initialDelay,
  });
}

// ---------------------------------------------------------------------------
// Particle / confetti painter
// ---------------------------------------------------------------------------

class _ParticlePainter extends CustomPainter {
  final List<_Particle> particles;
  final double progress;
  final double overallOpacity;

  _ParticlePainter({
    required this.particles,
    required this.progress,
    required this.overallOpacity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0 || overallOpacity <= 0.0) return;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final maxDistance = size.width * 0.6;

    for (final p in particles) {
      // Delay start per particle for staggered burst effect.
      final adjustedProgress = ((progress - p.initialDelay) / (1.0 - p.initialDelay))
          .clamp(0.0, 1.0);
      if (adjustedProgress <= 0.0) continue;

      // Fade out towards end.
      final fadeOut = adjustedProgress < 0.6
          ? 1.0
          : 1.0 - ((adjustedProgress - 0.6) / 0.4);
      final opacity = (fadeOut * overallOpacity).clamp(0.0, 1.0);
      if (opacity <= 0.0) continue;

      final distance = maxDistance * adjustedProgress * p.speed;
      final gravityOffset = p.gravity * adjustedProgress * adjustedProgress * 80;

      final x = cx + cos(p.angle) * distance;
      final y = cy + sin(p.angle) * distance + gravityOffset;

      final paint = Paint()
        ..color = p.color.withValues(alpha: opacity)
        ..style = PaintingStyle.fill;

      // Draw a small rotated rectangle for confetti look.
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rotationSpeed * adjustedProgress * pi * 2);

      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: p.radius * 2.5,
          height: p.radius,
        ),
        Radius.circular(p.radius * 0.3),
      );
      canvas.drawRRect(rect, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.overallOpacity != overallOpacity;
  }
}
