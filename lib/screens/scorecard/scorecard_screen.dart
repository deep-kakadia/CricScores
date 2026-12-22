import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/ball.dart';
import '../../models/match.dart';
import '../../models/player.dart';
import '../../models/team.dart';
import '../../providers/match_provider.dart';
import '../../engines/rule_engine.dart';
import '../../services/scorecard_pdf.dart';
import '../../theme/app_colors.dart';
import '../../widgets/graphs_tab_widget.dart';
import '../../widgets/live_dashboard_widget.dart';
import '../../widgets/squads_tab_widget.dart';
import 'player_profile_screen.dart';

/// ESPN Cricinfo / IPL-style full scorecard screen.
class ScorecardScreen extends StatefulWidget {
  final CricketMatch match;

  const ScorecardScreen({super.key, required this.match});

  @override
  State<ScorecardScreen> createState() => _ScorecardScreenState();
}

class _ScorecardScreenState extends State<ScorecardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  /// Live snapshot of the match. When opened from a finished match list this
  /// stays constant; when opened while a live MatchProvider is the source of
  /// truth, [build] swaps in the provider's currentMatch via Consumer.
  CricketMatch get match {
    try {
      final provider = context.read<MatchProvider>();
      final live = provider.currentMatch;
      if (live != null && live.id == widget.match.id) {
        return live;
      }
    } catch (_) {
      // No provider in scope — fall through.
    }
    return widget.match;
  }

  /// Whether the match has super over data to display.
  bool get _hasSuperOver =>
      match.isSuperOver &&
      (match.innings1Balls.isNotEmpty || match.innings2Balls.isNotEmpty);

  /// Commentary filter currently selected ('all', 'boundaries', 'wickets', 'extras').
  String _commentaryFilter = 'all';

  /// Innings selected in the combined "Scorecard" tab (1 or 2).
  int _scorecardInningsSelected = 1;

  // Tab indexes (order: Live, Scorecard, Squads, Overs, Graphs, Highlights,
  // and optionally Super Over). Used by quick-chip callbacks to jump tabs.
  static const int _scorecardTabIndex = 1;
  static const int _squadsTabIndex = 2;
  static const int _graphsTabIndex = 4;
  static const int _highlightsTabIndex = 5;

  int get _tabCount => _hasSuperOver ? 7 : 6;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabCount, vsync: this);
    // Default to Live tab (index 0) — shows result + POTM + top performers.
    // Auto-select innings 2 if it has data (more recent context).
    if (widget.match.innings2Balls.isNotEmpty) {
      _scorecardInningsSelected = 2;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Team helpers
  // ---------------------------------------------------------------------------

  /// The side that batted in innings 1.
  ///
  /// Derived from battedFirstTeamId, NOT from battingTeam: the latter is
  /// swapped at the innings break, so reading it here labelled the innings-1
  /// scorecard with the chasing team's name.
  Team get _innings1BattingTeam =>
      RuleEngine.teamThatBattedFirst(match) ?? match.team1;
  Team get _innings1BowlingTeam =>
      _innings1BattingTeam.id == match.team1.id ? match.team2 : match.team1;
  Team get _innings2BattingTeam => _innings1BowlingTeam;
  Team get _innings2BowlingTeam => _innings1BattingTeam;

  /// Deliveries for a regular innings.
  ///
  /// Once a super over starts, innings1Balls/innings2Balls hold the SUPER OVER,
  /// and the regular match lives in regularInnings*Balls. The regular scorecard
  /// has to read those, otherwise it shows the super over as the whole match.
  List<Ball> _ballsForInnings(int innings) {
    if (match.isSuperOver) {
      return innings == 1
          ? match.regularInnings1Balls
          : match.regularInnings2Balls;
    }
    return innings == 1 ? match.innings1Balls : match.innings2Balls;
  }

  int _runsForInnings(int innings) {
    if (match.isSuperOver) {
      return innings == 1
          ? match.regularInnings1Runs
          : match.regularInnings2Runs;
    }
    return innings == 1 ? match.innings1Runs : match.innings2Runs;
  }

  int _wicketsForInnings(int innings) {
    if (match.isSuperOver) {
      return innings == 1
          ? match.regularInnings1Wickets
          : match.regularInnings2Wickets;
    }
    return innings == 1 ? match.innings1Wickets : match.innings2Wickets;
  }

  int _oversForInnings(int innings) {
    if (match.isSuperOver) {
      return innings == 1
          ? match.regularInnings1Overs
          : match.regularInnings2Overs;
    }
    return innings == 1 ? match.innings1Overs : match.innings2Overs;
  }

  String _formatOvers(int totalBalls) {
    final overs = totalBalls ~/ 6;
    final balls = totalBalls % 6;
    return '$overs.$balls';
  }

  /// Find player by ID — searches all team lists. If not found, returns a
  /// stub Player so the scorecard still renders (never returns null).
  Player _findPlayerById(String id) {
    for (final p in match.team1.playingXI) {
      if (p.id == id) return p;
    }
    for (final p in match.team2.playingXI) {
      if (p.id == id) return p;
    }
    for (final p in match.team1.squad) {
      if (p.id == id) return p;
    }
    for (final p in match.team2.squad) {
      if (p.id == id) return p;
    }
    // Fallback: return a stub player with ID as name
    return Player(id: id, name: 'Player $id');
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Wrap in Consumer<MatchProvider> so live ball events trigger rebuilds
    // when this screen is opened on top of an active scoring session. The
    // Consumer has no effect when no provider is in scope (we tolerate that
    // via [match]'s try/catch above).
    return Consumer<MatchProvider>(
      // We only depend on currentMatch identity / state.
      builder: (context, _, __) {
        return Scaffold(
          backgroundColor:
              isDark ? AppColors.backgroundDark : const Color(0xFFF0F0F0),
          appBar: AppBar(
            title: Text(
              '${match.team1.name} vs ${match.team2.name}',
              overflow: TextOverflow.ellipsis,
            ),
            bottom: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorColor: Colors.white,
              indicatorWeight: 3,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              labelStyle:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              tabs: [
                const Tab(text: 'Live'),
                const Tab(text: 'Scorecard'),
                const Tab(text: 'Squads'),
                const Tab(text: 'Overs'),
                const Tab(text: 'Graphs'),
                const Tab(text: 'Highlights'),
                if (_hasSuperOver) const Tab(text: 'Super Over'),
              ],
            ),
          ),
          body: Column(
            children: [
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    // 1. Live dashboard (post-match summary view).
                    LiveDashboardWidget(
                      match: match,
                      isCompletedMatch: true,
                      onGraphsTap: () =>
                          _tabController.animateTo(_graphsTabIndex),
                      onStatsTap: () {
                        // Stats moved into the Live tab's Top Performers
                        // section, so just stay here. (No-op.)
                      },
                      onSquadsTap: () =>
                          _tabController.animateTo(_squadsTabIndex),
                      onHighlightsTap: () =>
                          _tabController.animateTo(_highlightsTabIndex),
                    ),

                    // 2. Scorecard (full innings view with chips).
                    _buildCombinedScorecardTab(context),

                    // 3. Squads.
                    SquadsTabWidget(match: match),

                    // 4. Overs.
                    _buildOversTab(context),

                    // 5. Graphs.
                    GraphsTabWidget(match: match),

                    // 6. Highlights (existing commentary view).
                    _buildCommentaryTab(context),

                    // 7. Super Over (only if applicable).
                    if (_hasSuperOver) _buildSuperOverTab(context),
                  ],
                ),
              ),
              _buildBottomBar(context),
            ],
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Combined Scorecard tab (innings chips + scrollable layout)
  // ---------------------------------------------------------------------------

  Widget _buildCombinedScorecardTab(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasInn2 = match.innings2Balls.isNotEmpty ||
        match.innings2Status != InningsStatus.notStarted;

    return Column(
      children: [
        // Innings selector chips
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            children: [
              _buildInningsChip(context, 1, '1st Innings', enabled: true,
                  isDark: isDark),
              const SizedBox(width: 8),
              _buildInningsChip(context, 2, '2nd Innings',
                  enabled: hasInn2, isDark: isDark),
            ],
          ),
        ),
        Expanded(
          child: _buildInningsTab(context, _scorecardInningsSelected),
        ),
      ],
    );
  }

  Widget _buildInningsChip(BuildContext context, int innings, String label,
      {required bool enabled, required bool isDark}) {
    final selected = _scorecardInningsSelected == innings;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: enabled
          ? (_) => setState(() => _scorecardInningsSelected = innings)
          : null,
      selectedColor: AppColors.primary,
      labelStyle: TextStyle(
        color: selected
            ? Colors.white
            : (isDark
                ? AppColors.textPrimaryDark
                : AppColors.textPrimaryLight),
        fontWeight: FontWeight.w600,
      ),
      backgroundColor:
          isDark ? AppColors.cardDark : AppColors.cardLightElevated,
      side: BorderSide(
        color: selected
            ? AppColors.primary
            : (isDark ? AppColors.dividerDark : AppColors.dividerLight),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Overs tab (over-by-over summary, both innings)
  // ---------------------------------------------------------------------------

  Widget _buildOversTab(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Use regular match data if super over has started (regular balls preserved).
    final inn1 = match.isSuperOver && match.regularInnings1Balls.isNotEmpty
        ? match.regularInnings1Balls
        : match.innings1Balls;
    final inn2 = match.isSuperOver && match.regularInnings2Balls.isNotEmpty
        ? match.regularInnings2Balls
        : match.innings2Balls;

    if (inn1.isEmpty && inn2.isEmpty) {
      return _buildEmptyState(context, 'No overs bowled yet');
    }

    // Use regular match data when super over is active.
    final useRegular = match.isSuperOver && match.regularInnings1Balls.isNotEmpty;
    final r1Runs = useRegular ? match.regularInnings1Runs : match.innings1Runs;
    final r1Wkts = useRegular ? match.regularInnings1Wickets : match.innings1Wickets;
    final r1Overs = useRegular ? match.regularInnings1Overs : match.innings1Overs;
    final r2Runs = useRegular ? match.regularInnings2Runs : match.innings2Runs;
    final r2Wkts = useRegular ? match.regularInnings2Wickets : match.innings2Wickets;
    final r2Overs = useRegular ? match.regularInnings2Overs : match.innings2Overs;

    final widgets = <Widget>[];
    if (inn2.isNotEmpty) {
      widgets.add(_buildOversInningsHeader(context, isDark, 2,
          teamName: _innings2BattingTeam.name,
          runs: r2Runs,
          wickets: r2Wkts,
          overs: _formatOvers(r2Overs)));
      widgets.addAll(_buildOversListForBalls(inn2, isDark));
    }
    if (inn1.isNotEmpty) {
      widgets.add(_buildOversInningsHeader(context, isDark, 1,
          teamName: _innings1BattingTeam.name,
          runs: r1Runs,
          wickets: r1Wkts,
          overs: _formatOvers(r1Overs)));
      widgets.addAll(_buildOversListForBalls(inn1, isDark));
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: widgets,
    );
  }

  Widget _buildOversInningsHeader(
    BuildContext context,
    bool isDark,
    int innings, {
    required String teamName,
    required int runs,
    required int wickets,
    required String overs,
  }) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1B5E20), const Color(0xFF0D3B0F)]
              : [const Color(0xFF4CAF50), const Color(0xFF2E7D32)],
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('INN $innings',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(teamName,
                style: theme.textTheme.titleSmall
                    ?.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          Text('$runs/$wickets ($overs)',
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13)),
        ],
      ),
    );
  }

  /// Build the list of over cards for a given balls collection.
  List<Widget> _buildOversListForBalls(List<Ball> balls, bool isDark) {
    final overMap = <int, List<Ball>>{};
    for (final b in balls) {
      overMap.putIfAbsent(b.overNumber, () => []).add(b);
    }
    final overEntries = overMap.entries.toList()
      ..sort((a, b) => b.key.compareTo(a.key));

    return overEntries.map((entry) {
      final overNum = entry.key + 1;
      final overBalls = entry.value;
      final overRuns = overBalls.fold<int>(0, (s, b) => s + b.runsScored);
      final overWickets = overBalls.where((b) => b.isWicket).length;
      final isMaiden = overRuns == 0 &&
          overBalls.where((b) => !b.isWide && !b.isNoBall).length >= 6;

      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        color: isMaiden ? Colors.green.withValues(alpha: 0.08) : null,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Over $overNum',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 14)),
                  const Spacer(),
                  if (isMaiden)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text('MAIDEN',
                          style: TextStyle(
                              fontSize: 9,
                              color: Colors.green,
                              fontWeight: FontWeight.bold)),
                    ),
                  const SizedBox(width: 8),
                  Text('$overRuns runs',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13)),
                  if (overWickets > 0) ...[
                    const SizedBox(width: 6),
                    Text('$overWickets W',
                        style: const TextStyle(
                            color: AppColors.wicket,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: overBalls.map((b) {
                    String label;
                    Color color;
                    if (b.isWide && b.isWicket) {
                      label = 'Wd+W';
                      color = AppColors.extra;
                    } else if (b.isWide && b.baseRuns > 0) {
                      label = 'Wd+${b.baseRuns}';
                      color = AppColors.extra;
                    } else if (b.isWide) {
                      label = 'Wd';
                      color = AppColors.extra;
                    } else if (b.isNoBall && b.isWicket) {
                      label = 'NB+W';
                      color = AppColors.extra;
                    } else if (b.isNoBall && b.baseRuns > 0) {
                      label = 'NB+${b.baseRuns}';
                      color = AppColors.extra;
                    } else if (b.isNoBall) {
                      label = 'NB';
                      color = AppColors.extra;
                    } else if (b.isWicket) {
                      label = 'W';
                      color = AppColors.wicket;
                    } else if (b.baseRuns == 4) {
                      label = '4';
                      color = AppColors.four;
                    } else if (b.baseRuns == 6) {
                      label = '6';
                      color = AppColors.six;
                    } else {
                      label = '${b.baseRuns}';
                      color = b.baseRuns == 0
                          ? AppColors.dotBall
                          : (isDark ? Colors.white : AppColors.singleDark);
                    }
                    final isShort = label.length <= 1;
                    return Container(
                      margin: const EdgeInsets.only(right: 5),
                      width: isShort ? 32 : null,
                      height: 32,
                      padding: isShort
                          ? null
                          : const EdgeInsets.symmetric(horizontal: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        border: Border.all(color: color, width: 1.5),
                        shape: isShort ? BoxShape.circle : BoxShape.rectangle,
                        borderRadius: isShort ? null : BorderRadius.circular(16),
                      ),
                      child: Text(label,
                          style: TextStyle(
                              fontSize: 11,
                              color: color,
                              fontWeight: FontWeight.bold)),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      );
    }).toList();
  }

  // ---------------------------------------------------------------------------
  // Super Over tab
  // ---------------------------------------------------------------------------

  /// Builds a scorecard tab that shows both teams' super over batting and
  /// bowling stats, plus the super over result.
  ///
  /// During a super over the match reuses innings1Balls (team that batted first
  /// in the super over) and innings2Balls (team that batted second). The teams
  /// are whichever `match.battingTeam` / `match.bowlingTeam` point to at the
  /// time the super over started — which after `startSuperOver()` is called
  /// means they were already swapped for the main innings, but the super over
  /// restarts with the same first-bat / second-bat teams. We derive them from
  /// the current `bowlingTeam` (1st SO bat) and `battingTeam` (2nd SO bat) the
  /// same way the main innings tab does.
  Widget _buildSuperOverTab(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // In super over context: innings1 = first bat team, innings2 = second bat team.
    // bowlingTeam = team that batted first in super over (innings1).
    // battingTeam = team that batted second in super over (innings2).
    final so1BatTeam = match.bowlingTeam ?? match.team1;
    final so1BowlTeam = match.battingTeam ?? match.team2;
    final so2BatTeam = match.battingTeam ?? match.team2;
    final so2BowlTeam = match.bowlingTeam ?? match.team1;

    final balls1 = match.innings1Balls;
    final balls2 = match.innings2Balls;

    final runs1 = match.innings1Runs;
    final wkts1 = match.innings1Wickets;
    final overs1 = match.innings1Overs;

    final runs2 = match.innings2Runs;
    final wkts2 = match.innings2Wickets;
    final overs2 = match.innings2Overs;

    final so1Batsmen = _computeBattingStats(balls1, so1BatTeam, so1BowlTeam);
    final so1Bowlers = _computeBowlingStats(balls1, so1BowlTeam);
    final so2Batsmen = _computeBattingStats(balls2, so2BatTeam, so2BowlTeam);
    final so2Bowlers = _computeBowlingStats(balls2, so2BowlTeam);
    final extras1 = _calculateExtras(balls1);
    final extras2 = _calculateExtras(balls2);

    final isTied = runs1 == runs2 && match.isMatchComplete;

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Super Over header banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: const Color(0xFFB71C1C),
            child: Text(
              'Super Over ${match.superOverCount > 1 ? '#${match.superOverCount}' : ''}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ),

          // Result / score summary
          _buildSuperOverSummaryCard(
            context,
            isDark,
            theme,
            so1BatTeam.name,
            so2BatTeam.name,
            runs1,
            wkts1,
            overs1,
            runs2,
            wkts2,
            overs2,
            isTied,
          ),

          const SizedBox(height: 12),

          // --- Team 1 super over batting ---
          _buildBattingSection(
              context, so1BatTeam, so1Batsmen, extras1, runs1, wkts1, overs1,
              overs1 > 0 ? runs1 / (overs1 / 6.0) : 0.0),

          const SizedBox(height: 8),

          // --- Team 1 super over bowling (= team 2 bowled in SO1) ---
          _buildBowlingSection(context, so1BowlTeam, so1Bowlers),

          const SizedBox(height: 12),

          // Divider between two SO innings
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Divider(
              thickness: 1.5,
              color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
            ),
          ),

          const SizedBox(height: 12),

          // --- Team 2 super over batting ---
          if (balls2.isNotEmpty)
            _buildBattingSection(
                context, so2BatTeam, so2Batsmen, extras2, runs2, wkts2, overs2,
                overs2 > 0 ? runs2 / (overs2 / 6.0) : 0.0),

          const SizedBox(height: 8),

          // --- Team 2 super over bowling (= team 1 bowled in SO2) ---
          if (balls2.isNotEmpty)
            _buildBowlingSection(context, so2BowlTeam, so2Bowlers),
        ],
      ),
    );
  }

  Widget _buildSuperOverSummaryCard(
    BuildContext context,
    bool isDark,
    ThemeData theme,
    String team1Name,
    String team2Name,
    int runs1,
    int wkts1,
    int overs1,
    int runs2,
    int wkts2,
    int overs2,
    bool isTied,
  ) {
    final score1 = '$runs1/$wkts1 (${_formatOvers(overs1)} Ov)';
    final score2 = '$runs2/$wkts2 (${_formatOvers(overs2)} Ov)';

    String resultText;
    if (isTied) {
      resultText = 'Super Over Tied';
    } else if (runs2 > runs1) {
      final diff = runs2 - runs1;
      resultText = '$team2Name won by $diff run${diff == 1 ? '' : 's'}';
    } else if (runs1 > runs2) {
      final diff = runs1 - runs2;
      resultText = '$team1Name won by $diff run${diff == 1 ? '' : 's'}';
    } else {
      resultText = 'Super Over in progress';
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 4,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(team1Name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14)),
              ),
              Text(score1,
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppColors.primary)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(team2Name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 13)),
              ),
              Text(score2,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: isTied
                  ? AppColors.warning.withOpacity(0.12)
                  : AppColors.success.withOpacity(0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              resultText,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: isTied ? AppColors.warning : AppColors.success,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Full innings tab (scrollable)
  // ---------------------------------------------------------------------------

  Widget _buildInningsTab(BuildContext context, int innings) {
    final balls = _ballsForInnings(innings);
    final battingTeam =
        innings == 1 ? _innings1BattingTeam : _innings2BattingTeam;
    final bowlingTeam =
        innings == 1 ? _innings1BowlingTeam : _innings2BowlingTeam;
    // Via the helpers so a live super over does not overwrite the regular
    // innings totals shown here.
    final runs = _runsForInnings(innings);
    final wickets = _wicketsForInnings(innings);
    final overs = _oversForInnings(innings);
    final status =
        innings == 1 ? match.innings1Status : match.innings2Status;

    if (status == InningsStatus.notStarted && balls.isEmpty) {
      return _buildEmptyState(context, 'Innings has not started yet');
    }

    // Compute all data from balls
    final batsmen = _computeBattingStats(balls, battingTeam, bowlingTeam, inningsNumber: innings);
    final bowlers = _computeBowlingStats(balls, bowlingTeam);
    final extras = _calculateExtras(balls);
    final fow = _computeFallOfWickets(balls);
    final partnerships = _computePartnerships(balls, battingTeam);
    final didNotBat = _computeDidNotBat(balls, battingTeam);
    final rr = overs > 0 ? (runs / (overs / 6.0)) : 0.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Match Result Banner
          if (match.result != null && match.result!.isNotEmpty)
            _buildResultBanner(context),

          // 2. Innings Summary Header
          _buildInningsSummaryHeader(context, innings),

          const SizedBox(height: 8),

          // 3. Batting Table
          _buildBattingSection(
              context, battingTeam, batsmen, extras, runs, wickets, overs, rr),

          const SizedBox(height: 4),

          // 6. Did Not Bat
          if (didNotBat.isNotEmpty) _buildDidNotBat(context, didNotBat),

          const SizedBox(height: 8),

          // 7. Bowling Table
          _buildBowlingSection(context, bowlingTeam, bowlers),

          const SizedBox(height: 8),

          // 8. Fall of Wickets
          if (fow.isNotEmpty) _buildFallOfWickets(context, fow),

          const SizedBox(height: 8),

          // 9. Partnerships
          if (partnerships.isNotEmpty)
            _buildPartnershipsSection(context, partnerships),

          const SizedBox(height: 8),

          // Player of the Match (only on innings 2 if match complete)
          if (innings == 2 && match.isMatchComplete) _buildPotmCard(context),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Match Result Banner
  // ---------------------------------------------------------------------------

  Widget _buildResultBanner(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: const Color(0xFF2E7D32),
      child: Text(
        match.result!,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Innings Summary Header
  // ---------------------------------------------------------------------------

  Widget _buildInningsSummaryHeader(BuildContext context, int activeInnings) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final inn1Team = _innings1BattingTeam;
    final inn2Team = _innings2BattingTeam;
    final inn1Score =
        '${match.innings1Runs}/${match.innings1Wickets} (${_formatOvers(match.innings1Overs)} Ov)';
    final inn2Score =
        '${match.innings2Runs}/${match.innings2Wickets} (${_formatOvers(match.innings2Overs)} Ov)';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildTeamScoreRow(
            context,
            inn1Team.name,
            inn1Score,
            isHighlighted: activeInnings == 1,
          ),
          const SizedBox(height: 8),
          Divider(
            height: 1,
            color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
          ),
          const SizedBox(height: 8),
          _buildTeamScoreRow(
            context,
            inn2Team.name,
            inn2Score,
            isHighlighted: activeInnings == 2,
          ),
        ],
      ),
    );
  }

  Widget _buildTeamScoreRow(
    BuildContext context,
    String teamName,
    String score, {
    bool isHighlighted = false,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            teamName,
            style: TextStyle(
              fontSize: 14,
              fontWeight: isHighlighted ? FontWeight.w800 : FontWeight.w500,
              color: isHighlighted
                  ? (isDark ? Colors.white : Colors.black)
                  : (isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight),
            ),
          ),
        ),
        Text(
          score,
          style: TextStyle(
            fontSize: 14,
            fontWeight: isHighlighted ? FontWeight.w800 : FontWeight.w500,
            color: isHighlighted
                ? AppColors.primary
                : (isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 3-5. Batting Section (table + extras + total)
  // ---------------------------------------------------------------------------

  Widget _buildBattingSection(
    BuildContext context,
    Team battingTeam,
    List<_BatsmanPerf> batsmen,
    Map<String, int> extras,
    int runs,
    int wickets,
    int overs,
    double rr,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final headerBg = isDark ? AppColors.cardDarkElevated : const Color(0xFFF5F5F5);
    final cardBg = isDark ? AppColors.cardDark : Colors.white;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section title
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.primaryDark.withOpacity(0.4)
                  : AppColors.primaryLight.withOpacity(0.1),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(10)),
            ),
            child: Text(
              '${battingTeam.name} - Batting',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : AppColors.primaryDark,
              ),
            ),
          ),

          // Header row
          Container(
            color: headerBg,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                const Expanded(
                    flex: 5,
                    child: Text('Batter',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey))),
                _statHeader('R', 30),
                _statHeader('B', 30),
                _statHeader('4s', 28),
                _statHeader('6s', 28),
                _statHeader('SR', 42),
              ],
            ),
          ),

          // Batsman rows
          ...batsmen.asMap().entries.map((entry) {
            final idx = entry.key;
            final b = entry.value;
            return Column(
              children: [
                if (idx > 0)
                  Divider(
                    height: 1,
                    indent: 14,
                    endIndent: 14,
                    color:
                        isDark ? AppColors.dividerDark : AppColors.dividerLight,
                  ),
                _buildBatsmanRow(context, b),
              ],
            );
          }),

          // Divider
          Divider(
              height: 1,
              color: isDark ? AppColors.dividerDark : AppColors.dividerLight),

          // 4. Extras row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Text(
                  'Extras',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${extras['total']}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '(b ${extras['byes']}, lb ${extras['legByes']}, w ${extras['wides']}, nb ${extras['noBalls']})',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark
                        ? AppColors.textTertiaryDark
                        : AppColors.textTertiaryLight,
                  ),
                ),
              ],
            ),
          ),

          // Divider
          Divider(
              height: 1,
              color: isDark ? AppColors.dividerDark : AppColors.dividerLight),

          // 5. Total row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.primaryDark.withOpacity(0.2)
                  : AppColors.primaryLight.withOpacity(0.06),
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(10)),
            ),
            child: Row(
              children: [
                const Text(
                  'Total',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  '$runs/$wickets (${_formatOvers(overs)} Overs, RR: ${rr.toStringAsFixed(2)})',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statHeader(String label, double width) {
    return SizedBox(
      width: width,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.grey,
        ),
      ),
    );
  }

  Widget _buildBatsmanRow(BuildContext context, _BatsmanPerf b) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sr =
        b.balls > 0 ? (b.runs / b.balls * 100).toStringAsFixed(1) : '0.0';

    return InkWell(
      onTap: () => _openPlayerProfile(b.player),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    b.player.name,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    b.dismissalText,
                    style: TextStyle(
                      fontSize: 10,
                      color: b.dismissalText == 'not out'
                          ? AppColors.success
                          : (isDark
                              ? AppColors.textTertiaryDark
                              : AppColors.textTertiaryLight),
                      fontStyle: b.dismissalText == 'not out'
                          ? FontStyle.italic
                          : FontStyle.normal,
                    ),
                  ),
                ],
              ),
            ),
            _statCell('${b.runs}', 30, fontWeight: FontWeight.w700),
            _statCell('${b.balls}', 30),
            _statCell('${b.fours}', 28,
                color: b.fours > 0 ? AppColors.four : null),
            _statCell('${b.sixes}', 28,
                color: b.sixes > 0 ? AppColors.six : null),
            _statCell(sr, 42),
          ],
        ),
      ),
    );
  }

  Widget _statCell(String text, double width,
      {Color? color, FontWeight fontWeight = FontWeight.w500}) {
    return SizedBox(
      width: width,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13,
          fontWeight: fontWeight,
          color: color,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 6. Did Not Bat
  // ---------------------------------------------------------------------------

  Widget _buildDidNotBat(BuildContext context, List<Player> players) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final names = players.map((p) => p.name).join(', ');

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: 'Did not bat: ',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            TextSpan(
              text: names,
              style: TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: isDark
                    ? AppColors.textTertiaryDark
                    : AppColors.textTertiaryLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 7. Bowling Section
  // ---------------------------------------------------------------------------

  Widget _buildBowlingSection(
      BuildContext context, Team bowlingTeam, List<_BowlerPerf> bowlers) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final headerBg = isDark ? AppColors.cardDarkElevated : const Color(0xFFF5F5F5);
    final cardBg = isDark ? AppColors.cardDark : Colors.white;

    if (bowlers.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section title
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.primaryDark.withOpacity(0.4)
                  : AppColors.primaryLight.withOpacity(0.1),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(10)),
            ),
            child: Text(
              '${bowlingTeam.name} - Bowling',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : AppColors.primaryDark,
              ),
            ),
          ),

          // Header row
          Container(
            color: headerBg,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                const Expanded(
                    flex: 4,
                    child: Text('Bowler',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey))),
                _statHeader('O', 34),
                _statHeader('M', 28),
                _statHeader('R', 34),
                _statHeader('W', 28),
                _statHeader('ECO', 42),
              ],
            ),
          ),

          // Bowler rows
          ...bowlers.asMap().entries.map((entry) {
            final idx = entry.key;
            final b = entry.value;
            return Column(
              children: [
                if (idx > 0)
                  Divider(
                    height: 1,
                    indent: 14,
                    endIndent: 14,
                    color:
                        isDark ? AppColors.dividerDark : AppColors.dividerLight,
                  ),
                _buildBowlerRow(context, b),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildBowlerRow(BuildContext context, _BowlerPerf b) {
    Color ecoColor;
    if (b.economy < 6.0) {
      ecoColor = Colors.green;
    } else if (b.economy <= 8.0) {
      ecoColor = Colors.amber;
    } else {
      ecoColor = Colors.red;
    }

    return InkWell(
      onTap: () => _openPlayerProfile(b.player),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: Text(
                b.player.name,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _statCell(b.oversFormatted, 34),
            _statCell('${b.maidens}', 28),
            _statCell('${b.runs}', 34),
            _statCell(
              '${b.wickets}',
              28,
              fontWeight: b.wickets > 0 ? FontWeight.w700 : FontWeight.w500,
              color: b.wickets > 0 ? AppColors.wicket : null,
            ),
            _statCell(
              b.economy.toStringAsFixed(1),
              42,
              color: ecoColor,
              fontWeight: FontWeight.w600,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 8. Fall of Wickets
  // ---------------------------------------------------------------------------

  Widget _buildFallOfWickets(BuildContext context, List<_FowEntry> fow) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.cardDark : Colors.white;
    final headerBg = isDark ? AppColors.cardDarkElevated : const Color(0xFFF5F5F5);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.wicket.withOpacity(0.15)
                  : AppColors.wicket.withOpacity(0.06),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(10)),
            ),
            child: Text(
              'Fall of Wickets',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : AppColors.wicket,
              ),
            ),
          ),
          // Table header
          Container(
            color: headerBg,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: const Row(
              children: [
                Expanded(
                    flex: 4,
                    child: Text('Player',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey))),
                SizedBox(
                    width: 70,
                    child: Text('Score',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey))),
                SizedBox(
                    width: 50,
                    child: Text('Over',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey))),
              ],
            ),
          ),
          ...fow.asMap().entries.map((entry) {
            final idx = entry.key;
            final f = entry.value;
            return Column(
              children: [
                if (idx > 0)
                  Divider(
                    height: 1,
                    indent: 14,
                    endIndent: 14,
                    color:
                        isDark ? AppColors.dividerDark : AppColors.dividerLight,
                  ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: Text(
                          f.playerName,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 70,
                        child: Text(
                          '${f.totalScore}-${f.wicketNumber}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.wicket,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 50,
                        child: Text(
                          f.overStr,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 9. Partnerships
  // ---------------------------------------------------------------------------

  Widget _buildPartnershipsSection(
      BuildContext context, List<_Partnership> partnerships) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.cardDark : Colors.white;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.info.withOpacity(0.15)
                  : AppColors.info.withOpacity(0.06),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(10)),
            ),
            child: Text(
              'Partnerships',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : AppColors.info,
              ),
            ),
          ),
          ...partnerships.asMap().entries.map((entry) {
            final idx = entry.key;
            final p = entry.value;
            final maxRuns = max(
              partnerships.map((x) => x.totalRuns).reduce(max),
              1,
            );
            final barFraction = p.totalRuns / maxRuns;

            return Column(
              children: [
                if (idx > 0)
                  Divider(
                    height: 1,
                    indent: 14,
                    endIndent: 14,
                    color:
                        isDark ? AppColors.dividerDark : AppColors.dividerLight,
                  ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          // Player 1
                          Expanded(
                            child: Text(
                              '${p.player1Name} ${p.player1Runs}(${p.player1Balls})',
                              style: const TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w500),
                            ),
                          ),
                          // Partnership total
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.primaryDark.withOpacity(0.3)
                                  : AppColors.primaryLight.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${p.totalRuns}(${p.totalBalls})',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          // Player 2
                          Expanded(
                            child: Text(
                              '${p.player2Runs}(${p.player2Balls}) ${p.player2Name}',
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      // Partnership bar
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: barFraction,
                          minHeight: 4,
                          backgroundColor: isDark
                              ? AppColors.dividerDark
                              : AppColors.dividerLight,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(AppColors.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Player of the Match
  // ---------------------------------------------------------------------------

  Widget _buildPotmCard(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final potm = _determinePotm();
    if (potm == null) return const SizedBox.shrink();

    // Compute POTM performance summary
    final potmSummary = _getPotmSummary(potm);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  const Color(0xFF1B3A1B),
                  const Color(0xFF0D2B0D),
                ]
              : [
                  const Color(0xFFF1F8E9),
                  const Color(0xFFDCEDC8),
                ],
        ),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.accent.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child:
                Icon(Icons.emoji_events_rounded, color: AppColors.accent, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Player of the Match',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accent,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  potm.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (potmSummary.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    potmSummary,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _getPotmSummary(Player potm) {
    final parts = <String>[];

    // Check batting in both innings
    for (int inn = 1; inn <= 2; inn++) {
      final balls = _ballsForInnings(inn);
      final myBalls =
          balls.where((b) => b.batsmanId == potm.id && !b.isWide).toList();
      if (myBalls.isNotEmpty) {
        int runs = 0;
        for (final b in myBalls) {
          if (!b.isLegBye && !b.isBye) runs += b.runsScored;
        }
        final wasOut = balls.any((b) =>
            b.isWicket &&
            (b.outBatsmanId == potm.id ||
                (b.outBatsmanId == null && b.batsmanId == potm.id)));
        final notOut = wasOut ? '' : '*';
        if (runs > 0 || myBalls.isNotEmpty) {
          parts.add('$runs$notOut(${myBalls.length})');
        }
      }

      // Check bowling
      final bowlBalls = balls.where((b) => b.bowlerId == potm.id).toList();
      if (bowlBalls.isNotEmpty) {
        int wkts = 0, runsConceded = 0;
        for (final b in bowlBalls) {
          runsConceded += b.runsScored;
          if (b.isWicket &&
              b.wicketType != WicketType.runOut &&
              b.wicketType != WicketType.retiredHurt &&
              b.wicketType != WicketType.retiredOut) {
            wkts++;
          }
        }
        if (wkts > 0) {
          parts.add('$wkts/$runsConceded');
        }
      }
    }

    return parts.join(' & ');
  }

  Player? _determinePotm() {
    // Compute impact from ball data instead of player object properties
    final allPlayers = [
      ...match.team1.playingXI,
      ...match.team2.playingXI,
    ];
    if (allPlayers.isEmpty) return null;

    Player? best;
    double bestScore = -1;

    for (final p in allPlayers) {
      double impact = 0;

      for (int inn = 1; inn <= 2; inn++) {
        final balls = _ballsForInnings(inn);

        // Batting impact
        final myBalls =
            balls.where((b) => b.batsmanId == p.id && !b.isWide).toList();
        int runs = 0;
        for (final b in myBalls) {
          if (!b.isLegBye && !b.isBye) runs += b.runsScored;
        }
        impact += runs * 1.0;

        // Bowling impact
        int wkts = 0;
        for (final b in balls) {
          if (b.bowlerId == p.id &&
              b.isWicket &&
              b.wicketType != WicketType.runOut &&
              b.wicketType != WicketType.retiredHurt &&
              b.wicketType != WicketType.retiredOut) {
            wkts++;
          }
        }
        impact += wkts * 25.0;
      }

      if (impact > bestScore) {
        bestScore = impact;
        best = p;
      }
    }
    return best;
  }

  // ---------------------------------------------------------------------------
  // Bottom bar - Share
  // ---------------------------------------------------------------------------

  Widget _buildBottomBar(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _shareScorecard,
                icon: const Icon(Icons.share_rounded, size: 18),
                label: const Text('Share Scorecard'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Offers either a plain-text summary or a full PDF scorecard.
  Future<void> _shareScorecard() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_rounded),
              title: const Text('Full scorecard (PDF)'),
              subtitle: const Text(
                'Both innings, batting, bowling, extras and the result',
              ),
              onTap: () => Navigator.pop(ctx, 'pdf'),
            ),
            ListTile(
              leading: const Icon(Icons.short_text_rounded),
              title: const Text('Quick summary (text)'),
              subtitle: const Text('Scores and top performers'),
              onTap: () => Navigator.pop(ctx, 'text'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    if (choice == 'text') {
      await SharePlus.instance.share(ShareParams(text: _generateScorecardText()));
      return;
    }

    // PDF generation walks the whole ball log, so show progress rather than
    // appearing to do nothing on a long match.
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Building scorecard...')),
    );
    try {
      final file = await ScorecardPdf.build(match);
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: '${match.team1.name} vs ${match.team2.name} - scorecard',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(content: Text('Could not build the PDF: $e')),
      );
    }
  }

  String _generateScorecardText() {
    final inn1BatTeam = _innings1BattingTeam;
    final inn2BatTeam = _innings2BattingTeam;

    final inn1Score =
        '${match.innings1Runs}/${match.innings1Wickets} (${_formatOvers(match.innings1Overs)} ov)';
    final inn2Score =
        '${match.innings2Runs}/${match.innings2Wickets} (${_formatOvers(match.innings2Overs)} ov)';

    String topScorer1 = _getTopScorer(match.innings1Balls, inn1BatTeam);
    String topScorer2 = _getTopScorer(match.innings2Balls, inn2BatTeam);

    final potm = _determinePotm();

    final buffer = StringBuffer();
    buffer.writeln('CricScores - Match Scorecard');
    buffer.writeln('${match.team1.name} vs ${match.team2.name}');
    buffer.writeln();
    buffer.writeln('${inn1BatTeam.name}: $inn1Score');
    if (topScorer1.isNotEmpty) buffer.writeln('Top scorer: $topScorer1');
    buffer.writeln();
    buffer.writeln('${inn2BatTeam.name}: $inn2Score');
    if (topScorer2.isNotEmpty) buffer.writeln('Top scorer: $topScorer2');
    buffer.writeln();
    if (match.result != null && match.result!.isNotEmpty) {
      buffer.writeln('Result: ${match.result}');
    }
    if (potm != null) {
      buffer.writeln();
      buffer.writeln('Player of the Match: ${potm.name}');
    }
    return buffer.toString();
  }

  String _getTopScorer(List<Ball> balls, Team battingTeam) {
    if (balls.isEmpty) return '';

    Player? topPlayer;
    int topRuns = -1;
    int topBalls = 0;

    for (final player in battingTeam.playingXI) {
      final myBalls =
          balls.where((b) => b.batsmanId == player.id && !b.isWide).toList();
      if (myBalls.isEmpty) continue;

      int runs = 0;
      for (final b in myBalls) {
        if (!b.isLegBye && !b.isBye) runs += b.runsScored;
      }

      if (runs > topRuns) {
        topRuns = runs;
        topBalls = myBalls.length;
        topPlayer = player;
      }
    }

    if (topPlayer == null) return '';
    final wasOut = balls.any((b) =>
        b.isWicket &&
        (b.outBatsmanId == topPlayer!.id ||
            (b.outBatsmanId == null && b.batsmanId == topPlayer!.id)));
    final notOut = wasOut ? '' : '*';
    return '${topPlayer.name} $topRuns$notOut($topBalls)';
  }

  // ---------------------------------------------------------------------------
  // Commentary tab (combined view of all balls across both innings)
  // ---------------------------------------------------------------------------

  Widget _buildCommentaryTab(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    bool matchFilter(Ball b) {
      switch (_commentaryFilter) {
        case 'boundaries':
          return b.baseRuns == 4 || b.baseRuns == 6;
        case 'wickets':
          return b.isWicket;
        case 'extras':
          return b.isWide || b.isNoBall || b.isBye || b.isLegBye;
        case 'all':
        default:
          return true;
      }
    }

    final innings1Filtered = match.innings1Balls.where(matchFilter).toList();
    final innings2Filtered = match.innings2Balls.where(matchFilter).toList();

    if (match.innings1Balls.isEmpty && match.innings2Balls.isEmpty) {
      return _buildEmptyState(context, 'No deliveries yet');
    }

    // Build sections: Innings 2 first (most recent), then Innings 1.
    // Within each, balls in descending order (latest first).
    final widgets = <Widget>[];

    if (match.innings2Balls.isNotEmpty) {
      widgets.add(_buildInningsHeader(
        context, isDark, 2,
        teamName: _innings2BattingTeam.name,
        runs: match.innings2Runs,
        wickets: match.innings2Wickets,
        overs: _formatOvers(match.innings2Overs),
      ));
      if (innings2Filtered.isEmpty) {
        widgets.add(_emptyInningsHint(context, isDark));
      } else {
        for (final b in innings2Filtered.reversed) {
          widgets.add(_buildCommentaryRow(b, isDark));
        }
      }
    }

    if (match.innings1Balls.isNotEmpty) {
      widgets.add(_buildInningsHeader(
        context, isDark, 1,
        teamName: _innings1BattingTeam.name,
        runs: match.innings1Runs,
        wickets: match.innings1Wickets,
        overs: _formatOvers(match.innings1Overs),
      ));
      if (innings1Filtered.isEmpty) {
        widgets.add(_emptyInningsHint(context, isDark));
      } else {
        for (final b in innings1Filtered.reversed) {
          widgets.add(_buildCommentaryRow(b, isDark));
        }
      }
    }

    return Column(
      children: [
        // Filter chips
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip('All', 'all', isDark),
                const SizedBox(width: 8),
                _buildFilterChip('Boundaries', 'boundaries', isDark),
                const SizedBox(width: 8),
                _buildFilterChip('Wickets', 'wickets', isDark),
                const SizedBox(width: 8),
                _buildFilterChip('Extras', 'extras', isDark),
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            children: widgets,
          ),
        ),
      ],
    );
  }

  Widget _buildInningsHeader(BuildContext context, bool isDark, int innings,
      {required String teamName, required int runs, required int wickets, required String overs}) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1B5E20), const Color(0xFF0D3B0F)]
              : [const Color(0xFF4CAF50), const Color(0xFF2E7D32)],
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('INN $innings', style: const TextStyle(
              color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(teamName, style: theme.textTheme.titleSmall?.copyWith(
              color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          Text('$runs/$wickets ($overs)', style: const TextStyle(
            color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _emptyInningsHint(BuildContext context, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Text(
          'No matching deliveries in this innings',
          style: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.white38 : Colors.black38,
            fontStyle: FontStyle.italic,
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, String value, bool isDark) {
    final selected = _commentaryFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _commentaryFilter = value),
      selectedColor: AppColors.primary.withOpacity(0.85),
      backgroundColor: isDark ? AppColors.cardDark : AppColors.cardLight,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: selected
            ? Colors.white
            : (isDark ? Colors.white70 : Colors.black87),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected
              ? AppColors.primary
              : (isDark ? AppColors.dividerDark : AppColors.dividerLight),
        ),
      ),
    );
  }

  Widget _buildCommentaryRow(Ball ball, bool isDark) {
    final overBall = '${ball.overNumber + 1}.${ball.ballNumber}';

    Color dotColor;
    String eventLabel;
    if (ball.isWicket) {
      dotColor = AppColors.wicket;
      eventLabel = 'W';
    } else if (ball.isWide) {
      dotColor = AppColors.extra;
      eventLabel = 'Wd';
    } else if (ball.isNoBall) {
      dotColor = AppColors.extra;
      eventLabel = 'NB';
    } else if (ball.baseRuns == 4) {
      dotColor = AppColors.four;
      eventLabel = '4';
    } else if (ball.baseRuns == 6) {
      dotColor = AppColors.six;
      eventLabel = '6';
    } else if (ball.baseRuns == 0) {
      dotColor = AppColors.dotBall;
      eventLabel = '0';
    } else {
      dotColor = isDark ? Colors.white : AppColors.singleDark;
      eventLabel = '${ball.baseRuns}';
    }

    final batsman = _findPlayerById(ball.batsmanId);
    final bowler = _findPlayerById(ball.bowlerId);
    final commentary = ball.commentary?.trim().isNotEmpty == true
        ? ball.commentary!
        : _generateFallbackCommentary(ball);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: ball.isWicket
            ? Border.all(color: AppColors.wicket.withOpacity(0.35))
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Coloured circle
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: dotColor.withOpacity(0.15),
              border: Border.all(color: dotColor, width: 1.5),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              eventLabel,
              style: TextStyle(
                color: dotColor == AppColors.single ? AppColors.singleDark : dotColor,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      overBall,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? AppColors.textTertiaryDark
                            : AppColors.textTertiaryLight,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: (isDark
                                ? AppColors.primaryDark
                                : AppColors.primaryLight)
                            .withOpacity(0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'Inn ${ball.innings}',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  commentary,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: ball.isWicket || ball.baseRuns >= 4
                        ? FontWeight.w600
                        : FontWeight.normal,
                    color: ball.isWicket ? AppColors.wicket : null,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${bowler.name} to ${batsman.name}',
                  style: TextStyle(
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _generateFallbackCommentary(Ball ball) {
    if (ball.isWicket) return 'WICKET! Batsman is out.';
    if (ball.isWide) return 'Wide ball, ${ball.runsScored} extra run(s).';
    if (ball.isNoBall) return 'No ball! Free hit possible.';
    if (ball.isBye) return 'Bye, ${ball.runsScored} run(s).';
    if (ball.isLegBye) return 'Leg bye, ${ball.runsScored} run(s).';
    if (ball.baseRuns == 0) return 'Dot ball, no run.';
    if (ball.baseRuns == 4) return 'FOUR! Boundary.';
    if (ball.baseRuns == 6) return 'SIX! Over the boundary!';
    return '${ball.baseRuns} run(s) taken.';
  }

  // ---------------------------------------------------------------------------
  // Empty state
  // ---------------------------------------------------------------------------

  Widget _buildEmptyState(BuildContext context, String message) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.sports_cricket_rounded,
            size: 64,
            color: isDark
                ? AppColors.textTertiaryDark
                : AppColors.textTertiaryLight,
          ),
          const SizedBox(height: 16),
          Text(
            message,
            style: TextStyle(
              fontSize: 14,
              color: isDark
                  ? AppColors.textTertiaryDark
                  : AppColors.textTertiaryLight,
            ),
          ),
        ],
      ),
    );
  }

  void _openPlayerProfile(Player player) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerProfileScreen(player: player),
      ),
    );
  }

  // ===========================================================================
  // DATA COMPUTATION FROM BALL-BY-BALL DATA
  // ===========================================================================

  // ---------------------------------------------------------------------------
  // Batting stats from balls
  // ---------------------------------------------------------------------------

  List<_BatsmanPerf> _computeBattingStats(
      List<Ball> balls, Team battingTeam, Team bowlingTeam, {int? inningsNumber}) {
    final batsmen = <_BatsmanPerf>[];

    // Gather unique batsman IDs from ball data (preserving batting order)
    final seenIds = <String>{};
    final orderedBatsmanIds = <String>[];
    for (final b in balls) {
      if (!seenIds.contains(b.batsmanId)) {
        seenIds.add(b.batsmanId);
        orderedBatsmanIds.add(b.batsmanId);
      }
    }

    // Include non-strikers from ball data (saved in every ball)
    for (final b in balls) {
      if (b.nonStrikerId.isNotEmpty && !seenIds.contains(b.nonStrikerId)) {
        seenIds.add(b.nonStrikerId);
        orderedBatsmanIds.add(b.nonStrikerId);
      }
      // Also include run-out victims who weren't the striker
      if (b.isWicket && b.outBatsmanId != null && !seenIds.contains(b.outBatsmanId!)) {
        seenIds.add(b.outBatsmanId!);
        orderedBatsmanIds.add(b.outBatsmanId!);
      }
    }

    for (final batsmanId in orderedBatsmanIds) {
      final player = _findPlayerById(batsmanId);

      final myBalls =
          balls.where((b) => b.batsmanId == player.id && !b.isWide).toList();
      int runs = 0, fours = 0, sixes = 0;
      for (final b in myBalls) {
        if (!b.isLegBye && !b.isBye) {
          runs += b.runsScored;
          if (b.baseRuns == 4) fours++;
          if (b.baseRuns == 6) sixes++;
        }
      }

      // Determine dismissal from ball data
      String dismissal = 'not out';
      final wicketBall = balls.where((b) =>
          b.isWicket &&
          (b.outBatsmanId == player.id ||
              (b.outBatsmanId == null && b.batsmanId == player.id)));
      if (wicketBall.isNotEmpty) {
        dismissal = _getDismissalText(wicketBall.first, bowlingTeam);
      }

      batsmen.add(_BatsmanPerf(
        player: player,
        runs: runs,
        balls: myBalls.length,
        fours: fours,
        sixes: sixes,
        dismissalText: dismissal,
      ));
    }

    return batsmen;
  }

  String _getDismissalText(Ball ball, Team bowlingTeam) {
    final bowler = _findPlayerById(ball.bowlerId);
    final bowlerName = bowler.name;

    switch (ball.wicketType) {
      case WicketType.bowled:
        return 'b $bowlerName';
      case WicketType.caught:
        final catcherName = ball.caughtById != null
            ? _findPlayerById(ball.caughtById!).name : '?';
        if (catcherName == bowlerName) {
          return 'c & b $bowlerName';
        }
        return 'c $catcherName b $bowlerName';
      case WicketType.runOut:
        final effectorName = ball.runOutById != null
            ? _findPlayerById(ball.runOutById!).name : '?';
        return 'run out ($effectorName)';
      case WicketType.lbw:
        return 'lbw b $bowlerName';
      case WicketType.stumped:
        final keeperName = ball.caughtById != null
            ? _findPlayerById(ball.caughtById!).name : '?';
        return 'st $keeperName b $bowlerName';
      case WicketType.hitWicket:
        return 'hit wicket b $bowlerName';
      case WicketType.retiredHurt:
        return 'retired hurt';
      case WicketType.retiredOut:
        return 'retired out';
      default:
        return 'out';
    }
  }

  // ---------------------------------------------------------------------------
  // Bowling stats from balls
  // ---------------------------------------------------------------------------

  List<_BowlerPerf> _computeBowlingStats(List<Ball> balls, Team bowlingTeam) {
    final bowlers = <_BowlerPerf>[];

    // Preserve bowling order from ball data
    final seenIds = <String>{};
    final orderedBowlerIds = <String>[];
    for (final b in balls) {
      if (!seenIds.contains(b.bowlerId)) {
        seenIds.add(b.bowlerId);
        orderedBowlerIds.add(b.bowlerId);
      }
    }

    for (final bowlerId in orderedBowlerIds) {
      final player = _findPlayerById(bowlerId);

      final myBalls = balls.where((b) => b.bowlerId == player.id).toList();
      int legal = 0, totalRuns = 0, wkts = 0;
      for (final b in myBalls) {
        // Exclude bye/legbye runs from bowler's figures
        if (!b.isBye && !b.isLegBye) {
          totalRuns += b.runsScored;
        }
        if (!b.isWide && !b.isNoBall) legal++;
        if (b.isWicket &&
            b.wicketType != WicketType.runOut &&
            b.wicketType != WicketType.retiredHurt &&
            b.wicketType != WicketType.retiredOut) {
          wkts++;
        }
      }

      final overs = legal ~/ 6;
      final remBalls = legal % 6;
      final eco = legal > 0 ? (totalRuns / (legal / 6.0)) : 0.0;

      // Maidens
      final oversMap = <int, List<Ball>>{};
      for (final b in myBalls) {
        oversMap.putIfAbsent(b.overNumber, () => []).add(b);
      }
      int maidens = 0;
      for (final entry in oversMap.entries) {
        final overBalls =
            entry.value.where((b) => !b.isWide && !b.isNoBall).toList();
        if (overBalls.length == 6 &&
            overBalls.every((b) => b.runsScored == 0)) {
          maidens++;
        }
      }

      bowlers.add(_BowlerPerf(
        player: player,
        legalBalls: legal,
        maidens: maidens,
        runs: totalRuns,
        wickets: wkts,
        economy: eco,
        oversFormatted: '$overs.$remBalls',
      ));
    }

    return bowlers;
  }

  // ---------------------------------------------------------------------------
  // Extras calculation
  // ---------------------------------------------------------------------------

  Map<String, int> _calculateExtras(List<Ball> balls) {
    int byes = 0, legByes = 0, wides = 0, noBalls = 0;
    for (final b in balls) {
      if (b.isWide) wides += b.runsScored;
      if (b.isNoBall) noBalls += b.runsScored;
      if (b.isBye) byes += b.runsScored;
      if (b.isLegBye) legByes += b.runsScored;
    }
    return {
      'byes': byes,
      'legByes': legByes,
      'wides': wides,
      'noBalls': noBalls,
      'total': byes + legByes + wides + noBalls,
    };
  }

  // ---------------------------------------------------------------------------
  // Fall of Wickets (structured)
  // ---------------------------------------------------------------------------

  List<_FowEntry> _computeFallOfWickets(List<Ball> balls) {
    final fow = <_FowEntry>[];
    int wicketNum = 0;
    int runningTotal = 0;

    for (final ball in balls) {
      runningTotal += ball.runsScored;
      if (ball.isWicket) {
        wicketNum++;
        final outId = ball.outBatsmanId ?? ball.batsmanId;
        final outPlayer = _findPlayerById(outId);
        final overStr = '${ball.overNumber + 1}.${ball.ballNumber}';
        fow.add(_FowEntry(
          playerName: outPlayer.name,
          totalScore: runningTotal,
          wicketNumber: wicketNum,
          overStr: overStr,
        ));
      }
    }
    return fow;
  }

  // ---------------------------------------------------------------------------
  // Did Not Bat
  // ---------------------------------------------------------------------------

  List<Player> _computeDidNotBat(List<Ball> balls, Team battingTeam) {
    final battedIds = <String>{};
    for (final b in balls) {
      battedIds.add(b.batsmanId);
    }
    return battingTeam.playingXI
        .where((p) => !battedIds.contains(p.id))
        .toList();
  }

  // ---------------------------------------------------------------------------
  // Partnerships
  // ---------------------------------------------------------------------------

  List<_Partnership> _computePartnerships(List<Ball> balls, Team battingTeam) {
    if (balls.isEmpty) return [];

    final partnerships = <_Partnership>[];

    // Track current pair at the crease
    String? bat1Id;
    String? bat2Id;
    int pRuns = 0, pBalls = 0;
    final playerRuns = <String, int>{};
    final playerBalls = <String, int>{};

    for (final ball in balls) {
      final batsmanId = ball.batsmanId;

      // Initialize first pair
      if (bat1Id == null) {
        bat1Id = batsmanId;
        playerRuns[bat1Id!] = 0;
        playerBalls[bat1Id!] = 0;
      }

      // Detect second batsman from nonStrikerId (reliable) or when a new batsmanId appears
      if (bat2Id == null) {
        if (ball.nonStrikerId.isNotEmpty && ball.nonStrikerId != bat1Id) {
          bat2Id = ball.nonStrikerId;
          playerRuns[bat2Id!] = 0;
          playerBalls[bat2Id!] = 0;
        } else if (batsmanId != bat1Id) {
          bat2Id = batsmanId;
          playerRuns[bat2Id!] = 0;
          playerBalls[bat2Id!] = 0;
        }
      }

      // If this batsman is neither bat1 nor bat2, a new partnership has started
      // (shouldn't happen mid-partnership but handle gracefully)
      if (batsmanId != bat1Id && batsmanId != bat2Id) {
        // Save current partnership
        if (bat1Id != null) {
          _addPartnership(partnerships, bat1Id!, bat2Id, playerRuns,
              playerBalls, pRuns, pBalls);
        }
        // Start new partnership
        // The new batsman replaces the dismissed one
        if (bat2Id != null) {
          bat1Id = bat2Id;
        }
        bat2Id = batsmanId;
        pRuns = 0;
        pBalls = 0;
        playerRuns.clear();
        playerBalls.clear();
        playerRuns[bat1Id!] = 0;
        playerBalls[bat1Id!] = 0;
        playerRuns[bat2Id!] = 0;
        playerBalls[bat2Id!] = 0;
      }

      // Count runs and balls for this ball
      pRuns += ball.runsScored;
      if (!ball.isWide) {
        pBalls++;
        playerBalls[batsmanId] = (playerBalls[batsmanId] ?? 0) + 1;
      }
      if (!ball.isWide && !ball.isLegBye && !ball.isBye) {
        playerRuns[batsmanId] = (playerRuns[batsmanId] ?? 0) + ball.runsScored;
      }

      // If wicket, save partnership and start new one
      if (ball.isWicket) {
        _addPartnership(partnerships, bat1Id!, bat2Id, playerRuns, playerBalls,
            pRuns, pBalls);

        final outId = ball.outBatsmanId ?? ball.batsmanId;
        final newBatId = ball.newBatsmanId;

        // Determine who stays
        if (outId == bat1Id) {
          bat1Id = bat2Id;
        }
        bat2Id = newBatId;

        pRuns = 0;
        pBalls = 0;
        playerRuns.clear();
        playerBalls.clear();
        if (bat1Id != null) {
          playerRuns[bat1Id!] = 0;
          playerBalls[bat1Id!] = 0;
        }
        if (bat2Id != null) {
          playerRuns[bat2Id!] = 0;
          playerBalls[bat2Id!] = 0;
        }
      }
    }

    // Save last ongoing partnership
    if (bat1Id != null && (pRuns > 0 || pBalls > 0)) {
      _addPartnership(
          partnerships, bat1Id!, bat2Id, playerRuns, playerBalls, pRuns, pBalls);
    }

    return partnerships;
  }

  void _addPartnership(
    List<_Partnership> partnerships,
    String bat1Id,
    String? bat2Id,
    Map<String, int> playerRuns,
    Map<String, int> playerBalls,
    int totalRuns,
    int totalBalls,
  ) {
    final p1 = _findPlayerById(bat1Id);
    final p2 = bat2Id != null ? _findPlayerById(bat2Id) : null;

    partnerships.add(_Partnership(
      player1Name: p1?.name ?? '?',
      player1Runs: playerRuns[bat1Id] ?? 0,
      player1Balls: playerBalls[bat1Id] ?? 0,
      player2Name: p2?.name ?? '?',
      player2Runs: bat2Id != null ? (playerRuns[bat2Id] ?? 0) : 0,
      player2Balls: bat2Id != null ? (playerBalls[bat2Id] ?? 0) : 0,
      totalRuns: totalRuns,
      totalBalls: totalBalls,
    ));
  }
}

// =============================================================================
// Helper data classes
// =============================================================================

class _BatsmanPerf {
  final Player player;
  final int runs;
  final int balls;
  final int fours;
  final int sixes;
  final String dismissalText;

  _BatsmanPerf({
    required this.player,
    required this.runs,
    required this.balls,
    required this.fours,
    required this.sixes,
    required this.dismissalText,
  });
}

class _BowlerPerf {
  final Player player;
  final int legalBalls;
  final int maidens;
  final int runs;
  final int wickets;
  final double economy;
  final String oversFormatted;

  _BowlerPerf({
    required this.player,
    required this.legalBalls,
    required this.maidens,
    required this.runs,
    required this.wickets,
    required this.economy,
    required this.oversFormatted,
  });
}

class _FowEntry {
  final String playerName;
  final int totalScore;
  final int wicketNumber;
  final String overStr;

  _FowEntry({
    required this.playerName,
    required this.totalScore,
    required this.wicketNumber,
    required this.overStr,
  });
}

class _Partnership {
  final String player1Name;
  final int player1Runs;
  final int player1Balls;
  final String player2Name;
  final int player2Runs;
  final int player2Balls;
  final int totalRuns;
  final int totalBalls;

  _Partnership({
    required this.player1Name,
    required this.player1Runs,
    required this.player1Balls,
    required this.player2Name,
    required this.player2Runs,
    required this.player2Balls,
    required this.totalRuns,
    required this.totalBalls,
  });
}
