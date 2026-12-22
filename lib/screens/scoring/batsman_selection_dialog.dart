import 'package:flutter/material.dart';

import '../../models/player.dart';
import '../../theme/app_colors.dart';

/// Dialog for selecting a new batsman after a wicket falls.
///
/// Shows all available batsmen (yet-to-bat and retired-hurt players).
/// The suggested batsman (based on career strike rate) is highlighted.
class BatsmanSelectionDialog extends StatelessWidget {
  /// Batsmen who are available to come in (yet to bat + retired hurt).
  final List<Player> availableBatsmen;

  /// The suggested batsman (highlighted).
  final Player? suggestedBatsman;

  /// Description shown at the top, e.g. "Select new striker" or
  /// "Select new non-striker".
  final String title;

  const BatsmanSelectionDialog({
    super.key,
    required this.availableBatsmen,
    this.suggestedBatsman,
    this.title = 'Select New Batsman',
  });

  String _statusLabel(PlayerStatus status) {
    switch (status) {
      case PlayerStatus.yetToBat:
        return 'Yet to bat';
      case PlayerStatus.retiredHurt:
        return 'Retired Hurt';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Put the suggested batsman first.
    final sorted = List<Player>.from(availableBatsmen);
    if (suggestedBatsman != null) {
      sorted.sort((a, b) {
        if (a.id == suggestedBatsman!.id) return -1;
        if (b.id == suggestedBatsman!.id) return 1;
        return 0;
      });
    }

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
                const Icon(Icons.person_add, color: AppColors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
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
              'Choose the next batsman to come in.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Batsmen list
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              itemCount: sorted.length,
              itemBuilder: (context, index) {
                final player = sorted[index];
                final isSuggested = suggestedBatsman != null &&
                    player.id == suggestedBatsman!.id;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Material(
                    color: isSuggested
                        ? AppColors.primary.withOpacity(isDark ? 0.2 : 0.08)
                        : isDark
                            ? AppColors.cardDark
                            : AppColors.cardLight,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: () => Navigator.of(context).pop(player),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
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
                                style: const TextStyle(
                                  color: AppColors.primary,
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
                                      if (isSuggested) ...[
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
                                  Text(
                                    _statusLabel(player.status),
                                    style:
                                        theme.textTheme.bodySmall?.copyWith(
                                      color: player.status ==
                                              PlayerStatus.retiredHurt
                                          ? AppColors.warning
                                          : isDark
                                              ? AppColors.textTertiaryDark
                                              : AppColors.textTertiaryLight,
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
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
