import 'package:flutter/material.dart';

import '../../engines/rule_engine.dart';
import '../../models/ball.dart';
import '../../models/player.dart';
import '../../theme/app_theme.dart';
import '../../utils/match_view.dart';
import '../../widgets/app_sheet.dart';

class WicketResult {
  const WicketResult({
    required this.type,
    required this.outId,
    this.fielderId,
    this.runs = 0,
  });

  final WicketType type;
  final String outId;

  /// The catcher, or whoever threw the stumps down.
  final String? fielderId;

  /// Runs completed before a run out. Zero for everything else.
  final int runs;
}

String wicketName(WicketType t) => switch (t) {
      WicketType.bowled => 'Bowled',
      WicketType.caught => 'Caught',
      WicketType.runOut => 'Run out',
      WicketType.lbw => 'LBW',
      WicketType.stumped => 'Stumped',
      WicketType.hitWicket => 'Hit wicket',
      WicketType.retiredHurt => 'Retired hurt',
      WicketType.retiredOut => 'Retired out',
    };

/// Asks how the batter was out, offering only what the Laws allow on this
/// kind of delivery.
Future<WicketResult?> showWicketSheet(
  BuildContext context, {
  required MatchView view,
  bool isWide = false,
  bool isNoBall = false,
  bool isByes = false,
}) async {
  final striker = view.striker;
  if (striker == null) return null;
  final freeHit = view.isFreeHit;
  final types = isByes
      ? const [WicketType.runOut]
      : RuleEngine.allowedWickets(
          isWide: isWide, isNoBall: isNoBall, isFreeHit: freeHit);
  final why = freeHit
      ? 'Free hit: only a run out counts.'
      : isNoBall
          ? 'No ball: only a run out counts.'
          : isWide
              ? 'Wide: bowled, caught and LBW do not count.'
              : null;

  final type = await showAppSheet<WicketType>(
    context,
    title: 'How was the batter out?',
    subtitle: why,
    builder: (ctx) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        for (final t in types)
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
            title: Text(wicketName(t)),
            onTap: () => Navigator.pop(ctx, t),
          ),
      ],
    ),
  );
  if (type == null || !context.mounted) return null;

  if (type == WicketType.runOut) {
    return showAppSheet<WicketResult>(
      context,
      title: 'Run out',
      builder: (_) => _RunOutForm(
        striker: striker,
        nonStriker: view.nonStriker,
        fielders: view.current.bowlingTeam.playingXI,
      ),
    );
  }

  if (type == WicketType.caught) {
    final catcher = await pickPlayer(
      context,
      title: 'Who took the catch?',
      players: view.current.bowlingTeam.playingXI,
      detail: (p) => p.id == view.bowler?.id ? 'Bowler' : null,
    );
    if (catcher is! Player) return null;
    return WicketResult(
        type: type, outId: striker.id, fielderId: catcher.id);
  }

  return WicketResult(type: type, outId: striker.id);
}

class _RunOutForm extends StatefulWidget {
  const _RunOutForm(
      {required this.striker, this.nonStriker, required this.fielders});
  final Player striker;
  final Player? nonStriker;
  final List<Player> fielders;

  @override
  State<_RunOutForm> createState() => _RunOutFormState();
}

class _RunOutFormState extends State<_RunOutForm> {
  late String _out = widget.striker.id;
  int _runs = 0;
  String? _fielder;

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.titleSmall;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppTheme.gutter, 0, AppTheme.gutter, AppTheme.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Who is out?', style: label),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in [widget.striker, ?widget.nonStriker])
              ChoiceChip(
                label: Text(p.name),
                selected: _out == p.id,
                onSelected: (_) => setState(() => _out = p.id),
              ),
          ]),
          const SizedBox(height: 18),
          Text('Runs completed before the run out', style: label),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (var r = 0; r <= 3; r++)
              ChoiceChip(
                label: Text('$r'),
                selected: _runs == r,
                onSelected: (_) => setState(() => _runs = r),
              ),
          ]),
          const SizedBox(height: 18),
          DropdownButtonFormField<String?>(
            initialValue: _fielder,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Fielder (optional)'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Not recorded')),
              for (final p in widget.fielders)
                DropdownMenuItem(value: p.id, child: Text(p.name)),
            ],
            onChanged: (v) => setState(() => _fielder = v),
          ),
          const SizedBox(height: 20),
          FilledButton(
            style: destructiveButton(),
            onPressed: () => Navigator.pop(
              context,
              WicketResult(
                type: WicketType.runOut,
                outId: _out,
                fielderId: _fielder,
                runs: _runs,
              ),
            ),
            child: const Text('Record run out'),
          ),
        ],
      ),
    );
  }
}
