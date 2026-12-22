import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import '../../models/match.dart';
import '../../providers/match_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../scorecard/scorecard_screen.dart';

/// Match history screen with filters and match cards.
class MatchHistoryScreen extends StatefulWidget {
  const MatchHistoryScreen({super.key});

  @override
  State<MatchHistoryScreen> createState() => _MatchHistoryScreenState();
}

class _MatchHistoryScreenState extends State<MatchHistoryScreen> {
  String _selectedFilter = 'All';

  static const _filters = ['All', 'Completed', 'In Progress', 'Tournament', 'Random'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MatchProvider>().loadAllMatches();
    });
  }

  List<CricketMatch> _applyFilter(List<CricketMatch> matches) {
    switch (_selectedFilter) {
      case 'Completed':
        return matches.where((m) => m.isMatchComplete).toList();
      case 'In Progress':
        return matches.where((m) => !m.isMatchComplete).toList();
      case 'Tournament':
        return matches
            .where((m) => m.matchType == MatchType.tournament)
            .toList();
      case 'Random':
        return matches
            .where((m) => m.matchType == MatchType.random)
            .toList();
      default:
        return matches;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final matchProvider = context.watch<MatchProvider>();
    final allMatches = matchProvider.matches;
    final filtered = _applyFilter(allMatches);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Match History'),
      ),
      body: Column(
        children: [
          // Filter chips
          _buildFilterChips(context),

          // Match list
          Expanded(
            child: filtered.isEmpty
                ? _buildEmptyState(context)
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: filtered.length,
                    itemBuilder: (_, i) =>
                        _buildMatchCard(context, filtered[i]),
                  ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Filter chips
  // ---------------------------------------------------------------------------

  Widget _buildFilterChips(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: _filters.map((filter) {
          final isSelected = _selectedFilter == filter;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              label: Text(filter),
              selected: isSelected,
              onSelected: (v) {
                setState(() => _selectedFilter = filter);
              },
              selectedColor: AppColors.primary,
              checkmarkColor: Colors.white,
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : null,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                fontSize: 13,
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Match card
  // ---------------------------------------------------------------------------

  Widget _buildMatchCard(BuildContext context, CricketMatch match) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final dateFormat = DateFormat('dd MMM yyyy, hh:mm a');

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: InkWell(
        borderRadius: AppTheme.cardBorderRadius,
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ScorecardScreen(match: match),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top row: match type badge + date
              Row(
                children: [
                  _buildTypeBadge(context, match),
                  const Spacer(),
                  Text(
                    dateFormat.format(match.createdAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isDark
                          ? AppColors.textTertiaryDark
                          : AppColors.textTertiaryLight,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Team 1
              _buildTeamRow(context, match, match.team1, isTeam1: true),
              const SizedBox(height: 6),

              // Team 2
              _buildTeamRow(context, match, match.team2, isTeam1: false),

              // Result
              if (match.result != null) ...[
                const SizedBox(height: 8),
                Text(
                  match.result!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],

              // Resume button for incomplete matches
              if (!match.isMatchComplete) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _resumeMatch(context, match),
                    icon: const Icon(Icons.play_arrow_rounded, size: 16),
                    label: const Text('Resume'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: AppColors.accent,
                      side: BorderSide(
                          color: AppColors.accent.withValues(alpha: 0.5)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTypeBadge(BuildContext context, CricketMatch match) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isTournament = match.matchType == MatchType.tournament;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isTournament
            ? AppColors.accent.withValues(alpha: 0.15)
            : AppColors.info.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isTournament
                ? Icons.emoji_events_rounded
                : Icons.sports_cricket_rounded,
            size: 12,
            color: isTournament ? AppColors.accent : AppColors.info,
          ),
          const SizedBox(width: 4),
          Text(
            isTournament ? 'Tournament' : 'Random',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: isTournament ? AppColors.accent : AppColors.info,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeamRow(BuildContext context, CricketMatch match,
      dynamic team, {required bool isTeam1}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isWinner = match.winnerTeamId == team.id;
    final bool battedFirst = match.battingTeam?.id == team.id;

    String score = '';
    if (battedFirst && match.innings1Status != InningsStatus.notStarted) {
      final o = match.innings1Overs;
      score = '${match.innings1Runs}/${match.innings1Wickets} '
          '(${o ~/ 6}.${o % 6})';
    } else if (!battedFirst &&
        match.innings2Status != InningsStatus.notStarted) {
      final o = match.innings2Overs;
      score = '${match.innings2Runs}/${match.innings2Wickets} '
          '(${o ~/ 6}.${o % 6})';
    }

    return Row(
      children: [
        // Win indicator
        Container(
          width: 4,
          height: 20,
          margin: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            color: isWinner ? AppColors.success : Colors.transparent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Expanded(
          child: Text(
            team.name,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: isWinner ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        if (score.isNotEmpty)
          Text(
            score,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: isWinner ? FontWeight.w700 : FontWeight.w500,
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
          ),
      ],
    );
  }

  void _resumeMatch(BuildContext context, CricketMatch match) {
    // Load match and navigate to scoring screen
    context.read<MatchProvider>().loadMatch(match.id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            'Resuming ${match.team1.name} vs ${match.team2.name}'),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Empty state
  // ---------------------------------------------------------------------------

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.history_rounded,
            size: 64,
            color: theme.iconTheme.color?.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 16),
          Text(
            'No matches found',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.brightness == Brightness.dark
                  ? AppColors.textTertiaryDark
                  : AppColors.textTertiaryLight,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _selectedFilter != 'All'
                ? 'Try changing the filter'
                : 'Start a match to see it here',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.brightness == Brightness.dark
                  ? AppColors.textTertiaryDark
                  : AppColors.textTertiaryLight,
            ),
          ),
        ],
      ),
    );
  }
}
