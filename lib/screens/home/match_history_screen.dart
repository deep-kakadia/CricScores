import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/match.dart';
import '../../providers/match_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/match_widgets.dart';

enum _Show {
  all('All'),
  playing('In progress'),
  finished('Finished'),
  tournament('Tournament');

  const _Show(this.label);
  final String label;

  bool allows(CricketMatch m) => switch (this) {
        all => true,
        playing => !m.isMatchComplete,
        finished => m.isMatchComplete,
        tournament => m.matchType == MatchType.tournament,
      };
}

/// Every match saved on this phone.
class MatchHistoryScreen extends StatefulWidget {
  const MatchHistoryScreen({super.key});

  @override
  State<MatchHistoryScreen> createState() => _MatchHistoryScreenState();
}

class _MatchHistoryScreenState extends State<MatchHistoryScreen> {
  _Show _show = _Show.all;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => context.read<MatchProvider>().loadAllMatches());
  }

  Future<void> _open(CricketMatch m) async {
    final provider = context.read<MatchProvider>();
    final navigator = Navigator.of(context);
    if (m.isMatchComplete) {
      await navigator.pushNamed('/scorecard', arguments: m);
    } else {
      await provider.loadMatch(m.id);
      await navigator.pushNamed('/scoring');
    }
    await provider.loadAllMatches();
  }

  @override
  Widget build(BuildContext context) {
    final matches =
        context
            .watch<MatchProvider>()
            .matches
            .where((m) => m.hasStarted && _show.allows(m))
            .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('All matches')),
      body: ListView.builder(
        padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.gutter, vertical: 14),
        itemCount: matches.isEmpty ? 2 : matches.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in _Show.values)
                  ChoiceChip(
                    label: Text(s.label),
                    selected: _show == s,
                    onSelected: (_) => setState(() => _show = s),
                  ),
              ]),
            );
          }
          if (matches.isEmpty) {
            return const EmptyNote(
                'No matches here', 'Start a new match from the home screen.');
          }
          final m = matches[i - 1];
          return Card(
            child: MatchTile(
              m,
              footnote: DateFormat('d MMM yyyy, h:mm a').format(m.createdAt),
              onTap: () => _open(m),
              trailing: m.isMatchComplete
                  ? null
                  : OutlinedButton(
                      onPressed: () => _open(m),
                      child: const Text('Continue scoring')),
            ),
          );
        },
      ),
    );
  }
}
