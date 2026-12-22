import 'package:flutter/material.dart';

import '../../models/ball.dart';
import '../../models/match.dart';
import '../../theme/app_colors.dart';

/// Result of the super over dialog.
enum SuperOverDecision {
  playSuperOver,
  boundaryCount,
  declareTied,
}

/// Outcome of the boundary count analysis.
enum _BoundaryOutcome {
  team1Wins,
  team2Wins,
  noBoundariesEither, // neither team hit a boundary — ask user what to do
  stillTied,          // all tiebreakers exhausted, still equal
}

/// Shown when a match ends in a tie (or a super over ends in a tie).
///
/// Offers two options:
/// 1. Play a Super Over
/// 2. Decide by boundary count
///
/// Boundary count tiebreaker order:
///   1. Total boundaries (4s + 6s) — more wins
///   2. Total sixes only — more wins
///   3. First boundary hit earlier (by over.ball number) — that team wins
///   4. Neither team hit any boundary — ask: Super Over or Declare Tied
class SuperOverDialog extends StatefulWidget {
  final CricketMatch match;

  /// Whether the super over option is enabled in the match config.
  final bool superOverEnabled;

  const SuperOverDialog({
    super.key,
    required this.match,
    this.superOverEnabled = true,
  });

  @override
  State<SuperOverDialog> createState() => _SuperOverDialogState();
}

class _SuperOverDialogState extends State<SuperOverDialog> {
  bool _showBoundaryComparison = false;

  // ---------------------------------------------------------------------------
  // Boundary stats helpers
  // ---------------------------------------------------------------------------

  /// Counts only genuine boundary hits — excludes wides, no-balls, leg-byes,
  /// and byes so extras-boosted boundaries are not counted.
  static bool _isBoundaryBall(Ball b) =>
      !b.isWide && !b.isNoBall && !b.isLegBye && !b.isBye &&
      (b.baseRuns == 4 || b.baseRuns == 6);

  static bool _isSixBall(Ball b) =>
      !b.isWide && !b.isNoBall && !b.isLegBye && !b.isBye && b.baseRuns == 6;

  int get _team1Fours =>
      widget.match.innings1Balls.where((b) => _isBoundaryBall(b) && b.baseRuns == 4).length;
  int get _team1Sixes =>
      widget.match.innings1Balls.where(_isSixBall).length;
  int get _team1Boundaries => _team1Fours + _team1Sixes;

  int get _team2Fours =>
      widget.match.innings2Balls.where((b) => _isBoundaryBall(b) && b.baseRuns == 4).length;
  int get _team2Sixes =>
      widget.match.innings2Balls.where(_isSixBall).length;
  int get _team2Boundaries => _team2Fours + _team2Sixes;

  /// Returns the over.ball index of the first boundary in [balls], or null if
  /// no boundary was hit. Lower value = earlier in the innings.
  int? _firstBoundaryIndex(List<Ball> balls) {
    for (final b in balls) {
      if (_isBoundaryBall(b)) {
        // Encode as overNumber * 10 + ballNumber so we can compare integers.
        return b.overNumber * 10 + b.ballNumber;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Tiebreaker resolution
  // ---------------------------------------------------------------------------

  _BoundaryOutcome get _outcome {
    final t1 = _team1Boundaries;
    final t2 = _team2Boundaries;

    // Step 1: total boundaries.
    if (t1 != t2) return t1 > t2 ? _BoundaryOutcome.team1Wins : _BoundaryOutcome.team2Wins;

    // Step 2: sixes only.
    final s1 = _team1Sixes;
    final s2 = _team2Sixes;
    if (s1 != s2) return s1 > s2 ? _BoundaryOutcome.team1Wins : _BoundaryOutcome.team2Wins;

    // Step 3: who hit first boundary earlier.
    final fb1 = _firstBoundaryIndex(widget.match.innings1Balls);
    final fb2 = _firstBoundaryIndex(widget.match.innings2Balls);

    if (fb1 == null && fb2 == null) {
      // Neither team hit a boundary — special case.
      return _BoundaryOutcome.noBoundariesEither;
    }
    if (fb1 == null) return _BoundaryOutcome.team2Wins; // team2 hit at least one
    if (fb2 == null) return _BoundaryOutcome.team1Wins; // team1 hit at least one

    if (fb1 != fb2) return fb1 < fb2 ? _BoundaryOutcome.team1Wins : _BoundaryOutcome.team2Wins;

    // All checks exhausted — still tied (extremely unlikely).
    return _BoundaryOutcome.stillTied;
  }

  /// Returns the winner name when a winner is determined, otherwise null.
  String? get _winnerName {
    // At end of 2nd innings: bowlingTeam batted first (innings1), battingTeam batted second (innings2).
    final team1Name = widget.match.bowlingTeam?.name ?? 'Team 1'; // innings1 batting team
    final team2Name = widget.match.battingTeam?.name ?? 'Team 2'; // innings2 batting team
    switch (_outcome) {
      case _BoundaryOutcome.team1Wins:
        return team1Name;
      case _BoundaryOutcome.team2Wins:
        return team2Name;
      default:
        return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // At end of 2nd innings: bowlingTeam batted first (innings1), battingTeam batted second (innings2).
    final firstBattingName = widget.match.bowlingTeam?.name ?? 'Team 1';
    final secondBattingName = widget.match.battingTeam?.name ?? 'Team 2';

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
            // Handle bar
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 24),

            // Tied icon
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.warning.withOpacity(0.15),
              ),
              child: const Icon(
                Icons.balance,
                size: 36,
                color: AppColors.warning,
              ),
            ),
            const SizedBox(height: 16),

            Text(
              widget.match.isSuperOver
                  ? 'SUPER OVER TIED!'
                  : 'MATCH TIED!',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.warning,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Both teams scored ${widget.match.innings1Runs} runs',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 24),

            if (_showBoundaryComparison) ...[
              _buildBoundaryPanel(
                  context, isDark, theme, firstBattingName, secondBattingName),
              const SizedBox(height: 20),
              _buildBoundaryActions(context),
            ] else ...[
              _buildInitialChoices(context),
            ],
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Boundary comparison panel
  // ---------------------------------------------------------------------------

  Widget _buildBoundaryPanel(
    BuildContext context,
    bool isDark,
    ThemeData theme,
    String firstBattingName,
    String secondBattingName,
  ) {
    final outcome = _outcome;
    final t1 = _team1Boundaries;
    final t2 = _team2Boundaries;
    final s1 = _team1Sixes;
    final s2 = _team2Sixes;
    final f1 = _team1Fours;
    final f2 = _team2Fours;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDarkElevated : AppColors.cardLightElevated,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            'Boundary Count',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),

          // Team name headers
          Row(
            children: [
              Expanded(
                child: Text(
                  firstBattingName,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: outcome == _BoundaryOutcome.team1Wins
                        ? AppColors.success
                        : null,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(width: 40),
              Expanded(
                child: Text(
                  secondBattingName,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: outcome == _BoundaryOutcome.team2Wins
                        ? AppColors.success
                        : null,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Totals row
          _boundaryRow(theme, isDark,
              label: 'Total (4s+6s)',
              v1: t1,
              v2: t2,
              highlight: t1 != t2),

          const SizedBox(height: 8),

          // Sixes row
          _boundaryRow(theme, isDark,
              label: 'Sixes',
              v1: s1,
              v2: s2,
              highlight: t1 == t2 && s1 != s2),

          const SizedBox(height: 8),

          // Fours row
          _boundaryRow(theme, isDark,
              label: 'Fours',
              v1: f1,
              v2: f2,
              highlight: false),

          const SizedBox(height: 16),

          // Result label
          _buildOutcomeChip(theme, outcome, firstBattingName, secondBattingName),
        ],
      ),
    );
  }

  Widget _boundaryRow(
    ThemeData theme,
    bool isDark, {
    required String label,
    required int v1,
    required int v2,
    required bool highlight,
  }) {
    final labelColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final defaultColor = isDark ? Colors.white : Colors.black87;
    final c1 = highlight && v1 > v2 ? AppColors.success : defaultColor;
    final c2 = highlight && v2 > v1 ? AppColors.success : defaultColor;

    return Row(
      children: [
        Expanded(
          child: Text(
            '$v1',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: c1,
            ),
          ),
        ),
        SizedBox(
          width: 80,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: labelColor),
          ),
        ),
        Expanded(
          child: Text(
            '$v2',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: c2,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOutcomeChip(
    ThemeData theme,
    _BoundaryOutcome outcome,
    String firstName,
    String secondName,
  ) {
    switch (outcome) {
      case _BoundaryOutcome.team1Wins:
        return _resultChip(theme, '$firstName wins by boundary count!', AppColors.success);
      case _BoundaryOutcome.team2Wins:
        return _resultChip(theme, '$secondName wins by boundary count!', AppColors.success);
      case _BoundaryOutcome.noBoundariesEither:
        return _resultChip(
            theme, 'No boundaries hit by either team!', AppColors.warning);
      case _BoundaryOutcome.stillTied:
        return _resultChip(
            theme, 'Boundary count still tied!', AppColors.warning);
    }
  }

  Widget _resultChip(ThemeData theme, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Boundary panel action buttons
  // ---------------------------------------------------------------------------

  Widget _buildBoundaryActions(BuildContext context) {
    final outcome = _outcome;
    final winner = _winnerName;

    if (winner != null) {
      // Clear winner — confirm result.
      return SizedBox(
        width: double.infinity,
        height: 52,
        child: ElevatedButton(
          onPressed: () =>
              Navigator.of(context).pop(SuperOverDecision.boundaryCount),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.success,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14)),
          ),
          child: const Text(
            'Confirm Result',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
      );
    }

    // No winner — either noBoundariesEither or stillTied.
    // Show: "Play Super Over" and "Declare Match Tied".
    return Column(
      children: [
        if (outcome == _BoundaryOutcome.noBoundariesEither)
          Text(
            'Choose how to resolve the tie:',
            style: TextStyle(
              color: AppColors.warning,
              fontWeight: FontWeight.w600,
            ),
          ),
        const SizedBox(height: 12),
        if (widget.superOverEnabled)
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: () =>
                  Navigator.of(context).pop(SuperOverDecision.playSuperOver),
              icon: const Icon(Icons.sports_cricket),
              label: const Text(
                'Play Super Over',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: OutlinedButton.icon(
            onPressed: () =>
                Navigator.of(context).pop(SuperOverDecision.declareTied),
            icon: const Icon(Icons.handshake_outlined),
            label: const Text(
              'Declare Match Tied',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.warning,
              side: const BorderSide(color: AppColors.warning),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Initial choice buttons (before boundary comparison is shown)
  // ---------------------------------------------------------------------------

  Widget _buildInitialChoices(BuildContext context) {
    return Column(
      children: [
        if (widget.superOverEnabled) ...[
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: () =>
                  Navigator.of(context).pop(SuperOverDecision.playSuperOver),
              icon: const Icon(Icons.sports_cricket),
              label: const Text(
                'Play Super Over',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        SizedBox(
          width: double.infinity,
          height: 52,
          child: OutlinedButton.icon(
            onPressed: () {
              setState(() {
                _showBoundaryComparison = true;
              });
            },
            icon: const Icon(Icons.compare_arrows),
            label: const Text(
              'Decide by Boundary Count',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
      ],
    );
  }
}
