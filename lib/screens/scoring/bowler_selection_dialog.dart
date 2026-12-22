import 'package:flutter/material.dart';

import '../../models/player.dart';
import '../../theme/app_colors.dart';

/// Dialog for selecting the next bowler after an over is complete.
///
/// Shows all bowlers from the bowling side. Bowlers who have reached their
/// maximum overs are greyed out, and the bowler who just finished the previous
/// over is also greyed out (consecutive-over rule).
class BowlerSelectionDialog extends StatelessWidget {
  /// Full playing XI of the bowling team.
  final List<Player> bowlingTeam;

  /// The id of the bowler who bowled the previous over (cannot bowl again).
  final String? lastBowlerId;

  /// The suggested bowler (highlighted with a star).
  final Player? suggestedBowler;

  /// Whether the bowler-limit rule is enabled.
  final bool bowlerLimitEnabled;

  /// Maximum overs a single bowler can bowl.
  final int maxOversPerBowler;

  const BowlerSelectionDialog({
    super.key,
    required this.bowlingTeam,
    this.lastBowlerId,
    this.suggestedBowler,
    this.bowlerLimitEnabled = true,
    this.maxOversPerBowler = 4,
  });

  bool _canBowl(Player player) {
    if (player.id == lastBowlerId) return false;
    if (bowlerLimitEnabled && player.oversBowled >= maxOversPerBowler) {
      return false;
    }
    return true;
  }

  String _disabledReason(Player player) {
    if (player.id == lastBowlerId) return 'Bowled last over';
    if (bowlerLimitEnabled && player.oversBowled >= maxOversPerBowler) {
      return 'Max overs reached';
    }
    return '';
  }

  String _formatOvers(double overs) {
    // oversBowled is stored as e.g. 3.4 meaning 3 overs 4 balls
    final whole = overs.truncate();
    final fraction = ((overs - whole) * 10).round();
    return '$whole.$fraction';
  }

  String _economy(Player player) {
    if (player.oversBowled <= 0) return '0.00';
    // Convert overs (3.4 format) to actual overs for economy calculation.
    final whole = player.oversBowled.truncate();
    final balls = ((player.oversBowled - whole) * 10).round();
    final totalOvers = whole + balls / 6.0;
    if (totalOvers <= 0) return '0.00';
    return (player.runsConceded / totalOvers).toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Sort: available bowlers first, then suggested bowler on top.
    final sorted = List<Player>.from(bowlingTeam);
    sorted.sort((a, b) {
      final aCanBowl = _canBowl(a);
      final bCanBowl = _canBowl(b);
      if (aCanBowl && !bCanBowl) return -1;
      if (!aCanBowl && bCanBowl) return 1;
      if (suggestedBowler != null) {
        if (a.id == suggestedBowler!.id) return -1;
        if (b.id == suggestedBowler!.id) return 1;
      }
      return 0;
    });

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                const Icon(Icons.sports, color: AppColors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Select Next Bowler',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Over complete. Choose who bowls next.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Bowler list
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              itemCount: sorted.length,
              itemBuilder: (context, index) {
                final player = sorted[index];
                final canBowl = _canBowl(player);
                final isSuggested =
                    suggestedBowler != null && player.id == suggestedBowler!.id;
                final reason = _disabledReason(player);

                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Opacity(
                    opacity: canBowl ? 1.0 : 0.45,
                    child: Material(
                      color: isSuggested && canBowl
                          ? AppColors.primary.withOpacity(isDark ? 0.2 : 0.08)
                          : isDark
                              ? AppColors.cardDark
                              : AppColors.cardLight,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: canBowl
                            ? () => Navigator.of(context).pop(player)
                            : null,
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 20,
                                backgroundColor:
                                    AppColors.primary.withOpacity(0.15),
                                child: Text(
                                  player.name.isNotEmpty
                                      ? player.name[0].toUpperCase()
                                      : '?',
                                  style: TextStyle(
                                    color: canBowl
                                        ? AppColors.primary
                                        : AppColors.textTertiaryDark,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            player.name,
                                            style: theme.textTheme.bodyLarge
                                                ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (isSuggested && canBowl) ...[
                                          const SizedBox(width: 6),
                                          const Icon(
                                            Icons.star,
                                            size: 16,
                                            color: AppColors.accent,
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    if (canBowl)
                                      Text(
                                        '${_formatOvers(player.oversBowled)} ov  '
                                        '${player.runsConceded} runs  '
                                        '${player.wicketsTaken} wkt  '
                                        'Eco: ${_economy(player)}',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: isDark
                                              ? AppColors.textSecondaryDark
                                              : AppColors.textSecondaryLight,
                                        ),
                                      )
                                    else
                                      Text(
                                        reason,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: AppColors.wicket
                                              .withOpacity(0.8),
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
