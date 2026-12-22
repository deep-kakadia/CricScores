import 'package:flutter/material.dart';

import '../models/ball.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../theme/app_colors.dart';

/// A complete live cricket dashboard widget reusable across:
///   1. The live match scoring screen
///   2. The completed match scorecard screen
///   3. The Join Live viewer screen
///
/// All stats are computed directly from [CricketMatch.innings1Balls] and
/// [CricketMatch.innings2Balls] so the widget is self-sufficient and never
/// trusts potentially stale [Player] aggregate fields.
class LiveDashboardWidget extends StatelessWidget {
  final CricketMatch match;
  final bool isCompletedMatch;
  final VoidCallback? onGraphsTap;
  final VoidCallback? onStatsTap;
  final VoidCallback? onSquadsTap;
  final VoidCallback? onHighlightsTap;

  const LiveDashboardWidget({
    super.key,
    required this.match,
    this.isCompletedMatch = false,
    this.onGraphsTap,
    this.onStatsTap,
    this.onSquadsTap,
    this.onHighlightsTap,
  });

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final balls = _currentInningsBalls();
    final allBalls = [...match.innings1Balls, ...match.innings2Balls];

    final isCompleted = isCompletedMatch || match.isMatchComplete;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: isCompleted
            ? [
                // COMPLETED MATCH — minimal view
                _buildStatusBanner(context, isDark),
                const SizedBox(height: 12),
                _buildBothTeamsScores(context, isDark),
                const SizedBox(height: 20),
                _buildPlayerOfTheMatch(context, isDark, allBalls),
                const SizedBox(height: 16),
                _buildTopPerformers(context, isDark, allBalls),
                const SizedBox(height: 24),
              ]
            : [
                // LIVE MATCH — full dashboard
                _buildStatusBanner(context, isDark),
                const SizedBox(height: 12),
                _buildScoreHeader(context, isDark, balls),
                const SizedBox(height: 16),
                _buildBatsmenSection(context, isDark, balls),
                const SizedBox(height: 12),
                _buildBowlerSection(context, isDark, balls),
                const SizedBox(height: 16),
                _buildQuickChipsRow(context, isDark),
                const SizedBox(height: 16),
                _buildLatestCommentary(context, isDark, balls),
                const SizedBox(height: 12),
                _buildLatestOverCard(context, isDark, balls),
                const SizedBox(height: 20),
                _buildBallByBallList(context, isDark, balls),
                const SizedBox(height: 24),
              ],
      ),
    );
  }

  // Both teams scores compact (for completed match)
  Widget _buildBothTeamsScores(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    // Determine which team batted first — use battingTeam reference at start.
    // If 2nd innings exists, the 2nd batting team is the OTHER team.
    final firstBattingTeam = match.battingTeam;
    final secondBattingTeam = firstBattingTeam?.id == match.team1.id
        ? match.team2 : (firstBattingTeam?.id == match.team2.id ? match.team1 : null);

    final t1Name = match.team1.name;
    final t2Name = match.team2.name;
    final t1IsFirst = firstBattingTeam?.id == match.team1.id;

    final inn1Score = '${match.innings1Runs}/${match.innings1Wickets}';
    final inn1Overs = '(${(match.innings1Overs / 6).floor()}.${match.innings1Overs % 6})';
    final inn2Score = '${match.innings2Runs}/${match.innings2Wickets}';
    final inn2Overs = '(${(match.innings2Overs / 6).floor()}.${match.innings2Overs % 6})';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLightElevated,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(t1IsFirst ? t1Name : t2Name, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
              Text('$inn1Score $inn1Overs', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: isDark ? AppColors.dividerDark : AppColors.dividerLight),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(t1IsFirst ? t2Name : t1Name, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
              Text('$inn2Score $inn2Overs', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Section 1: Status Banner
  // ---------------------------------------------------------------------------

  Widget _buildStatusBanner(BuildContext context, bool isDark) {
    if (isCompletedMatch || match.isMatchComplete) {
      final result = match.result ?? _computeResultText();
      return _bannerCard(
        color: AppColors.success,
        icon: Icons.emoji_events,
        text: result,
      );
    }

    if (match.currentInnings == 2 &&
        match.innings2Status == InningsStatus.inProgress) {
      final target = match.innings1Runs + 1;
      final runsNeeded = target - match.innings2Runs;
      final totalBalls = match.isSuperOver ? 6 : match.config.totalOvers * 6;
      final ballsRemaining = totalBalls - match.innings2Overs;

      if (runsNeeded > 0 && ballsRemaining > 0) {
        final rrr = (runsNeeded * 6) / ballsRemaining;
        final battingTeamName =
            match.battingTeam?.name ?? match.team2.name;
        final text =
            '$battingTeamName need $runsNeeded runs in $ballsRemaining balls (RRR ${rrr.toStringAsFixed(2)})';
        return _bannerCard(
          color: AppColors.wicket,
          icon: Icons.flash_on,
          text: text,
        );
      }
    }

    // 1st innings live: a subtle status badge.
    if (match.currentInnings == 1 &&
        match.innings1Status == InningsStatus.inProgress) {
      return _bannerCard(
        color: AppColors.info,
        icon: Icons.sports_cricket,
        text: '${match.battingTeam?.name ?? match.team1.name} batting first',
      );
    }

    return const SizedBox.shrink();
  }

  Widget _bannerCard({
    required Color color,
    required IconData icon,
    required String text,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _computeResultText() {
    if (match.result != null && match.result!.isNotEmpty) return match.result!;
    if (match.innings1Runs > match.innings2Runs) {
      final margin = match.innings1Runs - match.innings2Runs;
      final winner = match.bowlingTeam?.name ?? match.team1.name;
      return '$winner won by $margin runs';
    } else if (match.innings2Runs > match.innings1Runs) {
      final maxWickets = match.config.playersPerTeam - 1;
      final wktsLeft = maxWickets - match.innings2Wickets;
      final winner = match.battingTeam?.name ?? match.team2.name;
      return '$winner won by $wktsLeft wickets';
    }
    return 'Match Tied';
  }

  // ---------------------------------------------------------------------------
  // Section 2: Score Header
  // ---------------------------------------------------------------------------

  Widget _buildScoreHeader(
      BuildContext context, bool isDark, List<Ball> balls) {
    final theme = Theme.of(context);
    final battingTeam = match.battingTeam ??
        (match.currentInnings == 1 ? match.team1 : match.team2);
    final runs = match.currentInnings == 1
        ? match.innings1Runs
        : match.innings2Runs;
    final wkts = match.currentInnings == 1
        ? match.innings1Wickets
        : match.innings2Wickets;
    final ballsBowled = match.currentInnings == 1
        ? match.innings1Overs
        : match.innings2Overs;
    final overs = '${ballsBowled ~/ 6}.${ballsBowled % 6}';

    final partnership = _currentPartnership(balls);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            battingTeam.name,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 20,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$runs-$wkts',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: 32,
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '($overs)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: _secondaryText(isDark),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                'P\'SHIP ${partnership.runs}(${partnership.balls})',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _secondaryText(isDark),
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () {},
                child: Text(
                  'More',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.info,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Section 3: Batsmen Table
  // ---------------------------------------------------------------------------

  Widget _buildBatsmenSection(
      BuildContext context, bool isDark, List<Ball> balls) {
    final List<_BatsmanRow> rows = [];

    if (isCompletedMatch || match.isMatchComplete) {
      // Show top batsmen of the last innings (highest scoring) — at most 2.
      final lastInnings = balls;
      final ids = <String>{};
      for (final b in lastInnings) {
        ids.add(b.batsmanId);
      }
      final candidates = ids
          .map((id) => _batsmanStats(id, lastInnings))
          .where((s) => s.balls > 0 || s.runs > 0)
          .toList()
        ..sort((a, b) => b.runs.compareTo(a.runs));
      rows.addAll(candidates.take(2));
    } else {
      // Live match: current striker + non-striker.
      final strikerId = match.currentBatsmanStrikeId;
      final nonStrikerId = match.currentBatsmanNonStrikeId;
      if (strikerId != null) {
        final s = _batsmanStats(strikerId, balls);
        rows.add(s.copyWith(isOnStrike: true));
      }
      if (nonStrikerId != null && nonStrikerId != strikerId) {
        rows.add(_batsmanStats(nonStrikerId, balls));
      }
    }

    if (rows.isEmpty) return const SizedBox.shrink();

    return _tableCard(
      isDark: isDark,
      header: const _TableHeader(
        label: 'Batter',
        cols: ['R', 'B', '4s', '6s', 'SR'],
        showArrow: true,
      ),
      rows: rows
          .map(
            (r) => _tableRow(
              isDark: isDark,
              name: r.name,
              isOnStrike: r.isOnStrike,
              cols: [
                r.runs.toString(),
                r.balls.toString(),
                r.fours.toString(),
                r.sixes.toString(),
                r.balls == 0
                    ? '0.00'
                    : ((r.runs * 100) / r.balls).toStringAsFixed(2),
              ],
            ),
          )
          .toList(),
    );
  }

  // ---------------------------------------------------------------------------
  // Section 4: Bowler Table
  // ---------------------------------------------------------------------------

  Widget _buildBowlerSection(
      BuildContext context, bool isDark, List<Ball> balls) {
    final List<_BowlerRow> rows = [];

    if (isCompletedMatch || match.isMatchComplete) {
      // Show last bowler of last innings.
      if (balls.isNotEmpty) {
        final lastBowlerId = balls.last.bowlerId;
        rows.add(_bowlerStats(lastBowlerId, balls));
      }
    } else {
      final bowlerId = match.currentBowlerId;
      if (bowlerId != null) {
        rows.add(_bowlerStats(bowlerId, balls).copyWith(isCurrent: true));
      }
    }

    if (rows.isEmpty) return const SizedBox.shrink();

    return _tableCard(
      isDark: isDark,
      header: const _TableHeader(
        label: 'Bowler',
        cols: ['O', 'M', 'R', 'W', 'ECO'],
        showArrow: true,
      ),
      rows: rows
          .map(
            (r) => _tableRow(
              isDark: isDark,
              name: r.name,
              isOnStrike: r.isCurrent,
              cols: [
                _formatOvers(r.legalBalls),
                r.maidens.toString(),
                r.runsConceded.toString(),
                r.wickets.toString(),
                r.legalBalls == 0
                    ? '0.00'
                    : ((r.runsConceded * 6) / r.legalBalls).toStringAsFixed(2),
              ],
            ),
          )
          .toList(),
    );
  }

  // ---------------------------------------------------------------------------
  // Section 5: Quick Action Chips
  // ---------------------------------------------------------------------------

  Widget _buildQuickChipsRow(BuildContext context, bool isDark) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          _QuickChip(
            icon: Icons.bar_chart,
            label: 'Graphs',
            onTap: onGraphsTap,
            isDark: isDark,
          ),
          const SizedBox(width: 8),
          _QuickChip(
            icon: Icons.leaderboard,
            label: 'Stats',
            onTap: onStatsTap,
            isDark: isDark,
          ),
          const SizedBox(width: 8),
          _QuickChip(
            icon: Icons.groups,
            label: 'Squads',
            onTap: onSquadsTap,
            isDark: isDark,
          ),
          const SizedBox(width: 8),
          _QuickChip(
            icon: Icons.video_library,
            label: 'Highlights',
            onTap: onHighlightsTap,
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Section 6: Latest Commentary
  // ---------------------------------------------------------------------------

  Widget _buildLatestCommentary(
      BuildContext context, bool isDark, List<Ball> balls) {
    if (balls.isEmpty) return const SizedBox.shrink();
    final latest = balls.last;
    final text = _commentaryFor(latest);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _BallCircle(
            value: _ballLabel(latest),
            color: _ballColor(latest),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${latest.overNumber}.${latest.ballNumber}  $text',
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: _primaryText(isDark),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Section 7: Latest Over Summary Card
  // ---------------------------------------------------------------------------

  Widget _buildLatestOverCard(
      BuildContext context, bool isDark, List<Ball> balls) {
    if (balls.isEmpty) return const SizedBox.shrink();

    // Find the most recent over that has any balls.
    final lastOverNum = balls.last.overNumber;
    final overBalls =
        balls.where((b) => b.overNumber == lastOverNum).toList();
    if (overBalls.isEmpty) return const SizedBox.shrink();

    // Score at the end of this over (cumulative through last over ball).
    // Since `lastOverNum` is the highest over number present in this innings,
    // every ball in `balls` contributes to the cumulative tally.
    int cumulative = 0;
    int cumulativeWkts = 0;
    for (final b in balls) {
      cumulative += b.runsScored;
      if (b.isWicket) cumulativeWkts++;
    }

    final totalThisOver =
        overBalls.fold<int>(0, (s, b) => s + b.runsScored);

    // Two batsmen who batted in this over (by appearance).
    final batsmanIds = <String>[];
    for (final b in overBalls) {
      if (!batsmanIds.contains(b.batsmanId)) batsmanIds.add(b.batsmanId);
    }
    final bowlerId = overBalls.first.bowlerId;

    final cardColor = isDark ? AppColors.cardDark : AppColors.cardLightElevated;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row: Over X | score | balls | total
          Row(
            children: [
              Text(
                'Over ${lastOverNum + 1}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: _primaryText(isDark),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '$cumulative-$cumulativeWkts',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _secondaryText(isDark),
                ),
              ),
              const Spacer(),
              Text(
                '$totalThisOver run${totalThisOver == 1 ? '' : 's'}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _secondaryText(isDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Ball-by-ball circles for this over.
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: overBalls
                .map(
                  (b) => _BallCircle(
                    value: _ballLabel(b),
                    color: _ballColor(b),
                    size: 26,
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 12),
          // Batsmen lines.
          ...batsmanIds.map((id) {
            final stats = _batsmanStats(id, balls);
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${stats.name} ${stats.runs}(${stats.balls})',
                style: TextStyle(
                  fontSize: 13,
                  color: _primaryText(isDark),
                  fontWeight: FontWeight.w500,
                ),
              ),
            );
          }),
          // Bowler figures.
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              () {
                final s = _bowlerStats(bowlerId, balls);
                return '${s.name} ${_formatOvers(s.legalBalls)}-${s.maidens}-${s.runsConceded}-${s.wickets}';
              }(),
              style: TextStyle(
                fontSize: 13,
                color: _primaryText(isDark),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Divider(
            color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
            height: 1,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _LinkButton(
                label: 'Over Summary',
                isDark: isDark,
                onTap: () {},
              ),
              const SizedBox(width: 16),
              _LinkButton(
                label: 'View all overs',
                isDark: isDark,
                onTap: () {},
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Section 8: Top Performers (completed match only)
  // ---------------------------------------------------------------------------

  Widget _buildTopPerformers(
      BuildContext context, bool isDark, List<Ball> allBalls) {
    final theme = Theme.of(context);
    final topBatsmen = _computeTopBatsmen(allBalls, 2);
    final topBowlers = _computeTopBowlers(allBalls, 2);

    if (topBatsmen.isEmpty && topBowlers.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLightElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Divider(
                  color: AppColors.accent,
                  thickness: 1,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  'TOP PERFORMERS',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: AppColors.accent,
                  ),
                ),
              ),
              Expanded(
                child: Divider(
                  color: AppColors.accent,
                  thickness: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (topBatsmen.isNotEmpty) ...[
            Row(
              children: [
                Icon(Icons.sports_cricket,
                    size: 16, color: AppColors.info),
                const SizedBox(width: 6),
                Text(
                  'Top ${topBatsmen.length} Batsm${topBatsmen.length == 1 ? 'an' : 'en'}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _primaryText(isDark),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...topBatsmen.asMap().entries.map((entry) {
              final i = entry.key + 1;
              final s = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4, left: 22),
                child: Text(
                  '$i. ${s.name} ${s.runs}(${s.balls}) [4s:${s.fours} 6s:${s.sixes}]',
                  style: TextStyle(
                    fontSize: 13,
                    color: _primaryText(isDark),
                  ),
                ),
              );
            }),
            const SizedBox(height: 12),
          ],
          if (topBowlers.isNotEmpty) ...[
            Row(
              children: [
                Icon(Icons.sports_baseball,
                    size: 16, color: AppColors.wicket),
                const SizedBox(width: 6),
                Text(
                  'Top ${topBowlers.length} Bowler${topBowlers.length == 1 ? '' : 's'}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _primaryText(isDark),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...topBowlers.asMap().entries.map((entry) {
              final i = entry.key + 1;
              final s = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4, left: 22),
                child: Text(
                  '$i. ${s.name} ${s.wickets}/${s.runsConceded} (${_formatOvers(s.legalBalls)})',
                  style: TextStyle(
                    fontSize: 13,
                    color: _primaryText(isDark),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Section 9: Player of the Match
  // ---------------------------------------------------------------------------

  Widget _buildPlayerOfTheMatch(
      BuildContext context, bool isDark, List<Ball> allBalls) {
    final theme = Theme.of(context);
    final pom = _computePlayerOfTheMatch(allBalls);
    if (pom == null) return const SizedBox.shrink();

    final summary = StringBuffer();
    if (pom.runs > 0 || pom.balls > 0) {
      summary.write('${pom.runs}(${pom.balls})');
    }
    if (pom.wickets > 0) {
      if (summary.isNotEmpty) summary.write(' & ');
      summary
          .write('${pom.wickets}/${pom.runsConceded} (${_formatOvers(pom.legalBalls)})');
    }
    if (summary.isEmpty) summary.write('—');

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.accent.withOpacity(isDark ? 0.18 : 0.30),
            AppColors.primary.withOpacity(isDark ? 0.20 : 0.10),
          ],
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.accent.withOpacity(0.5)),
      ),
      child: Row(
        children: [
          _AvatarCircle(name: pom.name, radius: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PLAYER OF THE MATCH',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.accentDark,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  pom.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: _primaryText(isDark),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  summary.toString(),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: _secondaryText(isDark),
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.emoji_events,
              size: 28, color: AppColors.accent),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Section 10: Ball-by-Ball Commentary List
  // ---------------------------------------------------------------------------

  Widget _buildBallByBallList(
      BuildContext context, bool isDark, List<Ball> balls) {
    if (balls.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text(
          'No deliveries yet.',
          style: TextStyle(color: _secondaryText(isDark)),
        ),
      );
    }

    final reversed = balls.reversed.toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Commentary',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: _primaryText(isDark),
            ),
          ),
          const SizedBox(height: 8),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: reversed.length,
            separatorBuilder: (_, __) => Divider(
              height: 14,
              color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
            ),
            itemBuilder: (context, index) {
              final ball = reversed[index];
              final isHighlight = ball.isWicket ||
                  ball.baseRuns == 4 ||
                  ball.baseRuns == 6;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 38,
                        child: Text(
                          '${ball.overNumber}.${ball.ballNumber}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _secondaryText(isDark),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          _commentaryFor(ball),
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: _primaryText(isDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (isHighlight)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, left: 38),
                      child: _BallCircle(
                        value: _ballLabel(ball),
                        color: _ballColor(ball),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers: table rendering
  // ---------------------------------------------------------------------------

  Widget _tableCard({
    required bool isDark,
    required _TableHeader header,
    required List<Widget> rows,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLightElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          _tableHeaderRow(isDark, header),
          Divider(
            height: 12,
            color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
          ),
          ...rows,
        ],
      ),
    );
  }

  Widget _tableHeaderRow(bool isDark, _TableHeader header) {
    return Row(
      children: [
        Expanded(
          flex: 4,
          child: Text(
            header.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _secondaryText(isDark),
            ),
          ),
        ),
        ...header.cols.map(
          (c) => Expanded(
            flex: 1,
            child: Text(
              c,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _secondaryText(isDark),
              ),
            ),
          ),
        ),
        if (header.showArrow)
          SizedBox(
            width: 22,
            child: Icon(
              Icons.keyboard_arrow_right,
              size: 16,
              color: _secondaryText(isDark),
            ),
          ),
      ],
    );
  }

  Widget _tableRow({
    required bool isDark,
    required String name,
    bool isOnStrike = false,
    required List<String> cols,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight:
                          isOnStrike ? FontWeight.w700 : FontWeight.w500,
                      color: _primaryText(isDark),
                    ),
                  ),
                ),
                if (isOnStrike)
                  Padding(
                    padding: const EdgeInsets.only(left: 2),
                    child: Text(
                      '*',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ...cols.map(
            (c) => Expanded(
              flex: 1,
              child: Text(
                c,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: _primaryText(isDark),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 22,
            child: InkWell(
              onTap: () {},
              child: Icon(
                Icons.keyboard_arrow_right,
                size: 16,
                color: _secondaryText(isDark),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Stats computation (purely from balls, never trusting Player aggregates)
  // ---------------------------------------------------------------------------

  List<Ball> _currentInningsBalls() {
    return match.currentInnings == 1
        ? List<Ball>.from(match.innings1Balls)
        : List<Ball>.from(match.innings2Balls);
  }

  _BatsmanRow _batsmanStats(String id, List<Ball> balls) {
    final name = _findPlayer(id)?.name ?? 'Player';

    int runs = 0;
    int ballsFaced = 0;
    int fours = 0;
    int sixes = 0;

    for (final b in balls) {
      if (b.batsmanId != id) continue;
      // Wide: batsman didn't face it.
      if (b.isWide) continue;
      ballsFaced += 1;

      if (b.isLegBye || b.isBye) {
        // Runs go to extras, batsman gets 0.
        continue;
      }

      if (b.isNoBall) {
        // Only base runs go to batsman (the +1 penalty is extras).
        runs += b.baseRuns;
        if (b.baseRuns == 4) fours += 1;
        if (b.baseRuns == 6) sixes += 1;
      } else {
        runs += b.runsScored;
        if (b.baseRuns == 4) fours += 1;
        if (b.baseRuns == 6) sixes += 1;
      }
    }

    return _BatsmanRow(
      id: id,
      name: name,
      runs: runs,
      balls: ballsFaced,
      fours: fours,
      sixes: sixes,
    );
  }

  _BowlerRow _bowlerStats(String id, List<Ball> balls) {
    final name = _findPlayer(id)?.name ?? 'Bowler';

    int legalBalls = 0;
    int runsConceded = 0;
    int wickets = 0;
    int maidens = 0;

    for (final b in balls) {
      if (b.bowlerId != id) continue;

      // Legal balls = neither wide nor no-ball.
      if (!b.isWide && !b.isNoBall) {
        legalBalls += 1;
      }

      // Runs conceded: bye/leg-bye not charged to bowler.
      if (!b.isLegBye && !b.isBye) {
        runsConceded += b.runsScored;
      }

      // Bowler-credited wickets: exclude run-out / retired.
      if (b.isWicket &&
          b.wicketType != WicketType.runOut &&
          b.wicketType != WicketType.retiredHurt &&
          b.wicketType != WicketType.retiredOut) {
        wickets += 1;
      }
    }

    // Compute maidens by walking complete overs by this bowler.
    final byOver = <int, List<Ball>>{};
    for (final b in balls) {
      if (b.bowlerId != id) continue;
      byOver.putIfAbsent(b.overNumber, () => []).add(b);
    }
    byOver.forEach((over, list) {
      final legal = list.where((b) => !b.isWide && !b.isNoBall).toList();
      if (legal.length >= 6 &&
          legal.every((b) => b.runsScored == 0 && !b.isWicket)) {
        // Already counted — treat over as maiden once.
        maidens += 1;
      }
    });

    return _BowlerRow(
      id: id,
      name: name,
      legalBalls: legalBalls,
      runsConceded: runsConceded,
      wickets: wickets,
      maidens: maidens,
    );
  }

  _Partnership _currentPartnership(List<Ball> balls) {
    // Walk backwards from the last delivery to the most recent wicket
    // (or the start of the innings) to compute the live partnership.
    int runs = 0;
    int ballsFaced = 0;
    for (var i = balls.length - 1; i >= 0; i--) {
      final b = balls[i];
      if (b.isWicket && i != balls.length - 1) {
        // Stop: we've reached the wicket that ended the previous partnership.
        // (If the latest ball IS a wicket, we still want to include the
        // partnership up to that point.)
        break;
      }
      runs += b.runsScored;
      if (!b.isWide && !b.isNoBall) ballsFaced += 1;
      if (b.isWicket) break; // include the wicket ball, then stop.
    }
    return _Partnership(runs: runs, balls: ballsFaced);
  }

  // ---------------------------------------------------------------------------
  // Top performers across both innings
  // ---------------------------------------------------------------------------

  List<_BatsmanRow> _computeTopBatsmen(List<Ball> allBalls, int topN) {
    final ids = <String>{};
    for (final b in allBalls) {
      ids.add(b.batsmanId);
    }
    final list = ids
        .map((id) => _batsmanStats(id, allBalls))
        .where((s) => s.balls > 0 || s.runs > 0)
        .toList()
      ..sort((a, b) {
        final cmp = b.runs.compareTo(a.runs);
        if (cmp != 0) return cmp;
        // Tie-break: fewer balls = higher SR.
        return a.balls.compareTo(b.balls);
      });
    return list.take(topN).toList();
  }

  List<_BowlerRow> _computeTopBowlers(List<Ball> allBalls, int topN) {
    final ids = <String>{};
    for (final b in allBalls) {
      ids.add(b.bowlerId);
    }
    final list = ids
        .map((id) => _bowlerStats(id, allBalls))
        .where((s) => s.legalBalls > 0)
        .toList()
      ..sort((a, b) {
        final cmp = b.wickets.compareTo(a.wickets);
        if (cmp != 0) return cmp;
        // Tie-break: lower economy.
        final ea = a.legalBalls == 0
            ? double.infinity
            : (a.runsConceded * 6) / a.legalBalls;
        final eb = b.legalBalls == 0
            ? double.infinity
            : (b.runsConceded * 6) / b.legalBalls;
        return ea.compareTo(eb);
      });
    return list.take(topN).toList();
  }

  _PlayerOfTheMatch? _computePlayerOfTheMatch(List<Ball> allBalls) {
    if (allBalls.isEmpty) return null;
    final ids = <String>{};
    for (final b in allBalls) {
      ids.add(b.batsmanId);
      ids.add(b.bowlerId);
    }

    _PlayerOfTheMatch? best;
    double bestImpact = -1;

    for (final id in ids) {
      final bat = _batsmanStats(id, allBalls);
      final bowl = _bowlerStats(id, allBalls);
      // Simple impact score: runs + wickets*20 - economy bonus.
      final eco = bowl.legalBalls == 0
          ? 0.0
          : (bowl.runsConceded * 6) / bowl.legalBalls;
      final ecoBonus = bowl.legalBalls > 0 ? (10 - eco).clamp(0, 10) : 0;
      final impact =
          bat.runs.toDouble() + (bowl.wickets * 20) + ecoBonus.toDouble();
      if (impact > bestImpact) {
        bestImpact = impact;
        best = _PlayerOfTheMatch(
          id: id,
          name: _findPlayer(id)?.name ?? 'Player',
          runs: bat.runs,
          balls: bat.balls,
          wickets: bowl.wickets,
          runsConceded: bowl.runsConceded,
          legalBalls: bowl.legalBalls,
        );
      }
    }
    return best;
  }

  // ---------------------------------------------------------------------------
  // Player lookup
  // ---------------------------------------------------------------------------

  Player? _findPlayer(String id) {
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
    return null;
  }

  // ---------------------------------------------------------------------------
  // Ball-circle labels & colors
  // ---------------------------------------------------------------------------

  String _ballLabel(Ball b) {
    if (b.isWicket) return 'W';
    if (b.isWide) return 'Wd${b.runsScored > 1 ? '+${b.runsScored - 1}' : ''}';
    if (b.isNoBall) return 'Nb${b.baseRuns > 0 ? '+${b.baseRuns}' : ''}';
    if (b.isLegBye) return 'Lb${b.runsScored}';
    if (b.isBye) return 'B${b.runsScored}';
    return b.runsScored.toString();
  }

  Color _ballColor(Ball b) {
    if (b.isWicket) return AppColors.wicket;
    if (b.isWide || b.isNoBall) return AppColors.extra;
    if (b.isLegBye || b.isBye) return AppColors.extra;
    return AppColors.ballColor(b.runsScored);
  }

  // ---------------------------------------------------------------------------
  // Commentary fallback generator
  // ---------------------------------------------------------------------------

  String _commentaryFor(Ball b) {
    if (b.commentary != null && b.commentary!.trim().isNotEmpty) {
      return b.commentary!;
    }

    final batsman = _findPlayer(b.batsmanId)?.name ?? 'Batsman';
    final bowler = _findPlayer(b.bowlerId)?.name ?? 'Bowler';

    if (b.isWicket) {
      final outId = b.outBatsmanId ?? b.batsmanId;
      final outName = _findPlayer(outId)?.name ?? 'Batsman';
      switch (b.wicketType) {
        case WicketType.bowled:
          return '$bowler to $outName, BOWLED!! Castled.';
        case WicketType.caught:
          final catcher = b.caughtById != null
              ? _findPlayer(b.caughtById!)?.name
              : null;
          return '$bowler to $outName, OUT Caught${catcher != null ? ' by $catcher' : ''}!!';
        case WicketType.lbw:
          return '$bowler to $outName, OUT LBW!!';
        case WicketType.stumped:
          return '$bowler to $outName, STUMPED!!';
        case WicketType.runOut:
          final eff = b.runOutById != null
              ? _findPlayer(b.runOutById!)?.name
              : null;
          return 'RUN OUT! $outName${eff != null ? ' run out by $eff' : ''}.';
        case WicketType.hitWicket:
          return '$bowler to $outName, HIT WICKET!!';
        case WicketType.retiredHurt:
          return '$outName retired hurt.';
        case WicketType.retiredOut:
          return '$outName retired out.';
        default:
          return 'WICKET! $outName departs.';
      }
    }

    if (b.isWide) {
      final extra = b.runsScored;
      return 'Wide ball, $extra extra${extra == 1 ? '' : 's'}.';
    }
    if (b.isNoBall) {
      if (b.baseRuns == 0) {
        return 'No ball! $bowler oversteps.';
      }
      return 'No ball! $batsman gets ${b.baseRuns} off the free shot.';
    }
    if (b.isLegBye) {
      return '$bowler to $batsman, ${b.runsScored} leg bye${b.runsScored == 1 ? '' : 's'}.';
    }
    if (b.isBye) {
      return '$bowler to $batsman, ${b.runsScored} bye${b.runsScored == 1 ? '' : 's'}.';
    }

    final r = b.runsScored;
    if (r == 0) return '$bowler to $batsman, no run.';
    if (r == 4) return '$bowler to $batsman, FOUR!';
    if (r == 6) return '$bowler to $batsman, SIX!';
    return '$bowler to $batsman, $r run${r == 1 ? '' : 's'}.';
  }

  // ---------------------------------------------------------------------------
  // Misc formatting & color helpers
  // ---------------------------------------------------------------------------

  String _formatOvers(int legalBalls) {
    final overs = legalBalls ~/ 6;
    final balls = legalBalls % 6;
    return '$overs.$balls';
  }

  Color _primaryText(bool isDark) =>
      isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
  Color _secondaryText(bool isDark) =>
      isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
}

// =============================================================================
// Internal data containers
// =============================================================================

class _TableHeader {
  final String label;
  final List<String> cols;
  final bool showArrow;
  const _TableHeader({
    required this.label,
    required this.cols,
    this.showArrow = false,
  });
}

class _BatsmanRow {
  final String id;
  final String name;
  final int runs;
  final int balls;
  final int fours;
  final int sixes;
  final bool isOnStrike;
  const _BatsmanRow({
    required this.id,
    required this.name,
    required this.runs,
    required this.balls,
    required this.fours,
    required this.sixes,
    this.isOnStrike = false,
  });

  _BatsmanRow copyWith({bool? isOnStrike}) => _BatsmanRow(
        id: id,
        name: name,
        runs: runs,
        balls: balls,
        fours: fours,
        sixes: sixes,
        isOnStrike: isOnStrike ?? this.isOnStrike,
      );
}

class _BowlerRow {
  final String id;
  final String name;
  final int legalBalls;
  final int runsConceded;
  final int wickets;
  final int maidens;
  final bool isCurrent;
  const _BowlerRow({
    required this.id,
    required this.name,
    required this.legalBalls,
    required this.runsConceded,
    required this.wickets,
    required this.maidens,
    this.isCurrent = false,
  });

  _BowlerRow copyWith({bool? isCurrent}) => _BowlerRow(
        id: id,
        name: name,
        legalBalls: legalBalls,
        runsConceded: runsConceded,
        wickets: wickets,
        maidens: maidens,
        isCurrent: isCurrent ?? this.isCurrent,
      );
}

class _Partnership {
  final int runs;
  final int balls;
  const _Partnership({required this.runs, required this.balls});
}

class _PlayerOfTheMatch {
  final String id;
  final String name;
  final int runs;
  final int balls;
  final int wickets;
  final int runsConceded;
  final int legalBalls;
  const _PlayerOfTheMatch({
    required this.id,
    required this.name,
    required this.runs,
    required this.balls,
    required this.wickets,
    required this.runsConceded,
    required this.legalBalls,
  });
}

// =============================================================================
// Reusable mini widgets
// =============================================================================

/// First-letter avatar with a deterministic color based on the player's name.
class _AvatarCircle extends StatelessWidget {
  final String name;
  final double radius;
  const _AvatarCircle({required this.name, this.radius = 16});

  static const _palette = <Color>[
    Colors.blue,
    Colors.green,
    Colors.orange,
    Colors.purple,
    Colors.teal,
    Colors.indigo,
    Colors.pink,
    Colors.brown,
    Colors.deepOrange,
    Colors.cyan,
  ];

  static Color _avatarColor(String name) {
    if (name.isEmpty) return _palette.first;
    return _palette[name.hashCode.abs() % _palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final letter = name.isNotEmpty ? name.characters.first.toUpperCase() : '?';
    return CircleAvatar(
      radius: radius,
      backgroundColor: _avatarColor(name),
      child: Text(
        letter,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: radius * 0.85,
        ),
      ),
    );
  }
}

/// A small colored circle representing a single delivery (run/wicket/extra).
class _BallCircle extends StatelessWidget {
  final String value;
  final Color color;
  final double size;
  const _BallCircle({
    required this.value,
    required this.color,
    this.size = 24,
  });

  @override
  Widget build(BuildContext context) {
    // Choose foreground color based on background luminance for legibility.
    final brightness = ThemeData.estimateBrightnessForColor(color);
    final fg = brightness == Brightness.dark ? Colors.white : Colors.black87;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.black.withOpacity(0.15),
          width: 0.5,
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Text(
            value,
            style: TextStyle(
              fontSize: size * 0.45,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

/// Quick-action chip used in the horizontal chips row.
class _QuickChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool isDark;

  const _QuickChip({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor =
        isDark ? AppColors.dividerDark : AppColors.dividerLight;
    final bg = isDark ? AppColors.cardDark : AppColors.cardLight;
    final fg = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;

    return Material(
      color: bg,
      shape: StadiumBorder(
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: AppColors.primaryLight),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small text-based link button (e.g., "Over Summary >").
class _LinkButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool isDark;
  const _LinkButton({
    required this.label,
    required this.onTap,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.info,
            ),
          ),
          Icon(Icons.chevron_right, size: 16, color: AppColors.info),
        ],
      ),
    );
  }
}
