import 'package:flutter/material.dart';

import '../models/match.dart';
import '../models/team.dart';
import '../theme/app_theme.dart';
import 'match_widgets.dart';

/// Both teams' players. Tapping one opens their record.
class SquadsTabWidget extends StatelessWidget {
  const SquadsTabWidget({super.key, required this.match});
  final CricketMatch match;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.gutter, vertical: 12),
      children: [
        for (final team in [match.team1, match.team2]) _squad(context, team),
      ],
    );
  }

  Widget _squad(BuildContext context, Team team) {
    final players = team.playingXI.isNotEmpty ? team.playingXI : team.squad;
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child:
                Text(team.name, style: Theme.of(context).textTheme.titleMedium),
          ),
          if (players.isEmpty)
            const EmptyNote('No players', 'This team has no players added.'),
          for (final p in players) ...[
            const Divider(indent: 16, endIndent: 16),
            ListTile(
              title: Text(p.name),
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: () => Navigator.pushNamed(context, '/player-profile',
                  arguments: p),
            ),
          ],
        ],
      ),
    );
  }
}
