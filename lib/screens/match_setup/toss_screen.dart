import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/match.dart';
import '../../models/team.dart';
import '../../providers/match_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/option_tile.dart';

/// Toss screen.
///
/// Expects route arguments as a Map with keys:
///   - 'team1': Team
///   - 'team2': Team
///   - 'config': MatchConfig
///   - 'matchType': MatchType
///   - 'tournamentId': String? (optional)
///
/// After toss decisions, creates the [CricketMatch] via [MatchProvider] and
/// navigates to the scoring screen.
class TossScreen extends StatefulWidget {
  const TossScreen({super.key});

  @override
  State<TossScreen> createState() => _TossScreenState();
}

class _TossScreenState extends State<TossScreen> {
  late Team _team1;
  late Team _team2;
  late MatchConfig _config;
  late MatchType _matchType;
  String? _tournamentId;
  String? _existingMatchId;

  String? _tossWinnerId;
  String? _tossDecision; // "bat" or "bowl"
  bool _starting = false;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final args = ModalRoute.of(context)!.settings.arguments!
        as Map<String, dynamic>;
    _team1 = args['team1'] as Team;
    _team2 = args['team2'] as Team;
    _config = args['config'] as MatchConfig;
    _matchType = args['matchType'] as MatchType;
    _tournamentId = args['tournamentId'] as String?;
    _existingMatchId = args['existingMatchId'] as String?;
  }

  Future<void> _startMatch() async {
    if (_tossWinnerId == null || _tossDecision == null || _starting) return;
    setState(() => _starting = true);

    final tossWinner =
        _tossWinnerId == _team1.id ? _team1 : _team2;
    final tossLoser =
        _tossWinnerId == _team1.id ? _team2 : _team1;

    final Team battingTeam;
    final Team bowlingTeam;

    if (_tossDecision == 'bat') {
      battingTeam = tossWinner;
      bowlingTeam = tossLoser;
    } else {
      battingTeam = tossLoser;
      bowlingTeam = tossWinner;
    }

    final match = CricketMatch(
      id: _existingMatchId,
      team1: _team1,
      team2: _team2,
      config: _config,
      matchType: _matchType,
      tournamentId: _tournamentId,
      tossWonByTeamId: _tossWinnerId,
      tossDecision: _tossDecision,
      battingTeam: battingTeam,
      bowlingTeam: bowlingTeam,
    );

    final provider = context.read<MatchProvider>();
    await provider.createMatch(match);

    if (mounted) {
      // Navigate to scoring, clearing the setup stack
      Navigator.pushNamedAndRemoveUntil(
        context,
        '/scoring',
        (route) => route.isFirst,
        arguments: match.id,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ready = _tossWinnerId != null && _tossDecision != null;
    final winnerIsFirst = _tossWinnerId == _team1.id;
    final battingFirst =
        winnerIsFirst == (_tossDecision == 'bat') ? _team1 : _team2;

    return Scaffold(
      appBar: AppBar(title: const Text('Toss')),
      body: ListView(
        padding: const EdgeInsets.all(AppTheme.gutter),
        children: [
          Text('Who won the toss?', style: text.titleLarge),
          const SizedBox(height: 12),
          for (final team in [_team1, _team2])
            OptionTile(
              title: team.name,
              selected: _tossWinnerId == team.id,
              onTap: () => setState(() => _tossWinnerId = team.id),
            ),
          const SizedBox(height: 18),
          Text('What did they choose?', style: text.titleLarge),
          const SizedBox(height: 12),
          for (final (value, label) in [
            ('bat', 'Bat first'),
            ('bowl', 'Bowl first'),
          ])
            OptionTile(
              title: label,
              selected: _tossDecision == value,
              onTap: () => setState(() => _tossDecision = value),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTheme.gutter, 8, AppTheme.gutter, AppTheme.gutter),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (ready)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text('${battingFirst.name} will bat first',
                      textAlign: TextAlign.center, style: text.bodyMedium),
                ),
              FilledButton(
                onPressed: ready && !_starting ? _startMatch : null,
                child: const Text('Start match'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
