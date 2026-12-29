import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/ball.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../models/team.dart';
import '../engines/rule_engine.dart';
import '../theme/app_colors.dart';
import '../utils/match_view.dart';
import 'match_widgets.dart';
import 'wagon_wheel.dart';

/// Graphs tab for completed (or live) match visualisations.
///
/// Contains four sub-tabs (chips at the top):
///   1. Ball Map           — grid of every ball coloured by outcome
///   2. Win Probability    — line chart of win % across the match
///   3. Partnerships       — list of partnerships per innings
///   4. Over Runs          — bar chart of runs scored per over
///
/// The widget is self-contained: all stats are derived from the
/// [CricketMatch.innings1Balls] / [innings2Balls] lists, so it works equally
/// well for in-progress and completed matches without trusting potentially
/// stale aggregate fields.
class GraphsTabWidget extends StatefulWidget {
  final CricketMatch match;

  const GraphsTabWidget({super.key, required this.match});

  @override
  State<GraphsTabWidget> createState() => _GraphsTabWidgetState();
}

class _GraphsTabWidgetState extends State<GraphsTabWidget> {
  static const _subTabs = <String>[
    'Runs per over',
    'Wagon wheel',
    'Win chance',
    'Partnerships',
    'Ball by ball',
  ];

  int _selectedTab = 0;

  CricketMatch get match => widget.match;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        _buildSubTabBar(isDark),
        const SizedBox(height: 12),
        Expanded(
          child: _buildSelectedTab(isDark),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Sub-tab bar
  // ---------------------------------------------------------------------------

  Widget _buildSubTabBar(bool isDark) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: List.generate(_subTabs.length, (i) {
          final selected = _selectedTab == i;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(_subTabs[i]),
              selected: selected,
              onSelected: (_) => setState(() => _selectedTab = i),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildSelectedTab(bool isDark) {
    switch (_selectedTab) {
      case 4:
        return _BallMapTab(match: match, isDark: isDark);
      case 1:
        return _WagonWheelTab(match: match, isDark: isDark);
      case 2:
        return _WinProbabilityTab(match: match, isDark: isDark);
      case 3:
        return _PartnershipsTab(match: match, isDark: isDark);
      case 0:
        return _OverRunsTab(match: match, isDark: isDark);
      default:
        return const SizedBox.shrink();
    }
  }
}

// =============================================================================
// Shared helpers
// =============================================================================

Player? _findPlayerById(CricketMatch match, String? id) {
  if (id == null || id.isEmpty) return null;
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

String _playerName(CricketMatch match, String? id, {String fallback = '—'}) {
  final p = _findPlayerById(match, id);
  return p?.name ?? fallback;
}

Team _battingTeamForInnings(CricketMatch match, int innings) {
  final view = MatchView.regular(match);
  return innings == 1 ? view.first.team : view.second.team;
}

// =============================================================================
// Sub-tab 1: Ball Map
// =============================================================================

class _BallMapTab extends StatefulWidget {
  final CricketMatch match;
  final bool isDark;
  const _BallMapTab({required this.match, required this.isDark});

  @override
  State<_BallMapTab> createState() => _BallMapTabState();
}

class _BallMapTabState extends State<_BallMapTab> {
  int _innings = 1;
  String? _bowlerFilter; // null = All
  String? _batterFilter; // null = All

  CricketMatch get match => widget.match;

  List<Ball> get _innings1Balls => MatchView.regular(match).first.balls;
  List<Ball> get _innings2Balls => MatchView.regular(match).second.balls;

  List<Ball> get _balls => _innings == 1 ? _innings1Balls : _innings2Balls;

  bool _hasInningsTwo() => _innings2Balls.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    // If user selected innings 2 but there are no balls, fall back.
    if (_innings == 2 && !_hasInningsTwo()) _innings = 1;

    final balls = _balls;
    final totalOvers = match.config.totalOvers;
    final maxOver = balls.isEmpty
        ? 0
        : balls.map((b) => b.overNumber).reduce(math.max);
    final overCount = math.max(totalOvers, maxOver);

    // Group balls by over.
    final ballsByOver = <int, List<Ball>>{};
    for (final b in balls) {
      ballsByOver.putIfAbsent(b.overNumber, () => []).add(b);
    }

    // Build dropdown options.
    final bowlerIds = balls.map((b) => b.bowlerId).toSet().toList();
    final batterIds = <String>{};
    for (final b in balls) {
      batterIds.add(b.batsmanId);
      if (b.nonStrikerId.isNotEmpty) batterIds.add(b.nonStrikerId);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildInningsChips(),
          const SizedBox(height: 12),
          _buildFilterRow(bowlerIds, batterIds.toList()),
          const SizedBox(height: 16),
          if (balls.isEmpty)
            _emptyState('No balls bowled in this innings yet.')
          else
            _buildGrid(ballsByOver, overCount),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildInningsChips() => InningsPicker(
        view: MatchView.regular(match),
        showSecond: _innings == 2,
        onChanged: (second) => setState(() {
          _innings = second ? 2 : 1;
          _bowlerFilter = null;
          _batterFilter = null;
        }),
      );

  Widget _buildFilterRow(List<String> bowlerIds, List<String> batterIds) {
    return Row(
      children: [
        Expanded(
          child: _filterDropdown(
            label: 'bowlers',
            value: _bowlerFilter,
            ids: bowlerIds,
            onChanged: (v) => setState(() => _bowlerFilter = v),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _filterDropdown(
            label: 'batters',
            value: _batterFilter,
            ids: batterIds,
            onChanged: (v) => setState(() => _batterFilter = v),
          ),
        ),
      ],
    );
  }

  Widget _filterDropdown({
    required String label,
    required String? value,
    required List<String> ids,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: widget.isDark ? AppColors.cardDark : AppColors.cardLightElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: widget.isDark
              ? AppColors.dividerDark
              : AppColors.dividerLight,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          isExpanded: true,
          value: value,
          hint: Text(
            'All $label',
            style: TextStyle(
              color: widget.isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
          ),
          onChanged: onChanged,
          dropdownColor: widget.isDark
              ? AppColors.cardDark
              : AppColors.cardLight,
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text('All $label', overflow: TextOverflow.ellipsis),
            ),
            ...ids.map((id) {
              final name = _playerName(match, id);
              return DropdownMenuItem<String?>(
                value: id,
                child: Text(
                  name,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildGrid(Map<int, List<Ball>> ballsByOver, int overCount) {
    // Only show overs that have balls. Sort descending (latest first).
    final overNumbers = ballsByOver.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    if (overNumbers.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Text(
            'No balls bowled yet',
            style: TextStyle(
              color: widget.isDark ? Colors.white54 : Colors.black54,
            ),
          ),
        ),
      );
    }

    return Column(
      children: overNumbers.map((overNum) {
        final overBalls = ballsByOver[overNum] ?? const <Ball>[];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              SizedBox(
                width: 54,
                child: Text(
                  'Over ${overNum + 1}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _OverRow(
                  balls: overBalls,
                  bowlerFilter: _bowlerFilter,
                  batterFilter: _batterFilter,
                  isDark: widget.isDark,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _emptyState(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: Text(
          message,
          style: TextStyle(
            color: widget.isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ),
      ),
    );
  }
}

class _OverRow extends StatelessWidget {
  final List<Ball> balls;
  final String? bowlerFilter;
  final String? batterFilter;
  final bool isDark;

  const _OverRow({
    required this.balls,
    required this.bowlerFilter,
    required this.batterFilter,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    // We display 6 cells minimum, but extras (wd/nb) push extra cells.
    // Build a list of "ball slots" sorted by ball number.
    final slots = List<Ball?>.from(balls)
      ..sort((a, b) {
        if (a == null || b == null) return 0;
        final byNumber = a.ballNumber.compareTo(b.ballNumber);
        // An extra shares its number with the delivery it precedes, so fall
        // back to when it was scored; sort() is not stable on its own.
        if (byNumber != 0) return byNumber;
        return a.timestamp.compareTo(b.timestamp);
      });
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final b in slots)
            Padding(
              padding: const EdgeInsets.only(right: 5),
              child: Opacity(
                  opacity: _shouldDim(b) ? 0.2 : 1, child: BallChip(b!)),
            ),
        ],
      ),
    );
  }

  bool _shouldDim(Ball? b) {
    if (b == null) return false;
    if (bowlerFilter != null && b.bowlerId != bowlerFilter) return true;
    if (batterFilter != null &&
        b.batsmanId != batterFilter &&
        b.nonStrikerId != batterFilter) {
      return true;
    }
    return false;
  }
}

// =============================================================================
// Sub-tab 2: Win Probability
// =============================================================================

class _WinProbabilityTab extends StatelessWidget {
  final CricketMatch match;
  final bool isDark;
  const _WinProbabilityTab({required this.match, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final totalBalls = match.config.totalOvers * 6;
    final wicketsAvailable = match.config.playersPerTeam - 1;

    final view = MatchView.regular(match);
    final innings1 = view.first.balls;
    final innings2 = view.second.balls;
    final target = view.first.runs + 1;

    if (innings1.isEmpty && innings2.isEmpty) {
      return _emptyCard(
        'No data yet — win probability appears after the first ball.',
        isDark,
      );
    }

    // Compute series.
    final team1Series = <Offset>[]; // (overFraction, prob%)
    final team2Series = <Offset>[];

    // 1st innings → team1 = batting team.  We'll model it as "team batting
    // first" probability.  For simplicity use the projected-score heuristic
    // for team1 line during innings1, and 100 - that for team2 line.
    int runs = 0;
    int wickets = 0;
    int legalBalls = 0;
    for (final b in innings1) {
      if (!b.isWide && !b.isNoBall) legalBalls++;
      runs += b.runsScored;
      if (b.isWicket) wickets++;
      final prob = _calcWinProbability(
        currentRuns: runs,
        currentWickets: wickets,
        ballsBowled: legalBalls,
        totalBalls: totalBalls,
        target: 0,
        wicketsAvailable: wicketsAvailable,
        isChasing: false,
      );
      final x = legalBalls / totalBalls;
      team1Series.add(Offset(x, prob));
      team2Series.add(Offset(x, 100 - prob));
    }

    // 2nd innings → team1 (bowling) probability is 100 - team2 prob.
    int runs2 = 0;
    int wickets2 = 0;
    int legalBalls2 = 0;
    final innings1Width = legalBalls / totalBalls;
    for (final b in innings2) {
      if (!b.isWide && !b.isNoBall) legalBalls2++;
      runs2 += b.runsScored;
      if (b.isWicket) wickets2++;
      final prob2 = _calcWinProbability(
        currentRuns: runs2,
        currentWickets: wickets2,
        ballsBowled: legalBalls2,
        totalBalls: totalBalls,
        target: target,
        wicketsAvailable: wicketsAvailable,
        isChasing: true,
      );
      final x = innings1Width + (legalBalls2 / totalBalls);
      team2Series.add(Offset(x, prob2));
      team1Series.add(Offset(x, 100 - prob2));
    }

    // Determine who is team1 vs team2 colour-wise.
    final battingFirst = view.first.team;
    final battingSecond = view.second.team;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Chance of winning (%)',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? AppColors.textPrimaryDark
                  : AppColors.textPrimaryLight,
            ),
          ),
          const SizedBox(height: 8),
          _legendRow(battingFirst, battingSecond),
          const SizedBox(height: 16),
          AspectRatio(
            aspectRatio: 1.6,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.cardDark
                    : AppColors.cardLightElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color:
                      isDark ? AppColors.dividerDark : AppColors.dividerLight,
                ),
              ),
              child: CustomPaint(
                painter: _WinProbPainter(
                  team1Series: team1Series,
                  team2Series: team2Series,
                  team1Color: AppColors.primary,
                  team2Color: AppColors.extra,
                  gridColor: isDark
                      ? AppColors.dividerDark
                      : AppColors.dividerLight,
                  textColor: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                  totalOvers: match.config.totalOvers,
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _legendRow(Team team1, Team team2) {
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        _legendItem(team1.name, AppColors.primary),
        _legendItem(team2.name, AppColors.extra),
      ],
    );
  }

  Widget _legendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 14, height: 3, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _emptyCard(String message, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
      child: Center(
        child: Text(
          message,
          style: TextStyle(
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

double _calcWinProbability({
  required int currentRuns,
  required int currentWickets,
  required int ballsBowled,
  required int totalBalls,
  required int target,
  required int wicketsAvailable,
  required bool isChasing,
}) {
  if (isChasing) {
    final ballsLeft = totalBalls - ballsBowled;
    if (ballsLeft <= 0) return currentRuns >= target ? 100 : 0;
    final runsNeeded = target - currentRuns;
    if (runsNeeded <= 0) return 100;
    final rrr = (runsNeeded / ballsLeft) * 6;
    final crr = ballsBowled > 0 ? (currentRuns / ballsBowled) * 6 : 0;
    final wicketsLeft = wicketsAvailable - currentWickets;

    double prob = 50.0;
    prob -= (rrr - 6) * 5; // higher RRR = lower probability
    prob += (crr - 6) * 3; // higher CRR = higher probability
    prob -= (wicketsAvailable - wicketsLeft) * 5; // wickets fall = drop
    return prob.clamp(0, 100);
  } else {
    final projected =
        ballsBowled > 0 ? (currentRuns / ballsBowled) * totalBalls : 0;
    return ((projected / 180) * 100).clamp(0, 100).toDouble();
  }
}

class _WinProbPainter extends CustomPainter {
  final List<Offset> team1Series; // x: 0..(possibly 2.0 across both innings)
  final List<Offset> team2Series;
  final Color team1Color;
  final Color team2Color;
  final Color gridColor;
  final Color textColor;
  final int totalOvers;

  _WinProbPainter({
    required this.team1Series,
    required this.team2Series,
    required this.team1Color,
    required this.team2Color,
    required this.gridColor,
    required this.textColor,
    required this.totalOvers,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const padLeft = 28.0;
    const padBottom = 22.0;
    const padTop = 8.0;
    const padRight = 8.0;

    final chartRect = Rect.fromLTWH(
      padLeft,
      padTop,
      size.width - padLeft - padRight,
      size.height - padTop - padBottom,
    );

    // Determine x range.
    double maxX = 1.0;
    for (final s in [...team1Series, ...team2Series]) {
      if (s.dx > maxX) maxX = s.dx;
    }
    if (maxX < 1.0) maxX = 1.0;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    // Horizontal grid lines + Y labels (0, 25, 50, 75, 100).
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (int i = 0; i <= 4; i++) {
      final y = chartRect.top + chartRect.height * (i / 4);
      canvas.drawLine(
        Offset(chartRect.left, y),
        Offset(chartRect.right, y),
        gridPaint,
      );
      final pct = (100 - i * 25).toString();
      tp.text = TextSpan(
        text: pct,
        style: TextStyle(
            fontFamily: 'Roboto', color: textColor, fontSize: 11),
      );
      tp.layout();
      tp.paint(canvas, Offset(chartRect.left - tp.width - 4, y - 6));
    }

    // 50% reference dashed line.
    final dashPaint = Paint()
      ..color = textColor.withValues(alpha: 0.4)
      ..strokeWidth = 1;
    final midY = chartRect.top + chartRect.height * 0.5;
    double dx = chartRect.left;
    while (dx < chartRect.right) {
      canvas.drawLine(
        Offset(dx, midY),
        Offset(math.min(dx + 4, chartRect.right), midY),
        dashPaint,
      );
      dx += 8;
    }

    // X-axis labels (every quarter).
    for (int i = 0; i <= 4; i++) {
      final frac = i / 4;
      final x = chartRect.left + chartRect.width * frac;
      final overLabel = (frac * maxX * totalOvers).round().toString();
      tp.text = TextSpan(
        text: overLabel,
        style: TextStyle(
            fontFamily: 'Roboto', color: textColor, fontSize: 11),
      );
      tp.layout();
      tp.paint(
        canvas,
        Offset(x - tp.width / 2, chartRect.bottom + 4),
      );
    }

    // Plot a series.
    void plotSeries(List<Offset> series, Color color) {
      if (series.isEmpty) return;
      final paint = Paint()
        ..color = color
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      final path = Path();
      for (var i = 0; i < series.length; i++) {
        final s = series[i];
        final x = chartRect.left + (s.dx / maxX) * chartRect.width;
        final y = chartRect.bottom - (s.dy / 100) * chartRect.height;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, paint);
    }

    plotSeries(team1Series, team1Color);
    plotSeries(team2Series, team2Color);
  }

  @override
  bool shouldRepaint(covariant _WinProbPainter old) {
    return old.team1Series != team1Series ||
        old.team2Series != team2Series ||
        old.team1Color != team1Color ||
        old.team2Color != team2Color;
  }
}

// =============================================================================
// Sub-tab 3: Partnerships
// =============================================================================

class _PartnershipsTab extends StatefulWidget {
  final CricketMatch match;
  final bool isDark;
  const _PartnershipsTab({required this.match, required this.isDark});

  @override
  State<_PartnershipsTab> createState() => _PartnershipsTabState();
}

class _PartnershipsTabState extends State<_PartnershipsTab> {
  int _innings = 1;

  CricketMatch get match => widget.match;

  bool _hasInningsTwo() => MatchView.regular(match).second.balls.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    if (_innings == 2 && !_hasInningsTwo()) _innings = 1;
    final view = MatchView.regular(match);
    final balls = _innings == 1 ? view.first.balls : view.second.balls;
    final partnerships = _computePartnerships(balls);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InningsPicker(
            view: MatchView.regular(match),
            showSecond: _innings == 2,
            onChanged: (second) =>
                setState(() => _innings = second ? 2 : 1),
          ),
          const SizedBox(height: 16),
          if (partnerships.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'No partnerships yet.',
                  style: TextStyle(
                    color: widget.isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
              ),
            )
          else
            ...partnerships.asMap().entries.map((e) => _PartnershipCard(
                  index: e.key,
                  data: e.value,
                  match: match,
                  isDark: widget.isDark,
                )),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

List<Map<String, dynamic>> _computePartnerships(List<Ball> inningsBalls) {
  final partnerships = <Map<String, dynamic>>[];
  String? bat1Id;
  String? bat2Id;
  int p1Runs = 0, p1Balls = 0;
  int p2Runs = 0, p2Balls = 0;
  int totalRuns = 0, totalBalls = 0;

  void resetStats() {
    p1Runs = 0;
    p1Balls = 0;
    p2Runs = 0;
    p2Balls = 0;
    totalRuns = 0;
    totalBalls = 0;
  }

  for (final ball in inningsBalls) {
    bat1Id ??= ball.batsmanId;
    bat2Id ??= ball.nonStrikerId.isNotEmpty ? ball.nonStrikerId : null;

    // If a new batsman appears mid-partnership (e.g. came in after the wicket
    // and we haven't yet captured their id), fill the empty slot.
    if (ball.batsmanId != bat1Id && ball.batsmanId != bat2Id) {
      bat2Id ??= ball.batsmanId;
    }

    if (ball.isFaced) totalBalls++;
    totalRuns += ball.runsScored;

    if (ball.batsmanId == bat1Id) {
      if (!ball.isWide) p1Balls++;
      p1Runs += ball.batterRuns;
    } else if (ball.batsmanId == bat2Id) {
      if (!ball.isWide) p2Balls++;
      p2Runs += ball.batterRuns;
    }

    if (ball.isWicket) {
      partnerships.add({
        'bat1': bat1Id,
        'bat2': bat2Id,
        'p1Runs': p1Runs,
        'p1Balls': p1Balls,
        'p2Runs': p2Runs,
        'p2Balls': p2Balls,
        'totalRuns': totalRuns,
        'totalBalls': totalBalls,
      });
      final outId = ball.outBatsmanId ?? ball.batsmanId;
      if (outId == bat1Id) bat1Id = ball.newBatsmanId;
      if (outId == bat2Id) bat2Id = ball.newBatsmanId;
      // If newBatsmanId not set, the slot will be filled on the next ball.
      resetStats();
    }
  }

  if (totalBalls > 0 || totalRuns > 0) {
    partnerships.add({
      'bat1': bat1Id,
      'bat2': bat2Id,
      'p1Runs': p1Runs,
      'p1Balls': p1Balls,
      'p2Runs': p2Runs,
      'p2Balls': p2Balls,
      'totalRuns': totalRuns,
      'totalBalls': totalBalls,
    });
  }

  return partnerships;
}

class _PartnershipCard extends StatelessWidget {
  final int index;
  final Map<String, dynamic> data;
  final CricketMatch match;
  final bool isDark;

  const _PartnershipCard({
    required this.index,
    required this.data,
    required this.match,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final bat1 = _playerName(match, data['bat1'] as String?, fallback: 'TBD');
    final bat2 = _playerName(match, data['bat2'] as String?, fallback: 'TBD');
    final p1Runs = data['p1Runs'] as int;
    final p1Balls = data['p1Balls'] as int;
    final p2Runs = data['p2Runs'] as int;
    final p2Balls = data['p2Balls'] as int;
    final totalRuns = data['totalRuns'] as int;
    final totalBalls = data['totalBalls'] as int;

    final denom = (p1Runs + p2Runs) == 0 ? 1 : (p1Runs + p2Runs);
    final p1Frac = p1Runs / denom;
    final p2Frac = p2Runs / denom;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Wicket ${index + 1}',
                  style: Theme.of(context).textTheme.bodySmall),
              const Spacer(),
              Text(
                '$totalRuns ($totalBalls)',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: isDark
                      ? AppColors.textPrimaryDark
                      : AppColors.textPrimaryLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bat1,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? AppColors.textPrimaryDark
                            : AppColors.textPrimaryLight,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '$p1Runs ($p1Balls)',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      bat2,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? AppColors.textPrimaryDark
                            : AppColors.textPrimaryLight,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '$p2Runs ($p2Balls)',
                      style: TextStyle(
                        fontSize: 12,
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
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  Expanded(
                    flex: (p1Frac * 1000).round().clamp(0, 1000),
                    child: Container(color: AppColors.primary),
                  ),
                  Expanded(
                    flex: (p2Frac * 1000).round().clamp(0, 1000),
                    child: Container(
                      color: AppColors.primaryBorder,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Sub-tab 4: Over Runs
// =============================================================================

class _OverRunsTab extends StatelessWidget {
  final CricketMatch match;
  final bool isDark;
  const _OverRunsTab({required this.match, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final inn1Bars = _runsPerOver(MatchView.regular(match).first.balls);
    final inn2Bars = _runsPerOver(MatchView.regular(match).second.balls);

    final maxRuns = [
      ...inn1Bars.map((e) => e['runs'] as int),
      ...inn2Bars.map((e) => e['runs'] as int),
      1, // ensure non-zero
    ].reduce(math.max);

    final team1 = _battingTeamForInnings(match, 1);
    final team2 = _battingTeamForInnings(match, 2);

    final team1Color = AppColors.primary;
    final team2Color = AppColors.extra;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Runs per over',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? AppColors.textPrimaryDark
                  : AppColors.textPrimaryLight,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            children: [
              _legendDot(team1.name, team1Color),
              _legendDot(team2.name, team2Color),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: AppColors.wicket,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Wicket',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (inn1Bars.isNotEmpty) ...[
            Text(
              '1st innings, ${team1.name}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 8),
            _OverBarChart(
              bars: inn1Bars,
              maxRuns: maxRuns,
              barColor: team1Color,
              isDark: isDark,
            ),
            const SizedBox(height: 20),
          ],
          if (inn2Bars.isNotEmpty) ...[
            Text(
              '2nd innings, ${team2.name}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 8),
            _OverBarChart(
              bars: inn2Bars,
              maxRuns: maxRuns,
              barColor: team2Color,
              isDark: isDark,
            ),
            const SizedBox(height: 20),
          ],
          if (inn1Bars.isEmpty && inn2Bars.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'No overs bowled yet.',
                  style: TextStyle(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _legendDot(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 12, height: 12, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ),
      ],
    );
  }

  /// Returns a list of `{ over, runs, wickets }` per over.
  List<Map<String, dynamic>> _runsPerOver(List<Ball> balls) {
    if (balls.isEmpty) return const [];
    final byOver = <int, Map<String, int>>{};
    for (final b in balls) {
      final m = byOver.putIfAbsent(b.overNumber, () => {'runs': 0, 'w': 0});
      m['runs'] = (m['runs'] ?? 0) + b.runsScored;
      if (b.isWicket) m['w'] = (m['w'] ?? 0) + 1;
    }
    final overs = byOver.keys.toList()..sort();
    return overs
        .map((o) => {
              'over': o,
              'runs': byOver[o]!['runs'] ?? 0,
              'wickets': byOver[o]!['w'] ?? 0,
            })
        .toList();
  }
}

class _OverBarChart extends StatelessWidget {
  final List<Map<String, dynamic>> bars;
  final int maxRuns;
  final Color barColor;
  final bool isDark;

  const _OverBarChart({
    required this.bars,
    required this.maxRuns,
    required this.barColor,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final totalRuns =
        bars.fold<int>(0, (a, b) => a + (b['runs'] as int));
    final avg = bars.isEmpty ? 0.0 : totalRuns / bars.length;

    return SizedBox(
      height: 160,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
        decoration: BoxDecoration(
          color: isDark ? AppColors.cardDark : AppColors.cardLightElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
          ),
        ),
        child: CustomPaint(
          painter: _OverBarPainter(
            bars: bars,
            maxRuns: maxRuns,
            avg: avg,
            barColor: barColor,
            gridColor: isDark
                ? AppColors.dividerDark
                : AppColors.dividerLight,
            textColor: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _OverBarPainter extends CustomPainter {
  final List<Map<String, dynamic>> bars;
  final int maxRuns;
  final double avg;
  final Color barColor;
  final Color gridColor;
  final Color textColor;

  _OverBarPainter({
    required this.bars,
    required this.maxRuns,
    required this.avg,
    required this.barColor,
    required this.gridColor,
    required this.textColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;

    const padLeft = 24.0;
    const padBottom = 18.0;
    const padTop = 6.0;
    const padRight = 4.0;

    final chart = Rect.fromLTWH(
      padLeft,
      padTop,
      size.width - padLeft - padRight,
      size.height - padTop - padBottom,
    );

    final tp = TextPainter(textDirection: TextDirection.ltr);

    // Y axis grid (4 lines).
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (int i = 0; i <= 3; i++) {
      final y = chart.top + chart.height * (i / 3);
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), gridPaint);
      final value = ((maxRuns) * (1 - i / 3)).round();
      tp.text = TextSpan(
        text: '$value',
        style: TextStyle(
            fontFamily: 'Roboto', color: textColor, fontSize: 11),
      );
      tp.layout();
      tp.paint(canvas, Offset(chart.left - tp.width - 2, y - 5));
    }

    // Bars.
    final barWidth = (chart.width / bars.length) * 0.7;
    final gap = (chart.width / bars.length) * 0.3;
    final barPaint = Paint()..color = barColor;

    for (int i = 0; i < bars.length; i++) {
      final entry = bars[i];
      final runs = entry['runs'] as int;
      final wickets = entry['wickets'] as int;
      final over = entry['over'] as int;
      final cellLeft = chart.left + i * (chart.width / bars.length) + gap / 2;
      final h = (runs / maxRuns) * chart.height;
      final rect = Rect.fromLTWH(cellLeft, chart.bottom - h, barWidth, h);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(3)),
        barPaint,
      );

      // Wickets as red dots above the bar.
      if (wickets > 0) {
        final dotPaint = Paint()..color = AppColors.wicket;
        for (int w = 0; w < wickets; w++) {
          final cx = rect.center.dx;
          final cy = rect.top - 6 - w * 6;
          canvas.drawCircle(Offset(cx, cy), 2.4, dotPaint);
        }
      }

      // X label every few bars to avoid overlap.
      final step = bars.length > 20 ? 4 : (bars.length > 10 ? 2 : 1);
      if (i == 0 || i == bars.length - 1 || i % step == 0) {
        tp.text = TextSpan(
          text: '${over + 1}',
          style: TextStyle(
            fontFamily: 'Roboto', color: textColor, fontSize: 11),
        );
        tp.layout();
        tp.paint(
          canvas,
          Offset(cellLeft + barWidth / 2 - tp.width / 2, chart.bottom + 2),
        );
      }
    }

    // Average line (dashed).
    if (maxRuns > 0) {
      final avgY = chart.bottom - (avg / maxRuns) * chart.height;
      final dashPaint = Paint()
        ..color = textColor
        ..strokeWidth = 1.4;
      double x = chart.left;
      while (x < chart.right) {
        canvas.drawLine(
          Offset(x, avgY),
          Offset(math.min(x + 5, chart.right), avgY),
          dashPaint,
        );
        x += 10;
      }
      tp.text = TextSpan(
        text: 'avg ${avg.toStringAsFixed(1)}',
        style: TextStyle(
          fontFamily: 'Roboto',
          color: textColor,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      );
      tp.layout();
      tp.paint(
        canvas,
        Offset(chart.right - tp.width - 2, avgY - 11),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OverBarPainter old) {
    return old.bars != bars ||
        old.maxRuns != maxRuns ||
        old.avg != avg ||
        old.barColor != barColor;
  }
}


// ---------------------------------------------------------------------------
// Wagon Wheel tab
// ---------------------------------------------------------------------------

/// Plots where each batter scored, from the shot zone recorded on every ball.
class _WagonWheelTab extends StatefulWidget {
  const _WagonWheelTab({required this.match, required this.isDark});

  final CricketMatch match;
  final bool isDark;

  @override
  State<_WagonWheelTab> createState() => _WagonWheelTabState();
}

class _WagonWheelTabState extends State<_WagonWheelTab> {
  int _innings = 1;
  String? _batsmanId; // null = whole team

  List<Ball> get _inningsBalls {
    final m = widget.match;
    if (m.isSuperOver) {
      return _innings == 1 ? m.regularInnings1Balls : m.regularInnings2Balls;
    }
    return _innings == 1 ? m.innings1Balls : m.innings2Balls;
  }

  @override
  Widget build(BuildContext context) {
    final balls = _inningsBalls;

    // Only offer batters who actually have shot data, so the filter never
    // leads to an empty wheel.
    final withShots = <String>{
      for (final b in balls)
        if (b.shotZone != null && b.shotZone!.isNotEmpty) b.batsmanId,
    };

    final battingTeam = _battingTeamFor(_innings);
    final batters = battingTeam.playingXI
        .where((p) => withShots.contains(p.id))
        .toList();

    final filtered = _batsmanId == null
        ? balls
        : balls.where((b) => b.batsmanId == _batsmanId).toList();

    final selectedName = _batsmanId == null
        ? null
        : batters
            .cast<Player?>()
            .firstWhere((p) => p?.id == _batsmanId, orElse: () => null)
            ?.name;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: InningsPicker(
              view: MatchView.regular(widget.match),
              showSecond: _innings == 2,
              onChanged: (second) => setState(() {
                _innings = second ? 2 : 1;
                _batsmanId = null; // batters differ between innings
              }),
            ),
          ),
          const SizedBox(height: 12),
          if (batters.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('All'),
                      selected: _batsmanId == null,
                      onSelected: (_) => setState(() => _batsmanId = null),
                    ),
                  ),
                  for (final p in batters)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(p.name),
                        selected: _batsmanId == p.id,
                        onSelected: (_) =>
                            setState(() => _batsmanId = p.id),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              // Square, and never wider than the screen on a small phone.
              final side = constraints.maxWidth.clamp(200.0, 320.0);
              return WagonWheel(
                balls: filtered,
                batsmanName: selectedName,
                size: side,
              );
            },
          ),
        ],
      ),
    );
  }

  Team _battingTeamFor(int innings) {
    final m = widget.match;
    final first = RuleEngine.teamThatBattedFirst(m) ?? m.team1;
    final second = first.id == m.team1.id ? m.team2 : m.team1;
    return innings == 1 ? first : second;
  }
}
