import 'package:flutter/material.dart';

import '../models/ball.dart';
import '../theme/app_colors.dart';

enum CelebrationType {
  four('FOUR'),
  six('SIX'),
  wicket('WICKET');

  const CelebrationType(this.label);
  final String label;

  /// What, if anything, a delivery is worth marking for.
  static CelebrationType? of(Ball b) => b.isWicket
      ? wicket
      : b.isSix
          ? six
          : b.isFour
              ? four
              : null;
}

/// A short banner for a boundary or a wicket. It never blocks a tap, so the
/// scorer can carry on straight through it.
class CelebrationOverlay extends StatefulWidget {
  const CelebrationOverlay(
      {super.key, required this.type, required this.onComplete});

  final CelebrationType type;
  final VoidCallback onComplete;

  @override
  State<CelebrationOverlay> createState() => _CelebrationOverlayState();
}

class _CelebrationOverlayState extends State<CelebrationOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..forward().whenComplete(widget.onComplete);

  late final Animation<double> _fade = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 15),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 60),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 25),
  ]).animate(_run);

  late final Animation<double> _scale = Tween(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(
          parent: _run, curve: const Interval(0, 0.25, curve: Curves.easeOutBack)));

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wicket = widget.type == CelebrationType.wicket;
    final still = MediaQuery.disableAnimationsOf(context);
    return Positioned.fill(
      child: IgnorePointer(
        child: FadeTransition(
          opacity: _fade,
          child: Center(
            child: ScaleTransition(
              scale: still ? const AlwaysStoppedAnimation(1) : _scale,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 40, vertical: 18),
                decoration: BoxDecoration(
                  color: wicket ? AppColors.wicket : AppColors.primary,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  widget.type.label,
                  style: TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: 40,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                    color: wicket ? AppColors.onWicket : AppColors.onPrimary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
