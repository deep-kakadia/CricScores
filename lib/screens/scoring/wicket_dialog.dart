import 'package:flutter/material.dart';

import '../../models/ball.dart';
import '../../models/player.dart';
import '../../theme/app_colors.dart';

/// Data returned from the wicket dialog.
class WicketResult {
  final WicketType wicketType;
  final String outBatsmanId;
  final String? caughtById;
  final String? runOutById;

  const WicketResult({
    required this.wicketType,
    required this.outBatsmanId,
    this.caughtById,
    this.runOutById,
  });
}

/// A multi-step bottom sheet that collects wicket details.
///
/// Step 1 -- choose the wicket type.
/// Step 2 -- (Caught / Run Out) choose the fielder.
/// Step 3 -- (Run Out only) choose which batsman is out.
class WicketDialog extends StatefulWidget {
  /// The bowling team's playing XI -- used for fielder selection.
  final List<Player> fieldingTeam;

  /// The two batsmen currently at the crease.
  final Player striker;
  /// Null in Last Man Standing, where one batsman bats alone.
  final Player? nonStriker;

  /// Whether the current ball is a free hit (only run-out and stumped allowed).
  final bool isFreeHit;

  /// Whether the current ball is a wide (only run-out, stumped, hit-wicket allowed).
  final bool isWide;

  /// Whether the current ball is a no-ball (only run-out allowed).
  final bool isNoBall;

  const WicketDialog({
    super.key,
    required this.fieldingTeam,
    required this.striker,
    this.nonStriker,
    this.isFreeHit = false,
    this.isWide = false,
    this.isNoBall = false,
  });

  @override
  State<WicketDialog> createState() => _WicketDialogState();
}

class _WicketDialogState extends State<WicketDialog> {
  int _step = 1;
  WicketType? _selectedType;
  String? _selectedFielderId;
  String? _outBatsmanId;

  List<WicketType> get _availableTypes {
    // No-ball: only run-out is legal.
    if (widget.isNoBall) {
      return [WicketType.runOut];
    }
    // Free-hit: run-out and stumped are the only dismissals allowed.
    if (widget.isFreeHit) {
      return [WicketType.runOut, WicketType.stumped];
    }
    // Wide: run-out, stumped and hit-wicket are allowed.
    if (widget.isWide) {
      return [
        WicketType.runOut,
        WicketType.stumped,
        WicketType.hitWicket,
      ];
    }
    // Normal delivery: all wicket types.
    return [
      WicketType.bowled,
      WicketType.caught,
      WicketType.runOut,
      WicketType.lbw,
      WicketType.stumped,
      WicketType.hitWicket,
    ];
  }

  String? get _restrictionMessage {
    if (widget.isNoBall) {
      return 'NO BALL -- Only Run Out is allowed';
    }
    if (widget.isFreeHit) {
      return 'FREE HIT -- Only Run Out / Stumped allowed';
    }
    if (widget.isWide) {
      return 'WIDE -- Only Run Out / Stumped / Hit Wicket allowed';
    }
    return null;
  }

  String _wicketTypeLabel(WicketType type) {
    switch (type) {
      case WicketType.bowled:
        return 'Bowled';
      case WicketType.caught:
        return 'Caught';
      case WicketType.runOut:
        return 'Run Out';
      case WicketType.lbw:
        return 'LBW';
      case WicketType.stumped:
        return 'Stumped';
      case WicketType.hitWicket:
        return 'Hit Wicket';
      case WicketType.retiredHurt:
        return 'Retired Hurt';
      case WicketType.retiredOut:
        return 'Retired Out';
    }
  }

  IconData _wicketTypeIcon(WicketType type) {
    switch (type) {
      case WicketType.bowled:
        return Icons.sports_cricket;
      case WicketType.caught:
        return Icons.pan_tool;
      case WicketType.runOut:
        return Icons.directions_run;
      case WicketType.lbw:
        return Icons.block;
      case WicketType.stumped:
        return Icons.back_hand;
      case WicketType.hitWicket:
        return Icons.warning_amber;
      default:
        return Icons.sports_cricket;
    }
  }

  bool get _needsFielder =>
      _selectedType == WicketType.caught ||
      _selectedType == WicketType.runOut ||
      _selectedType == WicketType.stumped;

  bool get _needsBatsmanChoice => _selectedType == WicketType.runOut;

  void _onTypeSelected(WicketType type) {
    setState(() {
      _selectedType = type;
      if (_needsFielder) {
        _step = 2;
      } else if (_needsBatsmanChoice) {
        _step = 3;
      } else {
        // Bowled, LBW, Hit Wicket -- striker is always out.
        _outBatsmanId = widget.striker.id;
        _finish();
      }
    });
  }

  void _onFielderSelected(String fielderId) {
    setState(() {
      _selectedFielderId = fielderId;
      if (_needsBatsmanChoice) {
        _step = 3;
      } else {
        // Caught or Stumped -- striker is always out.
        _outBatsmanId = widget.striker.id;
        _finish();
      }
    });
  }

  void _onBatsmanSelected(String batsmanId) {
    _outBatsmanId = batsmanId;
    _finish();
  }

  void _finish() {
    final result = WicketResult(
      wicketType: _selectedType!,
      outBatsmanId: _outBatsmanId!,
      caughtById:
          _selectedType == WicketType.caught ? _selectedFielderId : null,
      runOutById:
          _selectedType == WicketType.runOut ? _selectedFielderId : null,
    );
    Navigator.of(context).pop(result);
  }

  void _goBack() {
    setState(() {
      if (_step == 3) {
        _step = _needsFielder ? 2 : 1;
      } else if (_step == 2) {
        _step = 1;
        _selectedFielderId = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle bar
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
                if (_step > 1)
                  IconButton(
                    onPressed: _goBack,
                    icon: const Icon(Icons.arrow_back_ios, size: 20),
                  ),
                Expanded(
                  child: Text(
                    _step == 1
                        ? 'WICKET!'
                        : _step == 2
                            ? 'Select Fielder'
                            : 'Who is Out?',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.wicket,
                    ),
                    textAlign: _step == 1 ? TextAlign.center : TextAlign.left,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          if (_restrictionMessage != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.wicket.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _restrictionMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.wicket,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),

          const SizedBox(height: 8),

          // Content
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: _step == 1
                  ? _buildTypeSelection(theme, isDark)
                  : _step == 2
                      ? _buildFielderSelection(theme, isDark)
                      : _buildBatsmanSelection(theme, isDark),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeSelection(ThemeData theme, bool isDark) {
    return Column(
      children: _availableTypes.map((type) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: isDark ? AppColors.cardDark : AppColors.cardLight,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () => _onTypeSelected(type),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.wicket.withOpacity(0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _wicketTypeIcon(type),
                        color: AppColors.wicket,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      _wicketTypeLabel(type),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.chevron_right,
                      color: isDark
                          ? AppColors.textTertiaryDark
                          : AppColors.textTertiaryLight,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildFielderSelection(ThemeData theme, bool isDark) {
    return Column(
      children: widget.fieldingTeam.map((player) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Material(
            color: isDark ? AppColors.cardDark : AppColors.cardLight,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () => _onFielderSelected(player.id),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: AppColors.primary.withOpacity(0.15),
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
                      child: Text(
                        player.name,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildBatsmanSelection(ThemeData theme, bool isDark) {
    final batsmen = [
      widget.striker,
      if (widget.nonStriker != null) widget.nonStriker!,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Which batsman is run out?',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
          ),
        ),
        ...batsmen.map((player) {
          final isStriker = player.id == widget.striker.id;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: isDark ? AppColors.cardDark : AppColors.cardLight,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: () => _onBatsmanSelected(player.id),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 14),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: AppColors.wicket.withOpacity(0.15),
                        child: Text(
                          player.name.isNotEmpty
                              ? player.name[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            color: AppColors.wicket,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              player.name,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              isStriker ? 'Striker' : 'Non-Striker',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: isDark
                                    ? AppColors.textTertiaryDark
                                    : AppColors.textTertiaryLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${player.runsScored}(${player.ballsFaced})',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}
