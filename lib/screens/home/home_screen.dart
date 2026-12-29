import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/match.dart';
import '../../providers/match_provider.dart';
import '../../providers/tournament_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/match_view.dart';
import '../../widgets/match_widgets.dart';
import '../../widgets/update_notice.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  Future<void> _reload() async {
    if (!mounted) return;
    final matches = context.read<MatchProvider>();
    final tournaments = context.read<TournamentProvider>();
    await Future.wait(
        [matches.loadAllMatches(), tournaments.loadAllTournaments()]);
  }

  /// Opens a screen and refreshes the lists on the way back.
  Future<void> _open(String route, [Object? arguments]) async {
    await Navigator.pushNamed(context, route, arguments: arguments);
    await _reload();
  }

  Future<void> _continue(CricketMatch match) async {
    await context.read<MatchProvider>().loadMatch(match.id);
    if (mounted) await _open('/scoring');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final all = context.watch<MatchProvider>().matches;
    // A fixture nobody has started belongs to its tournament, not here.
    final playing = all.where((m) => !m.isMatchComplete && m.hasStarted).toList();
    final finished = all.where((m) => m.isMatchComplete).take(5).toList();
    final tournaments = context
        .watch<TournamentProvider>()
        .tournaments
        .where((t) => !t.isComplete)
        .toList();
    final now = playing.isEmpty ? null : playing.first;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: AppTheme.gutter,
        title: const Text('CricScores',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined, size: 25),
            tooltip: 'Settings',
            onPressed: () => _open('/settings'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            if (now != null) ...[
              Scoreboard(
                view: MatchView(now),
                caption: 'Your match, ${MatchView(now).stage.toLowerCase()}',
              ),
              Container(
                color: AppColors.header,
                padding: const EdgeInsets.fromLTRB(
                    AppTheme.gutter, 0, AppTheme.gutter, 24),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.primaryDark,
                  ),
                  onPressed: () => _continue(now),
                  child: const Text('Continue scoring'),
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppTheme.gutter, 14, AppTheme.gutter, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const UpdateNotice(),
                  Card(
                    child: Column(
                      children: [
                        _Item(Icons.add_rounded, 'New match',
                            'Pick teams and start scoring',
                            onTap: () => _open('/match-setup')),
                        const Divider(),
                        _Item(Icons.podcasts_rounded, 'Watch live',
                            'Enter a match key',
                            onTap: () => _open('/watch-live')),
                        const Divider(),
                        _Item(Icons.emoji_events_outlined, 'Tournaments',
                            'Fixtures and points table',
                            onTap: () => _open('/create-tournament')),
                        const Divider(),
                        _Item(Icons.group_outlined, 'Teams',
                            'Players and squads',
                            onTap: () => _open('/create-team')),
                      ],
                    ),
                  ),
                  if (playing.length > 1) ...[
                    _Heading('Also in progress',
                        onSeeAll: playing.length > 4
                            ? () => _open('/match-history')
                            : null),
                    _tiles([
                      for (final m in playing.skip(1).take(3))
                        MatchTile(m, onTap: () => _continue(m)),
                    ]),
                  ],
                  if (tournaments.isNotEmpty) ...[
                    const _Heading('Tournaments being played'),
                    _tiles([
                      for (final t in tournaments)
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 4),
                          title: Text(t.name),
                          subtitle: Text(
                              '${t.matches.where((m) => m.isMatchComplete).length}'
                              ' of ${plural(t.matches.length, 'match', 'matches')} played'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _open('/tournament-details', t.id),
                        ),
                    ]),
                  ],
                  if (finished.isNotEmpty) ...[
                    _Heading('Recent matches',
                        onSeeAll: () => _open('/match-history')),
                    _tiles([
                      for (final m in finished)
                        MatchTile(
                          m,
                          footnote:
                              DateFormat('d MMM yyyy').format(m.createdAt),
                          onTap: () => _open('/scorecard', m),
                        ),
                    ]),
                  ],
                  if (all.isEmpty) ...[
                    const SizedBox(height: 28),
                    Text('Your matches will appear here.',
                        textAlign: TextAlign.center, style: text.bodySmall),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tiles(List<Widget> tiles) => Card(
        child: Column(
          children: [
            for (final (i, t) in tiles.indexed) ...[
              if (i > 0) const Divider(),
              t,
            ],
          ],
        ),
      );
}

class _Item extends StatelessWidget {
  const _Item(this.icon, this.title, this.subtitle, {required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      leading: Icon(icon),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle),
      trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
      onTap: onTap,
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.onSeeAll});
  final String title;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            Expanded(
                child: Text(title,
                    style: Theme.of(context).textTheme.titleMedium)),
            if (onSeeAll != null)
              TextButton(onPressed: onSeeAll, child: const Text('See all')),
          ],
        ),
      ),
    );
  }
}
