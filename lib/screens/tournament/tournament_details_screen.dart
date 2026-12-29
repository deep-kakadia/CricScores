import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../engines/rule_engine.dart';
import '../../models/match.dart';
import '../../models/player.dart';
import '../../models/team.dart';
import '../../models/tournament.dart';
import '../../providers/tournament_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../scorecard/scorecard_screen.dart';
import 'points_table_screen.dart';

/// Tournament overview with Groups & Fixtures, Points Table, Knockouts, and Stats tabs.
class TournamentDetailsScreen extends StatefulWidget {
  final String tournamentId;

  const TournamentDetailsScreen({super.key, required this.tournamentId});

  @override
  State<TournamentDetailsScreen> createState() =>
      _TournamentDetailsScreenState();
}

class _TournamentDetailsScreenState extends State<TournamentDetailsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadTournament();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadTournament() async {
    final provider = context.read<TournamentProvider>();
    await provider.loadTournament(widget.tournamentId);
    if (mounted) setState(() => _isLoading = false);
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TournamentProvider>();
    final tournament = provider.currentTournament;

    if (_isLoading || tournament == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Tournament')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(tournament.name, overflow: TextOverflow.ellipsis),
        actions: [
          if (!tournament.isComplete)
            IconButton(
              icon: const Icon(Icons.check_circle_outline_rounded),
              tooltip: 'Complete Tournament',
              onPressed: () => _completeTournament(provider),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(kTextTabBarHeight),
          child: Material(color: AppColors.card, child: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          tabs: const [
            Tab(text: 'Fixtures'),
            Tab(text: 'Points table'),
            Tab(text: 'Knockouts'),
            Tab(text: 'Stats'),
          ],
        )),
        ),
      ),
      body: Column(
        children: [
          // Status banner
          _buildStatusBanner(context, tournament, provider),

          // Tab content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildGroupsFixturesTab(context, tournament, provider),
                _buildPointsTab(context, tournament, provider),
                _buildKnockoutsTab(context, tournament, provider),
                _buildStatsTab(context, tournament),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Status banner
  // ---------------------------------------------------------------------------

  Widget _buildStatusBanner(
      BuildContext context, Tournament tournament, TournamentProvider provider) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final groupCompleted =
        tournament.matches.where((m) => m.isMatchComplete).length;
    final groupTotal = tournament.matches.length;
    final knockoutCompleted =
        tournament.knockoutMatches.where((m) => m.isMatchComplete).length;
    final knockoutTotal = tournament.knockoutMatches.length;

    final stageDisplay = provider.getStageDisplayName();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: isDark
          ? AppColors.cardDarkElevated
          : AppColors.cardLightElevated,
      child: Row(
        children: [
          Icon(
            tournament.isComplete
                ? Icons.emoji_events_rounded
                : Icons.play_circle_outline_rounded,
            size: 18,
            color: tournament.isComplete ? AppColors.accent : AppColors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stageDisplay,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  knockoutTotal > 0
                      ? '$knockoutCompleted of $knockoutTotal knockout matches played'
                      : '$groupCompleted of $groupTotal group matches played',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
          ),
          Text(
            '${tournament.teams.length} teams',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 1: Groups & Fixtures
  // ---------------------------------------------------------------------------

  Widget _buildGroupsFixturesTab(
      BuildContext context, Tournament tournament, TournamentProvider provider) {
    if (tournament.groups.isEmpty && tournament.matches.isEmpty) {
      return _buildEmptyState(context, 'No fixtures generated yet');
    }

    final sortedGroupNames = tournament.groups.keys.toList()..sort();

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final groupName in sortedGroupNames) ...[
          _buildGroupCard(context, tournament, groupName),
          _buildGroupFixtures(context, tournament, groupName, provider),
          const SizedBox(height: 8),
        ],

        // If no groups but has matches (legacy)
        if (sortedGroupNames.isEmpty && tournament.matches.isNotEmpty) ...[
          _buildLegacyFixtures(context, tournament, provider),
        ],
      ],
    );
  }

  Widget _buildGroupCard(
      BuildContext context, Tournament tournament, String groupName) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final teamIds = tournament.groups[groupName] ?? [];
    final groupTeams = teamIds
        .map((id) => tournament.getTeamById(id))
        .whereType<Team>()
        .toList();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: AppColors.primary.withValues(alpha: isDark ? 0.15 : 0.08),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.group_work_rounded,
                    size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
                Text(
                  groupName,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: groupTeams.map((team) {
                return Chip(
                  label: Text(team.name),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  labelStyle: theme.textTheme.labelSmall,
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroupFixtures(BuildContext context, Tournament tournament,
      String groupName, TournamentProvider provider) {
    final theme = Theme.of(context);
    final groupMatches = tournament.getGroupMatches(groupName);

    if (groupMatches.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Text('No matches in $groupName',
            style: theme.textTheme.bodySmall),
      );
    }

    final upcoming = groupMatches.where((m) => !m.isMatchComplete).toList();
    final completed = groupMatches.where((m) => m.isMatchComplete).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...upcoming.asMap().entries.map((entry) {
          final match = entry.value;
          return _buildMatchCard(context, match, groupName,
              isUpcoming: true);
        }),
        ...completed.asMap().entries.map((entry) {
          final match = entry.value;
          return _buildMatchCard(context, match, groupName,
              isUpcoming: false);
        }),
      ],
    );
  }

  Widget _buildLegacyFixtures(BuildContext context, Tournament tournament,
      TournamentProvider provider) {
    final upcoming =
        tournament.matches.where((m) => !m.isMatchComplete).toList();
    final completed =
        tournament.matches.where((m) => m.isMatchComplete).toList();

    return Column(
      children: [
        ...upcoming.map((match) =>
            _buildMatchCard(context, match, null, isUpcoming: true)),
        ...completed.map((match) =>
            _buildMatchCard(context, match, null, isUpcoming: false)),
      ],
    );
  }

  Widget _buildMatchCard(BuildContext context, CricketMatch match,
      String? groupName,
      {required bool isUpcoming}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: InkWell(
        borderRadius: AppTheme.cardBorderRadius,
        onTap: match.isMatchComplete
            ? () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ScorecardScreen(match: match),
                  ),
                )
            : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (groupName != null)
                Text(
                  groupName,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),

              const SizedBox(height: 4),

              // Teams and scores
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          match.team1.name,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: match.winnerTeamId == match.team1.id
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        if (match.innings1Status != InningsStatus.notStarted)
                          Text(
                            _getTeamScore(match, match.team1),
                            style: theme.textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.cardDarkElevated
                          : AppColors.cardLightElevated,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'vs',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          match.team2.name,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: match.winnerTeamId == match.team2.id
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                          textAlign: TextAlign.end,
                        ),
                        if (match.innings1Status != InningsStatus.notStarted)
                          Text(
                            _getTeamScore(match, match.team2),
                            style: theme.textTheme.bodySmall,
                            textAlign: TextAlign.end,
                          ),
                      ],
                    ),
                  ),
                ],
              ),

              // Result or Play button
              const SizedBox(height: 8),
              if (match.isMatchComplete && match.result != null)
                Text(
                  match.result!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                )
              else if (isUpcoming && !match.isMatchComplete)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _startMatch(match),
                    icon: const Icon(Icons.play_arrow_rounded, size: 16),
                    label: const Text('Play'),
                    style: ElevatedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _getTeamScore(CricketMatch match, Team team) {
    final bool battedFirst =
        RuleEngine.teamThatBattedFirst(match)?.id == team.id;
    if (battedFirst) {
      final overs = match.innings1Overs;
      return '${match.innings1Runs}/${match.innings1Wickets} '
          '(${overs ~/ 6}.${overs % 6})';
    } else {
      if (match.innings2Status == InningsStatus.notStarted) {
        return 'Yet to bat';
      }
      final overs = match.innings2Overs;
      return '${match.innings2Runs}/${match.innings2Wickets} '
          '(${overs ~/ 6}.${overs % 6})';
    }
  }

  void _startMatch(CricketMatch match) {
    // Navigate to playing XI selection with pre-filled match details.
    // The match already exists as a fixture; pass its details along.
    Navigator.of(context).pushNamed(
      '/playing-xi',
      arguments: {
        'team1': match.team1,
        'team2': match.team2,
        'config': match.config,
        'matchType': MatchType.tournament,
        'tournamentId': match.tournamentId ?? widget.tournamentId,
        'existingMatchId': match.id,
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 2: Points Table (per group)
  // ---------------------------------------------------------------------------

  Widget _buildPointsTab(
      BuildContext context, Tournament tournament, TournamentProvider provider) {
    final hasCompletedMatches =
        tournament.matches.any((m) => m.isMatchComplete);

    if (!hasCompletedMatches) {
      return _buildEmptyState(context, 'No matches played yet');
    }

    final sortedGroupNames = tournament.groups.keys.toList()..sort();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Per-group tables
          for (final groupName in sortedGroupNames) ...[
            _buildGroupPointsTable(context, groupName, provider, tournament),
            const SizedBox(height: 16),
          ],

          // If no groups (legacy), show overall table
          if (sortedGroupNames.isEmpty)
            _buildOverallPointsTable(context, provider, tournament),

          // Proceed to knockouts button
          if (tournament.stage == 'group' &&
              provider.areAllGroupMatchesComplete() &&
              tournament.matches.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _proceedToKnockouts(provider),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Proceed to Knockouts'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ),

          // Link to full screen
          Center(
            child: TextButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PointsTableScreen(
                      tournamentId: widget.tournamentId,
                    ),
                  ),
                );
              },
              child: const Text('View Full Points Table'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupPointsTable(BuildContext context, String groupName,
      TournamentProvider provider, Tournament tournament) {
    final theme = Theme.of(context);
    final table = provider.getGroupPointsTable(groupName);

    if (table.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(
                groupName,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
            // Header
            _buildPointsTableHeader(context),
            const Divider(height: 1),

            // Rows
            ...table.asMap().entries.map((entry) {
              final idx = entry.key;
              final team = entry.value;
              final isQualifier = idx < tournament.qualifyPerGroup;
              return _buildPointsTableRow(
                context,
                team,
                idx + 1,
                isQualifier: isQualifier,
                isEven: idx % 2 == 0,
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildOverallPointsTable(BuildContext context,
      TournamentProvider provider, Tournament tournament) {
    final table = provider.getPointsTable();
    if (table.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            _buildPointsTableHeader(context),
            const Divider(height: 1),
            ...table.asMap().entries.map((entry) {
              final idx = entry.key;
              final team = entry.value;
              final isQualifier = idx < 2;
              return _buildPointsTableRow(
                context, team, idx + 1,
                isQualifier: isQualifier,
                isEven: idx % 2 == 0,
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildPointsTableHeader(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.w700,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Row(
        children: [
          SizedBox(width: 20, child: Text('#', style: style)),
          Expanded(flex: 3, child: Text('Team', style: style)),
          SizedBox(
              width: 24,
              child: Text('P',
                  style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 24,
              child: Text('W',
                  style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 24,
              child: Text('L',
                  style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 24,
              child: Text('T',
                  style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 28,
              child: Text('Pts',
                  style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 52,
              child: Text('NRR',
                  style: style, textAlign: TextAlign.center)),
        ],
      ),
    );
  }

  Widget _buildPointsTableRow(BuildContext context, Team team, int position,
      {bool isQualifier = false, bool isEven = false}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final style = theme.textTheme.bodySmall;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: isQualifier
            ? AppColors.success.withValues(alpha: isDark ? 0.1 : 0.05)
            : (isEven
                ? (isDark
                    ? AppColors.cardDarkElevated.withValues(alpha: 0.3)
                    : AppColors.cardLightElevated.withValues(alpha: 0.5))
                : null),
        border: isQualifier
            ? Border(
                left: BorderSide(color: AppColors.success, width: 3),
              )
            : null,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 20,
            child: Text('$position',
                style: style?.copyWith(fontWeight: FontWeight.w600)),
          ),
          Expanded(
            flex: 3,
            child: Text(team.name,
                style: style?.copyWith(fontWeight: FontWeight.w600)),
          ),
          SizedBox(
              width: 24,
              child: Text('${team.matchesPlayed}',
                  style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 24,
              child: Text('${team.wins}',
                  style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 24,
              child: Text('${team.losses}',
                  style: style, textAlign: TextAlign.center)),
          SizedBox(
              width: 24,
              child: Text('${team.ties}',
                  style: style, textAlign: TextAlign.center)),
          SizedBox(
            width: 28,
            child: Text(
              '${team.points}',
              style: style?.copyWith(fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              team.nrr >= 0
                  ? '+${team.nrr.toStringAsFixed(3)}'
                  : team.nrr.toStringAsFixed(3),
              style: style?.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _proceedToKnockouts(TournamentProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Proceed to Knockouts'),
        content: const Text(
            'All group matches are complete. Proceed to the knockout stage?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Proceed')),
        ],
      ),
    );

    if (confirmed == true) {
      await provider.proceedToKnockouts();
      if (mounted) {
        _tabController.animateTo(2); // Switch to Knockouts tab
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Tab 3: Knockouts
  // ---------------------------------------------------------------------------

  Widget _buildKnockoutsTab(
      BuildContext context, Tournament tournament, TournamentProvider provider) {
    if (tournament.stage == 'group') {
      final allDone = provider.areAllGroupMatchesComplete() &&
          tournament.matches.isNotEmpty;
      return _buildEmptyState(
        context,
        allDone
            ? 'Group stage complete. Go to Points Table to proceed to knockouts.'
            : 'Knockout stage not started yet. Complete all group matches first.',
      );
    }

    if (tournament.knockoutMatches.isEmpty) {
      return _buildEmptyState(context, 'No knockout matches generated yet');
    }

    final matchesByStage = provider.getAllKnockoutMatchesByStage();
    final currentStage = tournament.stage;

    // Check if current knockout round is complete and can advance
    final currentRoundMatches = provider.getCurrentKnockoutMatches();
    final currentRoundComplete =
        currentRoundMatches.isNotEmpty &&
        currentRoundMatches.every((m) => m.isMatchComplete);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // Bracket view
        for (final entry in matchesByStage.entries) ...[
          _buildKnockoutStageCard(context, entry.key, entry.value,
              tournament, currentStage),
          const SizedBox(height: 12),
        ],

        // Advance button
        if (currentRoundComplete && currentStage != 'completed')
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _advanceKnockout(provider),
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text(
                  currentStage == 'final'
                      ? 'Complete Tournament'
                      : 'Advance to Next Round',
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ),

        // Winner display
        if (tournament.isComplete && tournament.winnerId != null) ...[
          const SizedBox(height: 16),
          _buildWinnerCard(context, tournament),
        ],
      ],
    );
  }

  Widget _buildKnockoutStageCard(BuildContext context, String stageName,
      List<CricketMatch> matches, Tournament tournament, String currentStage) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Determine if this stage is the active one
    final isActive = _isStageName(stageName, currentStage);

    return Card(
      elevation: isActive ? 2 : 0,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _getStageIcon(stageName),
                  size: 20,
                  color: isActive ? AppColors.primary : (isDark
                      ? AppColors.textTertiaryDark
                      : AppColors.textTertiaryLight),
                ),
                const SizedBox(width: 8),
                Text(
                  stageName,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isActive ? AppColors.primary : null,
                  ),
                ),
                const Spacer(),
                if (isActive)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'LIVE',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // Match cards
            ...matches.asMap().entries.map((entry) {
              final idx = entry.key;
              final match = entry.value;
              return _buildKnockoutMatchCard(
                  context, match, '$stageName ${idx + 1}', isActive);
            }),
          ],
        ),
      ),
    );
  }

  bool _isStageName(String displayName, String currentStage) {
    switch (currentStage) {
      case 'quarterfinal':
        return displayName == 'Quarter Finals';
      case 'semifinal':
        return displayName == 'Semi Finals';
      case 'final':
        return displayName == 'Final';
      default:
        return false;
    }
  }

  IconData _getStageIcon(String stageName) {
    if (stageName.contains('Quarter')) return Icons.looks_4_rounded;
    if (stageName.contains('Semi')) return Icons.looks_two_rounded;
    if (stageName.contains('Final')) return Icons.emoji_events_rounded;
    return Icons.sports_cricket_rounded;
  }

  Widget _buildKnockoutMatchCard(
      BuildContext context, CricketMatch match, String label, bool isActive) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDarkElevated : AppColors.cardLightElevated,
        borderRadius: BorderRadius.circular(8),
        border: match.isMatchComplete
            ? Border.all(color: AppColors.success.withValues(alpha: 0.3))
            : null,
      ),
      child: Column(
        children: [
          // Teams
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      match.team1.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: match.winnerTeamId == match.team1.id
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: match.winnerTeamId == match.team1.id
                            ? AppColors.success
                            : null,
                      ),
                    ),
                    if (match.innings1Status != InningsStatus.notStarted)
                      Text(
                        _getTeamScore(match, match.team1),
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text('vs', style: theme.textTheme.labelSmall),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      match.team2.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: match.winnerTeamId == match.team2.id
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: match.winnerTeamId == match.team2.id
                            ? AppColors.success
                            : null,
                      ),
                      textAlign: TextAlign.end,
                    ),
                    if (match.innings1Status != InningsStatus.notStarted)
                      Text(
                        _getTeamScore(match, match.team2),
                        style: theme.textTheme.bodySmall,
                        textAlign: TextAlign.end,
                      ),
                  ],
                ),
              ),
            ],
          ),

          // Result or Play button
          if (match.isMatchComplete && match.result != null) ...[
            const SizedBox(height: 6),
            Text(
              match.result!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.success,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
          ] else if (isActive && !match.isMatchComplete) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _startMatch(match),
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: const Text('Play'),
                style: ElevatedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWinnerCard(BuildContext context, Tournament tournament) {
    final theme = Theme.of(context);
    final winner = tournament.getTeamById(tournament.winnerId!);

    return Card(
      color: AppColors.accent.withValues(alpha: 0.15),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(Icons.emoji_events_rounded,
                size: 48, color: AppColors.accent),
            const SizedBox(height: 12),
            Text(
              'Tournament Winner',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              winner?.name ?? 'Unknown',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _advanceKnockout(TournamentProvider provider) async {
    await provider.advanceKnockoutRound();
  }

  // ---------------------------------------------------------------------------
  // Tab 4: Stats
  // ---------------------------------------------------------------------------

  Widget _buildStatsTab(BuildContext context, Tournament tournament) {
    final theme = Theme.of(context);
    // Live: rebuilds with TournamentProvider notifications because the parent
    // build() uses context.watch<TournamentProvider>() (see build()).
    return Consumer<TournamentProvider>(
      builder: (context, _, _) {
        final completedMatches = tournament.allMatches
            .where((m) => m.isMatchComplete)
            .toList();

        if (completedMatches.isEmpty) {
          return _buildEmptyState(context, 'No completed matches yet');
        }

        // Build per-player aggregates by iterating ball-by-ball across every
        // completed group + knockout match.
        final batStats = <String, _TourneyBatStat>{};
        final bowlStats = <String, _TourneyBowlStat>{};
        final fieldStats = <String, _TourneyFieldStat>{};

        // Track which matches a player batted/bowled in (for "matches" count).
        final batMatches = <String, Set<String>>{};
        final bowlMatches = <String, Set<String>>{};
        // Per-match running tallies for highest score / best bowling.
        final batPerMatch = <String, Map<String, int>>{}; // matchId -> {playerId: runs}
        final bowlPerMatch =
            <String, Map<String, List<int>>>{}; // matchId -> {playerId: [wkts, runs]}

        for (final match in completedMatches) {
          final allPlayers = <String, Player>{};
          for (final p in match.team1.playingXI) {
            allPlayers[p.id] = p;
          }
          for (final p in match.team2.playingXI) {
            allPlayers[p.id] = p;
          }
          // A super over is not part of anyone's figures, and once one is
          // played the main match moves to the regular innings lists.
          final allBalls = match.isSuperOver
              ? [...match.regularInnings1Balls, ...match.regularInnings2Balls]
              : [...match.innings1Balls, ...match.innings2Balls];
          batPerMatch[match.id] = {};
          bowlPerMatch[match.id] = {};

          // Batting
          for (final b in allBalls) {
            if (b.isWide) continue;
            final id = b.batsmanId;
            final p = allPlayers[id];
            if (p == null) continue;
            final stat = batStats.putIfAbsent(id, () => _TourneyBatStat(p));
            stat.balls += 1;
            (batMatches[id] ??= <String>{}).add(match.id);
            stat.runs += b.batterRuns;
            batPerMatch[match.id]![id] =
                (batPerMatch[match.id]![id] ?? 0) + b.batterRuns;
            if (b.isFour) stat.fours += 1;
            if (b.isSix) stat.sixes += 1;
          }

          // Bowling
          for (final b in allBalls) {
            final id = b.bowlerId;
            final p = allPlayers[id];
            if (p == null) continue;
            final stat = bowlStats.putIfAbsent(id, () => _TourneyBowlStat(p));
            (bowlMatches[id] ??= <String>{}).add(match.id);
            final perMatch = bowlPerMatch[match.id]!
                .putIfAbsent(id, () => <int>[0, 0, 0]); // [wkts, runs, balls]
            if (b.isLegal) {
              stat.balls += 1;
              perMatch[2] += 1;
            }
            stat.runs += b.bowlerRuns;
            perMatch[1] += b.bowlerRuns;
            if (b.isBowlerWicket) {
              stat.wickets += 1;
              perMatch[0] += 1;
            }
          }

          // Fielding
          for (final b in allBalls) {
            if (!b.isWicket) continue;
            if (b.caughtById != null) {
              final p = allPlayers[b.caughtById!];
              if (p != null) {
                final stat = fieldStats.putIfAbsent(
                    b.caughtById!, () => _TourneyFieldStat(p));
                stat.catches += 1;
              }
            }
            if (b.runOutById != null) {
              final p = allPlayers[b.runOutById!];
              if (p != null) {
                final stat = fieldStats.putIfAbsent(
                    b.runOutById!, () => _TourneyFieldStat(p));
                stat.runOuts += 1;
              }
            }
          }
        }

        // Compose match counts and best per-match figures.
        for (final entry in batStats.entries) {
          entry.value.matches = batMatches[entry.key]?.length ?? 0;
          for (final per in batPerMatch.values) {
            final r = per[entry.key];
            if (r != null && r > entry.value.highestScore) {
              entry.value.highestScore = r;
            }
          }
        }
        for (final entry in bowlStats.entries) {
          entry.value.matches = bowlMatches[entry.key]?.length ?? 0;
          for (final per in bowlPerMatch.values) {
            final v = per[entry.key];
            if (v == null) continue;
            final w = v[0];
            final r = v[1];
            if (w > entry.value.bestWickets ||
                (w == entry.value.bestWickets && r < entry.value.bestRuns)) {
              entry.value.bestWickets = w;
              entry.value.bestRuns = r;
            }
          }
        }

        // Sort all leaderboards.
        final topRunScorers = batStats.values.toList()
          ..sort((a, b) => b.runs.compareTo(a.runs));
        final topWicketTakers = bowlStats.values.toList()
          ..sort((a, b) => b.wickets.compareTo(a.wickets));
        final topFielders = fieldStats.values.toList()
          ..sort((a, b) =>
              (b.catches + b.runOuts).compareTo(a.catches + a.runOuts));

        // MVP: runs + wickets*25 + (catches+runOuts)*10
        final mvpScores = <String, double>{};
        final mvpPlayers = <String, Player>{};
        for (final entry in batStats.entries) {
          mvpScores[entry.key] =
              (mvpScores[entry.key] ?? 0) + entry.value.runs.toDouble();
          mvpPlayers[entry.key] = entry.value.player;
        }
        for (final entry in bowlStats.entries) {
          mvpScores[entry.key] =
              (mvpScores[entry.key] ?? 0) + (entry.value.wickets * 25);
          mvpPlayers[entry.key] = entry.value.player;
        }
        for (final entry in fieldStats.entries) {
          mvpScores[entry.key] = (mvpScores[entry.key] ?? 0) +
              ((entry.value.catches + entry.value.runOuts) * 10);
          mvpPlayers[entry.key] = entry.value.player;
        }
        final mvpSorted = mvpScores.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        // Build leaderboard entry maps.
        final batEntries = topRunScorers.take(10).map((s) {
          final sr = s.balls > 0
              ? (s.runs / s.balls * 100).toStringAsFixed(1)
              : '0.0';
          return {
            'name': s.player.name,
            'value': '${s.runs}',
            'subtitle':
                '${s.matches}m  ${s.balls}b  SR $sr  HS ${s.highestScore}',
          };
        }).toList();

        final bowlEntries =
            topWicketTakers.where((s) => s.balls > 0).take(10).map((s) {
          final overs = s.balls / 6.0;
          final eco = s.balls > 0
              ? (s.runs / overs).toStringAsFixed(1)
              : '0.0';
          final oversStr = '${s.balls ~/ 6}.${s.balls % 6}';
          return {
            'name': s.player.name,
            'value': '${s.wickets}',
            'subtitle':
                '${s.matches}m  $oversStr ov  Eco $eco  Best ${s.bestWickets}/${s.bestRuns}',
          };
        }).toList();

        final fieldEntries = topFielders.take(10).map((s) {
          return {
            'name': s.player.name,
            'value': '${s.catches + s.runOuts}',
            'subtitle': '${s.catches} catches  ${s.runOuts} run outs',
          };
        }).toList();

        final mvpEntries = mvpSorted.take(10).map((e) {
          return {
            'name': mvpPlayers[e.key]?.name ?? '',
            'value': '${e.value.toStringAsFixed(0)} pts',
            'subtitle': 'MVP score',
          };
        }).toList();

        return SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // MVP Card
              if (mvpSorted.isNotEmpty)
                Card(
                  child: ListTile(
                    title: const Text('Most valuable player'),
                    subtitle:
                        Text(mvpPlayers[mvpSorted.first.key]?.name ?? ''),
                    trailing: Text(
                        '${mvpSorted.first.value.toStringAsFixed(0)} pts',
                        style: theme.textTheme.titleSmall),
                  ),
                ),
              const SizedBox(height: 12),

              // Awards Row: Best Batsman, Best Bowler, Best Fielder
              Row(
                children: [
                  if (topRunScorers.isNotEmpty)
                    Expanded(
                        child: _buildAwardCard(
                            context,
                            'Best batter',
                            topRunScorers.first.player.name,
                            '${topRunScorers.first.runs} runs',
                            Icons.sports_cricket_rounded,
                            AppColors.primary)),
                  const SizedBox(width: 8),
                  if (topWicketTakers.isNotEmpty)
                    Expanded(
                        child: _buildAwardCard(
                            context,
                            'Best bowler',
                            topWicketTakers.first.player.name,
                            '${topWicketTakers.first.wickets} wkts',
                            Icons.sports_rounded,
                            AppColors.primary)),
                  const SizedBox(width: 8),
                  if (topFielders.isNotEmpty)
                    Expanded(
                        child: _buildAwardCard(
                            context,
                            'Best fielder',
                            topFielders.first.player.name,
                            '${topFielders.first.catches}c ${topFielders.first.runOuts}ro',
                            Icons.catching_pokemon_rounded,
                            AppColors.primary)),
                ],
              ),
              const SizedBox(height: 16),

              _buildStatsLeaderboard(
                context: context,
                title: 'Top 10 batters',
                icon: Icons.sports_cricket_rounded,
                iconColor: AppColors.primary,
                entries: batEntries,
              ),
              const SizedBox(height: 12),
              _buildStatsLeaderboard(
                context: context,
                title: 'Top 10 bowlers',
                icon: Icons.sports_rounded,
                iconColor: AppColors.primary,
                entries: bowlEntries,
              ),
              const SizedBox(height: 12),
              _buildStatsLeaderboard(
                context: context,
                title: 'Top 10 fielders',
                icon: Icons.catching_pokemon_rounded,
                iconColor: AppColors.primary,
                entries: fieldEntries,
              ),
              const SizedBox(height: 12),
              _buildStatsLeaderboard(
                context: context,
                title: 'Top 10 most valuable',
                icon: Icons.emoji_events_rounded,
                iconColor: AppColors.primary,
                entries: mvpEntries,
              ),
              const SizedBox(height: 16),

              // Highest Individual Score
              if (topRunScorers.isNotEmpty)
                _buildHighlightCard(
                  context,
                  'Highest Individual Score',
                  '${topRunScorers.first.highestScore}',
                  topRunScorers.first.player.name,
                  AppColors.accent,
                ),
              const SizedBox(height: 8),

              // Best Bowling
              if (topWicketTakers.isNotEmpty)
                _buildHighlightCard(
                  context,
                  'Best Bowling',
                  '${topWicketTakers.first.bestWickets}/${topWicketTakers.first.bestRuns}',
                  topWicketTakers.first.player.name,
                  AppColors.six,
                ),
            ],
          ),
        );
      },
    );
  }

  // Reusable leaderboard card (rank + avatar + name + value + subtitle).
  Widget _buildStatsLeaderboard({
    required BuildContext context,
    required String title,
    required IconData icon,
    required Color iconColor,
    required List<Map<String, dynamic>> entries,
  }) {
    final theme = Theme.of(context);
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: iconColor),
                const SizedBox(width: 8),
                Text(title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    )),
              ],
            ),
            const Divider(height: 16),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('No data yet',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              )
            else
              ...List.generate(entries.length, (i) {
                final e = entries[i];
                final name = (e['name'] as String?) ?? 'Unknown';
                final value = (e['value'] as String?) ?? '';
                final subtitle = (e['subtitle'] as String?) ?? '';
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 22,
                        child: Text('${i + 1}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textSecondary,
                            )),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name,
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600)),
                            if (subtitle.isNotEmpty)
                              Text(subtitle,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  )),
                          ],
                        ),
                      ),
                      Text(value,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: iconColor,
                          )),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildAwardCard(BuildContext context, String title, String playerName,
      String stat, IconData icon, Color color) {
    final theme = Theme.of(context);
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(title, style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.textSecondary),
                textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(playerName, style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.bold), textAlign: TextAlign.center,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(stat, style: TextStyle(fontSize: 10, color: color,
                fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _buildHighlightCard(BuildContext context, String title, String value,
      String subtitle, Color color) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Text(
                value,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.labelMedium,
                  ),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _completeTournament(TournamentProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Complete Tournament'),
        content: const Text(
            'Are you sure you want to mark this tournament as complete?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Complete')),
        ],
      ),
    );
    if (confirmed == true) {
      await provider.completeTournament();
    }
  }

  // ---------------------------------------------------------------------------
  // Empty state
  // ---------------------------------------------------------------------------

  Widget _buildEmptyState(BuildContext context, String message) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.emoji_events_rounded,
              size: 64,
              color: theme.iconTheme.color?.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.brightness == Brightness.dark
                    ? AppColors.textTertiaryDark
                    : AppColors.textTertiaryLight,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Helper data classes
// =============================================================================

class _TourneyBatStat {
  final Player player;
  int runs = 0;
  int balls = 0;
  int matches = 0;
  int highestScore = 0;
  int fours = 0;
  int sixes = 0;

  _TourneyBatStat(this.player);
}

class _TourneyBowlStat {
  final Player player;
  int wickets = 0;
  int runs = 0;
  int balls = 0; // legal deliveries
  int matches = 0;
  int bestWickets = 0;
  int bestRuns = 0;

  _TourneyBowlStat(this.player);
}

class _TourneyFieldStat {
  final Player player;
  int catches = 0;
  int runOuts = 0;

  _TourneyFieldStat(this.player);
}
