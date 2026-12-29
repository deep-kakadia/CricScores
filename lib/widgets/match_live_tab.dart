import 'package:flutter/material.dart';

import '../engines/rule_engine.dart';
import '../engines/win_predictor.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../theme/app_theme.dart';
import '../utils/match_view.dart';
import 'match_widgets.dart';
import 'win_bar.dart';

/// First tab when watching or looking back at a match: who is in, the last few
/// overs, and the facts people ask about. Once it is over, the best players.
class MatchLiveTab extends StatelessWidget {
  const MatchLiveTab({super.key, required this.match});
  final CricketMatch match;

  @override
  Widget build(BuildContext context) {
    final live = MatchView(match);
    final done = match.isMatchComplete;
    final view = done ? MatchView.regular(match) : live;
    final recent = view.overs.reversed.take(3).toList();
    final best = done && !match.isNoResult
        ? RuleEngine.calculatePlayerOfMatch(match)
        : null;

    return ListView(
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.gutter, vertical: 12),
      children: [
        if (!done && !live.inningsOver)
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: AtTheCrease(live, inset: 14),
          ),
        if (!done && WinPredictor.percent(live) != null)
          Panel(child: WinBar(live)),
        if (best != null)
          Panel(
            title: 'Player of the match',
            child: FactRow(best.name, _allRound(view, best)),
          ),
        if (done) ...[
          _leaders('Top batters', _topBatters(view)),
          _leaders('Top bowlers', _topBowlers(view)),
        ],
        if (recent.isNotEmpty)
          Panel(
            title: done ? 'Last overs' : null,
            child: Column(
              children: [
                for (final (i, o) in recent.indexed) ...[
                  if (i > 0) const SizedBox(height: 10),
                  OverRow(o),
                ],
              ],
            ),
          ),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              if (!done && view.lastWicket != null)
                FactRow('Last wicket', view.lastWicket!),
              if (!done && view.current.balls.isNotEmpty)
                FactRow('Partnership', view.partnership),
              if (done && view.isChase)
                FactRow('Run rate', view.current.runRate.toStringAsFixed(2)),
              if (view.toss != null) FactRow('Toss', view.toss!),
              FactRow('Overs', '${match.config.totalOvers} a side'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _leaders(String title, List<(String, String)> rows) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return Panel(
      title: title,
      child: Column(children: [for (final r in rows) FactRow(r.$1, r.$2)]),
    );
  }

  static String _allRound(MatchView v, Player p) {
    final parts = <String>[];
    for (final i in [v.first, v.second]) {
      final bat = v.batter(p.id, i);
      final bowl = v.bowling(p.id, i);
      if (bat.balls > 0) parts.add('${bat.runs} (${bat.balls})');
      if (bowl.wickets > 0) parts.add(bowl.score);
    }
    return parts.join(' and ');
  }

  static List<(String, String)> _topBatters(MatchView v) {
    final all = <(String, BatterFigures)>[
      for (final i in [v.first, v.second])
        for (final id in {for (final b in i.balls) b.batsmanId})
          (v.nameOf(id), v.batter(id, i)),
    ]..sort((a, b) {
        final byRuns = b.$2.runs.compareTo(a.$2.runs);
        return byRuns != 0 ? byRuns : a.$2.balls.compareTo(b.$2.balls);
      });
    return [
      for (final (name, f) in all.where((r) => r.$2.runs > 0).take(3))
        (name, '${f.runs} (${f.balls})'),
    ];
  }

  static List<(String, String)> _topBowlers(MatchView v) {
    final all = <(String, BowlerFigures)>[
      for (final i in [v.first, v.second])
        for (final id in {for (final b in i.balls) b.bowlerId})
          (v.nameOf(id), v.bowling(id, i)),
    ]..sort((a, b) {
        final byWickets = b.$2.wickets.compareTo(a.$2.wickets);
        return byWickets != 0 ? byWickets : a.$2.runs.compareTo(b.$2.runs);
      });
    return [
      for (final (name, f) in all.where((r) => r.$2.wickets > 0).take(3))
        (name, '${f.score}  (${f.overs})'),
    ];
  }
}
