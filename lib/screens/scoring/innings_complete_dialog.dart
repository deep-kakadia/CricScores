import 'package:flutter/material.dart';

import '../../models/match.dart';
import '../../theme/app_colors.dart';

/// Shown when an innings ends. Displays a summary and prompts the user to
/// either start the second innings or view the final match result.
class InningsCompleteDialog extends StatelessWidget {
  final CricketMatch match;

  const InningsCompleteDialog({
    super.key,
    required this.match,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isMatchOver = match.isMatchComplete;
    final isFirstInnings = match.currentInnings == 1 ||
        match.innings2Status == InningsStatus.notStarted;

    final battingTeamName = match.battingTeam?.name ?? 'Batting Team';

    final int runs;
    final int wickets;
    final int ballsBowled;
    if (isFirstInnings && !isMatchOver) {
      runs = match.innings1Runs;
      wickets = match.innings1Wickets;
      ballsBowled = match.innings1Overs;
    } else {
      runs = match.innings2Runs;
      wickets = match.innings2Wickets;
      ballsBowled = match.innings2Overs;
    }

    final overs = ballsBowled ~/ 6;
    final balls = ballsBowled % 6;
    final oversStr = balls == 0 ? '$overs' : '$overs.$balls';

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 24),

            // Icon
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isMatchOver
                    ? AppColors.accent.withOpacity(0.15)
                    : AppColors.primary.withOpacity(0.15),
              ),
              child: Icon(
                isMatchOver ? Icons.emoji_events : Icons.flag,
                size: 32,
                color: isMatchOver ? AppColors.accent : AppColors.primary,
              ),
            ),
            const SizedBox(height: 16),

            // Title
            Text(
              isMatchOver ? 'Match Complete!' : 'Innings Complete!',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),

            // Score summary card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.cardDarkElevated
                    : AppColors.cardLightElevated,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Text(
                    battingTeamName,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '$runs/$wickets',
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'in $oversStr overs',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),

                  if (isMatchOver && !isFirstInnings) ...[
                    const SizedBox(height: 16),
                    Divider(
                      color:
                          isDark ? AppColors.dividerDark : AppColors.dividerLight,
                    ),
                    const SizedBox(height: 12),

                    // Show both innings scores
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _inningsColumn(
                          context,
                          '1st Innings',
                          '${match.innings1Runs}/${match.innings1Wickets}',
                          isDark,
                        ),
                        Container(
                          width: 1,
                          height: 40,
                          color: isDark
                              ? AppColors.dividerDark
                              : AppColors.dividerLight,
                        ),
                        _inningsColumn(
                          context,
                          '2nd Innings',
                          '${match.innings2Runs}/${match.innings2Wickets}',
                          isDark,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            // Match result
            if (isMatchOver && match.result != null) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.accent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.accent.withOpacity(0.3),
                  ),
                ),
                child: Text(
                  match.result!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.accentDark,
                  ),
                ),
              ),
            ],

            // Tied match info
            if (isMatchOver &&
                match.innings1Runs == match.innings2Runs &&
                !match.isSuperOver) ...[
              const SizedBox(height: 12),
              Text(
                'The match is tied!',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.warning,
                ),
              ),
            ],

            const SizedBox(height: 24),

            // Action buttons
            if (isMatchOver)
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () =>
                      Navigator.of(context).pop('match_complete'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'View Scorecard',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              )
            else ...[
              // Target info for 2nd innings
              if (isFirstInnings)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    'Target: ${match.innings1Runs + 1}',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () =>
                      Navigator.of(context).pop('start_second_innings'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Start 2nd Innings',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _inningsColumn(
    BuildContext context,
    String label,
    String score,
    bool isDark,
  ) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          score,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
