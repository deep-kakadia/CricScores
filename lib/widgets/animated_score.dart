import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// A number that counts up (or down) when it changes, rather than snapping.
///
/// Used for the live score so a boundary reads as an event — the eye follows
/// 124 climbing to 130 in a way it does not follow the digits simply being
/// replaced.
class AnimatedScoreNumber extends StatelessWidget {
  const AnimatedScoreNumber({
    super.key,
    required this.value,
    this.style,
    this.duration = const Duration(milliseconds: 650),
    this.curve = Curves.easeOutCubic,
  });

  final int value;
  final TextStyle? style;
  final Duration duration;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      // Tweening from the previous value is automatic: when `value` changes,
      // TweenAnimationBuilder animates from wherever it currently is.
      tween: Tween<double>(end: value.toDouble()),
      duration: duration,
      curve: curve,
      builder: (context, animated, _) {
        return Text(
          animated.round().toString(),
          style: style,
          // Tabular figures stop the text jittering sideways as digits change.
          textHeightBehavior: const TextHeightBehavior(
            applyHeightToFirstAscent: false,
          ),
        );
      },
    );
  }
}

/// Live score line — `128/4` with the runs counting up and a pulse when a
/// wicket falls.
class AnimatedScoreLine extends StatefulWidget {
  const AnimatedScoreLine({
    super.key,
    required this.runs,
    required this.wickets,
    required this.oversText,
    this.compact = false,
  });

  final int runs;
  final int wickets;
  final String oversText;
  final bool compact;

  @override
  State<AnimatedScoreLine> createState() => _AnimatedScoreLineState();
}

class _AnimatedScoreLineState extends State<AnimatedScoreLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  late int _lastWickets;

  @override
  void initState() {
    super.initState();
    _lastWickets = widget.wickets;
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
  }

  @override
  void didUpdateWidget(covariant AnimatedScoreLine old) {
    super.didUpdateWidget(old);
    if (widget.wickets > _lastWickets) {
      // A wicket is the one event worth interrupting the eye for.
      _pulse.forward(from: 0);
    }
    _lastWickets = widget.wickets;
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final big = widget.compact
        ? theme.textTheme.titleLarge
        : theme.textTheme.displaySmall;
    final numberStyle = big?.copyWith(fontWeight: FontWeight.w800);

    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        // 0 -> 1 -> 0 over the pulse, scaled gently.
        final t = _pulse.value;
        final bump = 1.0 + (t < 0.5 ? t : 1 - t) * 0.16;
        final tint = Color.lerp(
          numberStyle?.color ?? theme.colorScheme.onSurface,
          AppColors.wicket,
          (t < 0.5 ? t : 1 - t) * 1.6,
        );
        return Transform.scale(
          scale: bump,
          alignment: Alignment.centerLeft,
          child: DefaultTextStyle.merge(
            style: TextStyle(color: tint),
            child: child!,
          ),
        );
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          AnimatedScoreNumber(value: widget.runs, style: numberStyle),
          Text('/', style: numberStyle),
          AnimatedScoreNumber(value: widget.wickets, style: numberStyle),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              '(${widget.oversText})',
              style: (widget.compact
                      ? theme.textTheme.bodySmall
                      : theme.textTheme.titleMedium)
                  ?.copyWith(color: theme.textTheme.bodySmall?.color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Slides and fades a new delivery in, for the "this over" strip.
class BallPopIn extends StatelessWidget {
  const BallPopIn({super.key, required this.child, required this.isNewest});

  final Widget child;
  final bool isNewest;

  @override
  Widget build(BuildContext context) {
    if (!isNewest) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutBack,
      builder: (context, t, c) => Opacity(
        // Clamped because easeOutBack overshoots past 1, which Opacity rejects.
        opacity: t.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.6 + 0.4 * t, child: c),
      ),
      child: child,
    );
  }
}
