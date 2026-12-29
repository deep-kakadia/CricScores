import 'package:flutter/material.dart';

import '../engines/win_predictor.dart';
import '../theme/app_colors.dart';
import '../utils/match_view.dart';

/// "Who will win": each side's chance and a bar split between them.
///
/// The side that batted first is always on the left and always blue, as on the
/// graph, so nothing swaps over at the innings break.
class WinBar extends StatelessWidget {
  const WinBar(this.view, {super.key, this.compact = false});
  final MatchView view;

  /// One line of names above the bar, for the scorer's screen.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final left = WinPredictor.percent(view);
    if (left == null) return const SizedBox.shrink();
    final right = 100 - left;
    final text = Theme.of(context).textTheme;
    final first = view.first.team.name, second = view.second.team.name;

    Text percent(int n, Color c) => Text('$n%',
        style: (compact ? text.titleSmall : text.titleLarge)
            ?.copyWith(color: c, fontWeight: FontWeight.w700));
    Text name(String n, TextAlign align) => Text(n,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: align,
        style: text.bodySmall);

    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Row(
        children: [
          Expanded(
              flex: left,
              child: Container(
                  height: compact ? 6 : 8, color: AppColors.primary)),
          const SizedBox(width: 2),
          Expanded(
              flex: right,
              child:
                  Container(height: compact ? 6 : 8, color: AppColors.extra)),
        ],
      ),
    );

    return Semantics(
      label: 'Win prediction: $first $left percent, $second $right percent',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: compact
            ? [
                Row(
                  children: [
                    percent(left, AppColors.primary),
                    const SizedBox(width: 6),
                    Expanded(child: name(first, TextAlign.left)),
                    const SizedBox(width: 12),
                    Expanded(child: name(second, TextAlign.right)),
                    const SizedBox(width: 6),
                    percent(right, AppColors.extra),
                  ],
                ),
                const SizedBox(height: 5),
                bar,
              ]
            : [
                Row(
                  children: [
                    Expanded(
                        child: Text('Who will win', style: text.titleMedium)),
                    Text('Prediction', style: text.labelMedium),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    percent(left, AppColors.primary),
                    const Spacer(),
                    percent(right, AppColors.extra),
                  ],
                ),
                Row(
                  children: [
                    Expanded(child: name(first, TextAlign.left)),
                    const SizedBox(width: 12),
                    Expanded(child: name(second, TextAlign.right)),
                  ],
                ),
                const SizedBox(height: 8),
                bar,
              ],
      ),
    );
  }
}
