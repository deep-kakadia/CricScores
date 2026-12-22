import 'dart:math';

import 'package:flutter/material.dart';

import '../../models/ball.dart';
import '../../models/player.dart';
import '../../database/database_helper.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';

/// Player career stats page with batting, bowling, fielding summaries,
/// wagon wheel (shot chart), and performance bar chart.
class PlayerProfileScreen extends StatefulWidget {
  final Player player;

  const PlayerProfileScreen({super.key, required this.player});

  @override
  State<PlayerProfileScreen> createState() => _PlayerProfileScreenState();
}

class _PlayerProfileScreenState extends State<PlayerProfileScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;

  bool _isLoading = true;
  Map<String, dynamic> _career = {};
  List<Map<String, dynamic>> _recentInnings = [];
  List<_ShotPoint> _shotPoints = [];

  Player get player => widget.player;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    final career = await _db.getPlayerCareerStats(player.id);

    // Load recent innings scores from ball data
    final db = await _db.database;
    final inningsRows = await db.rawQuery('''
      SELECT b.matchId, b.innings,
        SUM(CASE WHEN b.isLegBye = 0 AND b.isBye = 0 AND b.isWide = 0
            THEN b.runsScored ELSE 0 END) as runs,
        SUM(CASE WHEN b.isWide = 0 THEN 1 ELSE 0 END) as ballsFaced,
        SUM(CASE WHEN b.baseRuns = 4 AND b.isLegBye = 0 AND b.isBye = 0
            THEN 1 ELSE 0 END) as fours,
        SUM(CASE WHEN b.baseRuns = 6 AND b.isLegBye = 0 AND b.isBye = 0
            THEN 1 ELSE 0 END) as sixes,
        m.createdAt,
        CASE WHEN m.battingTeamId = (
          SELECT teamId FROM match_players WHERE matchId = b.matchId AND playerId = ? LIMIT 1
        ) THEN
          CASE WHEN b.innings = 1 THEN
            (SELECT name FROM teams WHERE id = m.team2Id)
          ELSE
            (SELECT name FROM teams WHERE id = m.team1Id)
          END
        ELSE
          CASE WHEN b.innings = 1 THEN
            (SELECT name FROM teams WHERE id = m.team1Id)
          ELSE
            (SELECT name FROM teams WHERE id = m.team2Id)
          END
        END as opponentName
      FROM balls b
      INNER JOIN matches m ON b.matchId = m.id
      WHERE b.batsmanId = ? AND b.isWide = 0
      GROUP BY b.matchId, b.innings
      ORDER BY m.createdAt DESC
      LIMIT 10
    ''', [player.id, player.id]);

    // Load shot zone data for wagon wheel
    final shotRows = await db.rawQuery('''
      SELECT shotZone, baseRuns FROM balls
      WHERE batsmanId = ? AND shotZone IS NOT NULL AND isWide = 0
    ''', [player.id]);

    final shots = <_ShotPoint>[];
    for (final row in shotRows) {
      final zone = row['shotZone'] as String?;
      final runs = row['baseRuns'] as int? ?? 0;
      if (zone != null && zone.isNotEmpty) {
        shots.add(_ShotPoint.fromZone(zone, runs));
      }
    }

    if (mounted) {
      setState(() {
        _career = career;
        _recentInnings = inningsRows.map((r) => Map<String, dynamic>.from(r)).toList();
        _shotPoints = shots;
        _isLoading = false;
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(player.name),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Player header
                  _buildPlayerHeader(context),
                  const SizedBox(height: 12),

                  // Batting stats
                  _buildBattingCard(context),
                  const SizedBox(height: 8),

                  // Bowling stats
                  _buildBowlingCard(context),
                  const SizedBox(height: 8),

                  // Fielding stats
                  _buildFieldingCard(context),
                  const SizedBox(height: 12),

                  // Wagon wheel
                  if (_shotPoints.isNotEmpty) ...[
                    _buildWagonWheel(context),
                    const SizedBox(height: 12),
                  ],

                  // Performance graph
                  if (_recentInnings.isNotEmpty) ...[
                    _buildPerformanceGraph(context),
                    const SizedBox(height: 12),
                  ],

                  // Recent matches
                  _buildRecentMatches(context),
                  const SizedBox(height: 16),
                ],
              ),
            ),
    );
  }

  // ---------------------------------------------------------------------------
  // Player header
  // ---------------------------------------------------------------------------

  Widget _buildPlayerHeader(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final totalMatches = _career['totalMatches'] ?? 0;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: AppColors.primary,
              child: Text(
                player.name.isNotEmpty ? player.name[0].toUpperCase() : '?',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    player.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$totalMatches Match${totalMatches == 1 ? '' : 'es'}',
                    style: theme.textTheme.bodySmall?.copyWith(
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
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Batting card
  // ---------------------------------------------------------------------------

  Widget _buildBattingCard(BuildContext context) {
    final theme = Theme.of(context);
    final batting = _career['batting'] as Map<String, dynamic>? ?? {};
    final runs = batting['totalRuns'] ?? 0;
    final ballsFaced = batting['ballsFaced'] ?? 0;
    final avg = (batting['average'] as num?)?.toStringAsFixed(1) ?? '0.0';
    final sr = (batting['strikeRate'] as num?)?.toStringAsFixed(1) ?? '0.0';
    final hs = batting['highestScore'] ?? 0;
    final fifties = batting['fifties'] ?? 0;
    final hundreds = batting['hundreds'] ?? 0;
    final fours = batting['fours'] ?? 0;
    final sixes = batting['sixes'] ?? 0;
    final matches = batting['matchesBatted'] ?? 0;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.sports_cricket_rounded,
                    size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
                Text(
                  'Batting',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildStatTile(context, 'Matches', '$matches'),
                _buildStatTile(context, 'Innings', '$matches'),
                _buildStatTile(context, 'Runs', '$runs'),
                _buildStatTile(context, 'Balls', '$ballsFaced'),
                _buildStatTile(context, 'Avg', avg),
                _buildStatTile(context, 'SR', sr),
                _buildStatTile(context, 'HS', '$hs'),
                _buildStatTile(context, '50s', '$fifties'),
                _buildStatTile(context, '100s', '$hundreds'),
                _buildStatTile(context, '4s', '$fours',
                    valueColor: AppColors.four),
                _buildStatTile(context, '6s', '$sixes',
                    valueColor: AppColors.six),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bowling card
  // ---------------------------------------------------------------------------

  Widget _buildBowlingCard(BuildContext context) {
    final theme = Theme.of(context);
    final bowling = _career['bowling'] as Map<String, dynamic>? ?? {};
    final matchesBowled = bowling['matchesBowled'] ?? 0;
    final wickets = bowling['totalWickets'] ?? 0;
    final totalBalls = bowling['totalBallsDelivered'] ?? bowling['legalBalls'] ?? 0;
    final totalRuns = bowling['totalRunsConceded'] ?? 0;
    final avg = (bowling['average'] as num?)?.toStringAsFixed(1) ?? '0.0';
    final eco = (bowling['economy'] as num?)?.toStringAsFixed(1) ?? '0.0';
    final sr = (bowling['strikeRate'] as num?)?.toStringAsFixed(1) ?? '0.0';
    final bestW = bowling['bestBowlingWickets'] ?? 0;
    final bestR = bowling['bestBowlingRuns'] ?? 0;
    final overs = bowling['overs'] ?? '0.0';
    final threeW = bowling['threeWicketHauls'] ?? 0;
    final fiveW = bowling['fiveWicketHauls'] ?? 0;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.sports_rounded,
                    size: 18, color: AppColors.wicket),
                const SizedBox(width: 8),
                Text(
                  'Bowling',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildStatTile(context, 'Matches', '$matchesBowled'),
                _buildStatTile(context, 'Innings', '$matchesBowled'),
                _buildStatTile(context, 'Wickets', '$wickets',
                    valueColor: AppColors.wicket),
                _buildStatTile(context, 'Runs', '$totalRuns'),
                _buildStatTile(context, 'Balls', '$totalBalls'),
                _buildStatTile(context, 'Overs', overs.toString()),
                _buildStatTile(context, 'Avg', avg),
                _buildStatTile(context, 'SR', sr),
                _buildStatTile(context, 'Eco', eco),
                _buildStatTile(context, 'Best', '$bestW/$bestR'),
                _buildStatTile(context, '3W', '$threeW'),
                _buildStatTile(context, '5W', '$fiveW'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Fielding card
  // ---------------------------------------------------------------------------

  Widget _buildFieldingCard(BuildContext context) {
    final theme = Theme.of(context);
    final fielding = _career['fielding'] as Map<String, dynamic>? ?? {};
    final catches = fielding['catches'] ?? 0;
    final runOuts = fielding['runOuts'] ?? 0;
    final stumpings = fielding['stumpings'] ?? 0;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.catching_pokemon_rounded,
                    size: 18, color: AppColors.success),
                const SizedBox(width: 8),
                Text(
                  'Fielding',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildStatTile(context, 'Catches', '$catches'),
                _buildStatTile(context, 'Run Outs', '$runOuts'),
                _buildStatTile(context, 'Stumpings', '$stumpings'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Stat tile helper
  // ---------------------------------------------------------------------------

  Widget _buildStatTile(BuildContext context, String label, String value,
      {Color? valueColor}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      width: 80,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDarkElevated : AppColors.cardLightElevated,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: isDark
                  ? AppColors.textTertiaryDark
                  : AppColors.textTertiaryLight,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Wagon wheel (shot chart)
  // ---------------------------------------------------------------------------

  Widget _buildWagonWheel(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.radar_rounded,
                    size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
                Text(
                  'Wagon Wheel',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 220,
              child: CustomPaint(
                size: const Size(double.infinity, 220),
                painter: _WagonWheelPainter(
                  shots: _shotPoints,
                  isDark: isDark,
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Legend
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _legendDot(AppColors.dotBall, '0'),
                const SizedBox(width: 12),
                _legendDot(AppColors.two, '1-2'),
                const SizedBox(width: 12),
                _legendDot(AppColors.four, '4'),
                const SizedBox(width: 12),
                _legendDot(AppColors.six, '6'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: theme.textTheme.labelSmall),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Performance graph (runs per innings bar chart)
  // ---------------------------------------------------------------------------

  Widget _buildPerformanceGraph(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final innings = _recentInnings.reversed.toList(); // chronological order
    if (innings.isEmpty) return const SizedBox.shrink();

    final maxRuns = innings
        .map((i) => (i['runs'] as int?) ?? 0)
        .reduce((a, b) => a > b ? a : b);
    final chartMax = maxRuns > 0 ? maxRuns.toDouble() : 50.0;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.bar_chart_rounded,
                    size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
                Text(
                  'Recent Performance',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 160,
              child: CustomPaint(
                size: const Size(double.infinity, 160),
                painter: _BarChartPainter(
                  values: innings
                      .map((i) => ((i['runs'] as int?) ?? 0).toDouble())
                      .toList(),
                  maxValue: chartMax,
                  isDark: isDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Recent matches
  // ---------------------------------------------------------------------------

  Widget _buildRecentMatches(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (_recentInnings.isEmpty) {
      return Card(
        margin: const EdgeInsets.symmetric(horizontal: 12),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Column(
              children: [
                Icon(
                  Icons.inbox_rounded,
                  size: 40,
                  color: theme.iconTheme.color?.withValues(alpha: 0.3),
                ),
                const SizedBox(height: 8),
                Text(
                  'No match data available',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recent Innings',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ..._recentInnings.map((inn) {
              final runs = (inn['runs'] as int?) ?? 0;
              final balls = (inn['ballsFaced'] as int?) ?? 0;
              final fours = (inn['fours'] as int?) ?? 0;
              final sixes = (inn['sixes'] as int?) ?? 0;
              final opponent = inn['opponentName'] as String? ?? 'Unknown';
              final sr = balls > 0
                  ? (runs / balls * 100).toStringAsFixed(1)
                  : '0.0';

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    // Runs
                    Container(
                      width: 48,
                      height: 36,
                      decoration: BoxDecoration(
                        color: runs >= 50
                            ? AppColors.accent.withValues(alpha: 0.15)
                            : (isDark
                                ? AppColors.cardDarkElevated
                                : AppColors.cardLightElevated),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '$runs',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: runs >= 100
                              ? AppColors.accent
                              : (runs >= 50
                                  ? AppColors.primaryLight
                                  : null),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'vs $opponent',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '$balls balls | $fours x4 | $sixes x6 | SR $sr',
                            style: theme.textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Shot point for wagon wheel
// =============================================================================

class _ShotPoint {
  final double x; // -1 to 1 (left to right)
  final double y; // -1 to 1 (bottom to top)
  final int runs;

  _ShotPoint({required this.x, required this.y, required this.runs});

  /// Parses a shot zone string like "cover", "midwicket", "fine_leg" into
  /// approximate x,y coordinates on the wagon wheel.
  factory _ShotPoint.fromZone(String zone, int runs) {
    final rng = Random(zone.hashCode);
    final jitterX = (rng.nextDouble() - 0.5) * 0.3;
    final jitterY = (rng.nextDouble() - 0.5) * 0.3;

    double x = 0, y = 0;
    final z = zone.toLowerCase().replaceAll(' ', '_');

    switch (z) {
      case 'cover':
      case 'covers':
        x = 0.5;
        y = 0.4;
        break;
      case 'extra_cover':
        x = 0.4;
        y = 0.6;
        break;
      case 'mid_off':
        x = 0.2;
        y = 0.7;
        break;
      case 'mid_on':
        x = -0.2;
        y = 0.7;
        break;
      case 'midwicket':
      case 'mid_wicket':
        x = -0.5;
        y = 0.4;
        break;
      case 'square_leg':
        x = -0.7;
        y = 0.1;
        break;
      case 'fine_leg':
        x = -0.6;
        y = -0.5;
        break;
      case 'leg_side':
        x = -0.5;
        y = 0.0;
        break;
      case 'off_side':
        x = 0.5;
        y = 0.0;
        break;
      case 'point':
        x = 0.7;
        y = 0.1;
        break;
      case 'third_man':
        x = 0.6;
        y = -0.5;
        break;
      case 'long_on':
        x = -0.15;
        y = 0.85;
        break;
      case 'long_off':
        x = 0.15;
        y = 0.85;
        break;
      case 'deep_midwicket':
        x = -0.6;
        y = 0.55;
        break;
      case 'deep_cover':
        x = 0.6;
        y = 0.55;
        break;
      case 'straight':
        x = 0.0;
        y = 0.8;
        break;
      case 'backward_point':
        x = 0.6;
        y = -0.2;
        break;
      case 'gully':
        x = 0.5;
        y = -0.3;
        break;
      case 'slip':
        x = 0.35;
        y = -0.5;
        break;
      default:
        x = rng.nextDouble() * 2 - 1;
        y = rng.nextDouble() * 2 - 1;
    }

    x = (x + jitterX).clamp(-1.0, 1.0);
    y = (y + jitterY).clamp(-1.0, 1.0);

    return _ShotPoint(x: x, y: y, runs: runs);
  }

  Color get color {
    if (runs == 0) return AppColors.dotBall;
    if (runs <= 2) return AppColors.two;
    if (runs == 4) return AppColors.four;
    if (runs >= 6) return AppColors.six;
    return AppColors.three;
  }
}

// =============================================================================
// Wagon wheel painter
// =============================================================================

class _WagonWheelPainter extends CustomPainter {
  final List<_ShotPoint> shots;
  final bool isDark;

  _WagonWheelPainter({required this.shots, required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) / 2 - 10;

    // Draw ground circle
    final groundPaint = Paint()
      ..color = isDark
          ? AppColors.primaryDark.withValues(alpha: 0.2)
          : AppColors.primaryLight.withValues(alpha: 0.1)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, groundPaint);

    // Draw boundary
    final boundaryPaint = Paint()
      ..color = isDark ? AppColors.dividerDark : AppColors.dividerLight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, radius, boundaryPaint);

    // Draw inner circle (30-yard circle)
    final innerPaint = Paint()
      ..color = (isDark ? AppColors.dividerDark : AppColors.dividerLight)
          .withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(center, radius * 0.45, innerPaint);

    // Draw pitch rectangle
    final pitchRect = Rect.fromCenter(
      center: center,
      width: radius * 0.08,
      height: radius * 0.3,
    );
    final pitchPaint = Paint()
      ..color = isDark
          ? AppColors.accentDark.withValues(alpha: 0.3)
          : AppColors.accentLight.withValues(alpha: 0.3)
      ..style = PaintingStyle.fill;
    canvas.drawRect(pitchRect, pitchPaint);

    // Draw shot dots
    for (final shot in shots) {
      final dx = center.dx + shot.x * radius * 0.9;
      // Flip y: positive y should go up (toward long-on/long-off)
      final dy = center.dy - shot.y * radius * 0.9;
      final dotPaint = Paint()
        ..color = shot.color.withValues(alpha: 0.8)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(dx, dy), 4, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WagonWheelPainter oldDelegate) {
    return oldDelegate.shots != shots || oldDelegate.isDark != isDark;
  }
}

// =============================================================================
// Bar chart painter
// =============================================================================

class _BarChartPainter extends CustomPainter {
  final List<double> values;
  final double maxValue;
  final bool isDark;

  _BarChartPainter({
    required this.values,
    required this.maxValue,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;

    final barWidth = (size.width - 20) / values.length - 4;
    final chartHeight = size.height - 24; // leave room for labels
    final max = maxValue > 0 ? maxValue : 1.0;

    // Baseline
    final basePaint = Paint()
      ..color = isDark ? AppColors.dividerDark : AppColors.dividerLight
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(10, chartHeight),
      Offset(size.width - 10, chartHeight),
      basePaint,
    );

    for (int i = 0; i < values.length; i++) {
      final barHeight = (values[i] / max) * (chartHeight - 8);
      final x = 12 + i * (barWidth + 4);
      final y = chartHeight - barHeight;

      // Bar
      final barRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, barWidth, barHeight),
        const Radius.circular(3),
      );

      Color barColor;
      if (values[i] >= 100) {
        barColor = AppColors.accent;
      } else if (values[i] >= 50) {
        barColor = AppColors.primaryLight;
      } else {
        barColor = AppColors.primary.withValues(alpha: 0.6);
      }

      final barPaint = Paint()
        ..color = barColor
        ..style = PaintingStyle.fill;
      canvas.drawRRect(barRect, barPaint);

      // Value label
      final textPainter = TextPainter(
        text: TextSpan(
          text: '${values[i].toInt()}',
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w600,
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(x + (barWidth - textPainter.width) / 2, y - 14),
      );

      // Innings label
      final labelPainter = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: TextStyle(
            fontSize: 8,
            color: isDark
                ? AppColors.textTertiaryDark
                : AppColors.textTertiaryLight,
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      labelPainter.layout();
      labelPainter.paint(
        canvas,
        Offset(x + (barWidth - labelPainter.width) / 2, chartHeight + 4),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BarChartPainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.maxValue != maxValue ||
        oldDelegate.isDark != isDark;
  }
}
