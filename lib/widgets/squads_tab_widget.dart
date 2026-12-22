import 'package:flutter/material.dart';

import '../models/match.dart';
import '../models/player.dart';
import '../models/team.dart';
import '../theme/app_colors.dart';

/// Squads tab — shows the playing XI for each team with their derived role.
///
/// Tapping a player navigates to the player profile route. The route is
/// stubbed via `Navigator.pushNamed(context, '/player-profile', arguments: ...)`
/// so apps that haven't wired the route yet will still compile and run.
class SquadsTabWidget extends StatelessWidget {
  final CricketMatch match;

  const SquadsTabWidget({super.key, required this.match});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
      children: [
        _TeamSquadSection(team: match.team1, isDark: isDark),
        const SizedBox(height: 16),
        _TeamSquadSection(team: match.team2, isDark: isDark),
        const SizedBox(height: 24),
      ],
    );
  }
}

// =============================================================================
// Team section
// =============================================================================

class _TeamSquadSection extends StatelessWidget {
  final Team team;
  final bool isDark;

  const _TeamSquadSection({required this.team, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final players = team.playingXI.isNotEmpty ? team.playingXI : team.squad;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(),
          if (players.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No players in this squad.',
                  style: TextStyle(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
              ),
            )
          else
            ...List.generate(players.length, (i) {
              final p = players[i];
              return Column(
                children: [
                  _PlayerRow(
                    player: p,
                    isWicketKeeper: _isLikelyWicketKeeper(p, team, players),
                    isDark: isDark,
                  ),
                  if (i < players.length - 1)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: 16,
                      endIndent: 16,
                      color: isDark
                          ? AppColors.dividerDark
                          : AppColors.dividerLight,
                    ),
                ],
              );
            }),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
      ),
      child: Row(
        children: [
          _AvatarCircle(
            label: team.name,
            backgroundColor: Colors.white,
            textColor: AppColors.primary,
            size: 32,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              team.name,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '${team.playingXI.isNotEmpty ? team.playingXI.length : team.squad.length} players',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Heuristic: if the team has more than one wicket-keeper-style player it's
  /// hard to know without an explicit field; we only mark the player who has
  /// recorded stumpings in their bowling stats — falling back to false. This
  /// is just a hint label; nothing important depends on it.
  bool _isLikelyWicketKeeper(Player p, Team team, List<Player> players) {
    // We don't have an explicit role/wk flag on the Player model. As a
    // best-effort heuristic: if a player has zero balls bowled and a
    // higher-than-average totalCatches count for the team, treat them as the
    // wicket-keeper.
    if (p.totalOversBowled > 0) return false;
    if (players.length < 2) return false;
    final avgCatches = players.fold<int>(0, (a, b) => a + b.totalCatches) /
        players.length;
    return p.totalCatches > avgCatches && p.totalCatches >= 2;
  }
}

// =============================================================================
// Player row
// =============================================================================

class _PlayerRow extends StatelessWidget {
  final Player player;
  final bool isWicketKeeper;
  final bool isDark;

  const _PlayerRow({
    required this.player,
    required this.isWicketKeeper,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final role = _deriveRole(player);
    final roleColor = _roleColor(role);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openPlayerProfile(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          child: Row(
            children: [
              _AvatarCircle(
                label: player.name,
                backgroundColor: _avatarColor(player.name),
                textColor: Colors.white,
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
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.textPrimaryLight,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isWicketKeeper)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.accent
                                    .withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: Text(
                                'wk',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.accentDark,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _careerStatsLine(player),
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: roleColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: roleColor.withValues(alpha: 0.4),
                    width: 1,
                  ),
                ),
                child: Text(
                  role,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: roleColor,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: isDark
                    ? AppColors.textTertiaryDark
                    : AppColors.textTertiaryLight,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _careerStatsLine(Player p) {
    final parts = <String>[];
    if (p.totalRunsScored > 0 || p.totalBallsFaced > 0) {
      parts.add('${p.totalRunsScored} runs');
    }
    if (p.totalWicketsTaken > 0) {
      parts.add('${p.totalWicketsTaken} wkts');
    }
    if (p.totalMatches > 0) {
      parts.add('${p.totalMatches} mat');
    }
    if (parts.isEmpty) return 'No career stats yet';
    return parts.join(' • ');
  }

  /// Simple role heuristic from career stats.
  String _deriveRole(Player p) {
    if (p.totalWicketsTaken > 0 && p.totalRunsScored > 50) return 'All-rounder';
    if (p.totalWicketsTaken > 0) return 'Bowler';
    return 'Batsman';
  }

  Color _roleColor(String role) {
    switch (role) {
      case 'All-rounder':
        return AppColors.six; // purple
      case 'Bowler':
        return AppColors.four; // blue
      case 'Keeper':
        return AppColors.accentDark;
      default:
        return AppColors.success;
    }
  }

  void _openPlayerProfile(BuildContext context) {
    Navigator.pushNamed(context, '/player-profile', arguments: player);
  }
}

// =============================================================================
// Avatar helper
// =============================================================================

class _AvatarCircle extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color textColor;
  final double size;

  const _AvatarCircle({
    required this.label,
    required this.backgroundColor,
    required this.textColor,
    this.size = 36,
  });

  @override
  Widget build(BuildContext context) {
    final ch = label.isNotEmpty ? label.trim()[0].toUpperCase() : '?';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.15),
          width: 1,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        ch,
        style: TextStyle(
          color: textColor,
          fontSize: size * 0.45,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// =============================================================================
// Avatar color from name (deterministic)
// =============================================================================

const _avatarPalette = <Color>[
  Color(0xFF1E88E5),
  Color(0xFF8E24AA),
  Color(0xFFD81B60),
  Color(0xFFE53935),
  Color(0xFFF4511E),
  Color(0xFFFB8C00),
  Color(0xFF00897B),
  Color(0xFF43A047),
  Color(0xFF3949AB),
  Color(0xFF6D4C41),
];

Color _avatarColor(String name) {
  if (name.isEmpty) return _avatarPalette[0];
  var hash = 0;
  for (final code in name.codeUnits) {
    hash = (hash * 31 + code) & 0x7fffffff;
  }
  return _avatarPalette[hash % _avatarPalette.length];
}
