import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/match.dart';
import '../../models/team.dart';
import '../../models/tournament.dart';
import '../../providers/tournament_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../scorecard/scorecard_screen.dart';

/// Standalone points table screen with per-group tables and team drill-down.
class PointsTableScreen extends StatefulWidget {
  final String tournamentId;

  const PointsTableScreen({super.key, required this.tournamentId});

  @override
  State<PointsTableScreen> createState() => _PointsTableScreenState();
}

class _PointsTableScreenState extends State<PointsTableScreen> {
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await context
          .read<TournamentProvider>()
          .loadTournament(widget.tournamentId);
      if (mounted) setState(() => _isLoading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TournamentProvider>();
    final tournament = provider.currentTournament;

    if (_isLoading || tournament == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Points Table')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final hasCompleted = tournament.matches.any((m) => m.isMatchComplete);

    if (!hasCompleted) {
      return Scaffold(
        appBar: AppBar(title: Text(tournament.name)),
        body: _buildEmptyState(context),
      );
    }

    final sortedGroupNames = tournament.groups.keys.toList()..sort();

    return Scaffold(
      appBar: AppBar(
        title: Text('${tournament.name} - Points Table'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Per-group tables
            if (sortedGroupNames.isNotEmpty)
              for (final groupName in sortedGroupNames) ...[
                _buildGroupTable(
                    context, groupName, provider, tournament),
                const SizedBox(height: 16),
              ],

            // Legacy: no groups
            if (sortedGroupNames.isEmpty)
              _buildLegacyTable(context, provider, tournament),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Group Table
  // ---------------------------------------------------------------------------

  Widget _buildGroupTable(BuildContext context, String groupName,
      TournamentProvider provider, Tournament tournament) {
    final theme = Theme.of(context);
    final table = provider.getGroupPointsTable(groupName);

    if (table.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Group header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppTheme.cardRadius),
              ),
            ),
            child: Text(
              groupName,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),

          // Header row
          _buildHeader(context),
          const Divider(height: 1),

          // Team rows
          ...table.asMap().entries.map((entry) {
            final idx = entry.key;
            final team = entry.value;
            return _buildRow(
              context,
              team,
              idx + 1,
              isQualifier: idx < tournament.qualifyPerGroup,
              isEven: idx % 2 == 0,
              matches: tournament.matches,
            );
          }),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Legacy Table (no groups)
  // ---------------------------------------------------------------------------

  Widget _buildLegacyTable(BuildContext context, TournamentProvider provider,
      Tournament tournament) {
    final table = provider.getPointsTable();

    return Card(
      child: Column(
        children: [
          _buildHeader(context),
          const Divider(height: 1),
          ...table.asMap().entries.map((entry) {
            final idx = entry.key;
            final team = entry.value;
            return _buildRow(
              context,
              team,
              idx + 1,
              isQualifier: idx < 2,
              isEven: idx % 2 == 0,
              matches: tournament.matches,
            );
          }),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Header
  // ---------------------------------------------------------------------------

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.w700,
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      child: Row(
        children: [
          SizedBox(width: 24, child: Text('#', style: style)),
          Expanded(flex: 3, child: Text('Team', style: style)),
          SizedBox(
              width: 26,
              child:
                  Text('P', style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 26,
              child:
                  Text('W', style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 26,
              child:
                  Text('L', style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 26,
              child:
                  Text('T', style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 26,
              child:
                  Text('NR', style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 30,
              child:
                  Text('Pts', style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 56,
              child:
                  Text('NRR', style: style, textAlign: TextAlign.center)),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Row
  // ---------------------------------------------------------------------------

  Widget _buildRow(BuildContext context, Team team, int position,
      {bool isQualifier = false,
      bool isEven = false,
      required List<CricketMatch> matches}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final style = theme.textTheme.bodySmall;

    return InkWell(
      onTap: () => _showTeamDetails(context, team, matches),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: isQualifier
              ? AppColors.success.withValues(alpha: isDark ? 0.12 : 0.06)
              : (isEven
                  ? (isDark
                      ? AppColors.cardDarkElevated.withValues(alpha: 0.3)
                      : AppColors.cardLightElevated.withValues(alpha: 0.5))
                  : null),
          border: isQualifier
              ? Border(
                  left: BorderSide(color: AppColors.success, width: 3))
              : null,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Text(
                '$position',
                style: style?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Expanded(
              flex: 3,
              child: Text(
                team.name,
                style: style?.copyWith(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(
                width: 26,
                child: Text('${team.matchesPlayed}',
                    style: style, textAlign: TextAlign.center)),
            SizedBox(
                width: 26,
                child: Text('${team.wins}',
                    style: style, textAlign: TextAlign.center)),
            SizedBox(
                width: 26,
                child: Text('${team.losses}',
                    style: style, textAlign: TextAlign.center)),
            SizedBox(
                width: 26,
                child: Text('${team.ties}',
                    style: style, textAlign: TextAlign.center)),
            SizedBox(
                width: 26,
                child: Text('${team.noResults}',
                    style: style, textAlign: TextAlign.center)),
            SizedBox(
              width: 30,
              child: Text(
                '${team.points}',
                style: style?.copyWith(fontWeight: FontWeight.w800),
                textAlign: TextAlign.center,
              ),
            ),
            SizedBox(
              width: 56,
              child: Text(
                team.nrr >= 0
                    ? '+${team.nrr.toStringAsFixed(3)}'
                    : team.nrr.toStringAsFixed(3),
                style: style?.copyWith(
                  color: team.nrr >= 0 ? AppColors.success : AppColors.error,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Team details bottom sheet
  // ---------------------------------------------------------------------------

  void _showTeamDetails(
      BuildContext context, Team team, List<CricketMatch> allMatches) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final teamMatches = allMatches
        .where(
            (m) => m.team1.id == team.id || m.team2.id == team.id)
        .toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.bottomSheetRadius),
        ),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.3,
          maxChildSize: 0.85,
          expand: false,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.dividerDark
                            : AppColors.dividerLight,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Team name and stats
                  Text(
                    team.name,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'P: ${team.matchesPlayed}  W: ${team.wins}  L: ${team.losses}  '
                    'T: ${team.ties}  Pts: ${team.points}  '
                    'NRR: ${team.nrr >= 0 ? "+" : ""}${team.nrr.toStringAsFixed(3)}',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 8),

                  Text(
                    'Matches',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),

                  Expanded(
                    child: teamMatches.isEmpty
                        ? Center(
                            child: Text(
                              'No matches yet',
                              style: theme.textTheme.bodySmall,
                            ),
                          )
                        : ListView.builder(
                            controller: scrollController,
                            itemCount: teamMatches.length,
                            itemBuilder: (_, i) {
                              final match = teamMatches[i];
                              final opponent = match.team1.id == team.id
                                  ? match.team2
                                  : match.team1;
                              final won = match.winnerTeamId == team.id;
                              final lost = match.isMatchComplete &&
                                  match.winnerTeamId != null &&
                                  match.winnerTeamId != team.id;

                              return ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: CircleAvatar(
                                  radius: 14,
                                  backgroundColor: won
                                      ? AppColors.success
                                      : (lost
                                          ? AppColors.error
                                          : (isDark
                                              ? AppColors.cardDarkElevated
                                              : AppColors.cardLightElevated)),
                                  child: Text(
                                    won
                                        ? 'W'
                                        : (lost
                                            ? 'L'
                                            : (match.isMatchComplete
                                                ? 'T'
                                                : '-')),
                                    style: TextStyle(
                                      color: won || lost
                                          ? Colors.white
                                          : null,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  'vs ${opponent.name}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: match.result != null
                                    ? Text(
                                        match.result!,
                                        style: theme.textTheme.labelSmall,
                                      )
                                    : const Text('Not yet played'),
                                onTap: match.isMatchComplete
                                    ? () {
                                        Navigator.pop(ctx);
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                ScorecardScreen(match: match),
                                          ),
                                        );
                                      }
                                    : null,
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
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
            Icons.table_chart_outlined,
            size: 64,
            color: theme.iconTheme.color?.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 16),
          Text(
            'No matches played yet',
            style: theme.textTheme.bodyMedium?.copyWith(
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
