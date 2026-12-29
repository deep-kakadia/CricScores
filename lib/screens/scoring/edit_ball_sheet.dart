import 'package:flutter/material.dart';

import '../../engines/rule_engine.dart';
import '../../engines/score_actions.dart';
import '../../models/ball.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/match_view.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/match_widgets.dart';
import 'wicket_sheet.dart';

/// Lists the innings so far, newest first, to choose a ball to correct.
Future<ScoreAction?> pickBallToCorrect(BuildContext context, MatchView view) async {
  final ball = await showAppSheet<Ball>(
    context,
    title: 'Which ball needs correcting?',
    builder: (ctx) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        for (final b in view.current.balls.reversed)
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
            leading: BallChip(b),
            title: Text(view.describe(b),
                maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text('${view.nameOf(b.bowlerId)} to '
                '${view.nameOf(b.batsmanId)}'),
            trailing: Text('${b.overNumber}.${b.ballNumber}'),
            onTap: () => Navigator.pop(ctx, b),
          ),
      ],
    ),
  );
  if (ball == null || !context.mounted) return null;
  return editBallSheet(context, view, ball);
}

/// Corrects one delivery. Returns what to do, or null if nothing changed.
Future<ScoreAction?> editBallSheet(
    BuildContext context, MatchView view, Ball ball) {
  return showAppSheet<ScoreAction>(
    context,
    title: 'Correct ball ${ball.overNumber}.${ball.ballNumber}',
    subtitle: '${view.nameOf(ball.bowlerId)} to ${view.nameOf(ball.batsmanId)}',
    builder: (_) => _EditBallForm(view: view, ball: ball),
  );
}

class _EditBallForm extends StatefulWidget {
  const _EditBallForm({required this.view, required this.ball});
  final MatchView view;
  final Ball ball;

  @override
  State<_EditBallForm> createState() => _EditBallFormState();
}

class _EditBallFormState extends State<_EditBallForm> {
  late int _runs = widget.ball.baseRuns;
  late bool _wide = widget.ball.isWide;
  late bool _noBall = widget.ball.isNoBall;
  late bool _bye = widget.ball.isBye;
  late bool _legBye = widget.ball.isLegBye;
  late WicketType? _out = widget.ball.isWicket ? widget.ball.wicketType : null;
  late String _outId = widget.ball.dismissedId ?? widget.ball.batsmanId;
  late String? _fielder = widget.ball.caughtById ?? widget.ball.runOutById;

  List<WicketType> get _allowed => _bye || _legBye
      ? const [WicketType.runOut]
      : RuleEngine.allowedWickets(
          isWide: _wide,
          isNoBall: _noBall,
          isFreeHit: widget.ball.isFreeHit,
        );

  /// A wide cannot also be a no-ball or byes; byes and leg byes exclude each
  /// other. A no-ball can carry either.
  void _toggle(String extra, bool on) => setState(() {
        switch (extra) {
          case 'wide':
            _wide = on;
            if (on) _noBall = _bye = _legBye = false;
          case 'noBall':
            _noBall = on;
            if (on) _wide = false;
          case 'bye':
            _bye = on;
            if (on) _wide = _legBye = false;
          case 'legBye':
            _legBye = on;
            if (on) _wide = _bye = false;
        }
        if (_out != null && !_allowed.contains(_out)) _out = null;
      });

  void _save() {
    final b = widget.ball;
    final runOut = _out == WicketType.runOut;
    final map = b.toMap()
      ..addAll({
        'baseRuns': _runs,
        'isWide': _wide ? 1 : 0,
        'isNoBall': _noBall ? 1 : 0,
        'isBye': _bye ? 1 : 0,
        'isLegBye': _legBye ? 1 : 0,
        'isWicket': _out == null ? 0 : 1,
        'wicketType': _out?.index,
        'outBatsmanId': _out == null ? null : (runOut ? _outId : b.batsmanId),
        'caughtById': _out == WicketType.caught ? _fielder : null,
        'runOutById': runOut ? _fielder : null,
        'newBatsmanId': _out == null ? null : b.newBatsmanId,
      });
    Navigator.pop(context, ScoreActions.edit(Ball.fromMap(map)));
  }

  Future<void> _remove() async {
    final sure = await confirm(
      context,
      title: 'Remove this ball?',
      message: 'The score is worked out again without it.',
      yes: 'Remove',
      destructive: true,
    );
    if (sure && mounted) {
      Navigator.pop(context, ScoreActions.delete(widget.ball.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.titleSmall;
    final view = widget.view;
    final needsFielder =
        _out == WicketType.caught || _out == WicketType.runOut;

    Widget extra(String name, String key, bool on) => FilterChip(
          label: Text(name),
          selected: on,
          onSelected: (v) => _toggle(key, v),
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppTheme.gutter, 0, AppTheme.gutter, AppTheme.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Runs', style: label),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var r = 0; r <= 7; r++)
              ChoiceChip(
                label: Text('$r'),
                selected: _runs == r,
                onSelected: (_) => setState(() => _runs = r),
              ),
          ]),
          const SizedBox(height: 18),
          Text('Extras', style: label),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            extra('Wide', 'wide', _wide),
            extra('No ball', 'noBall', _noBall),
            extra('Bye', 'bye', _bye),
            extra('Leg bye', 'legBye', _legBye),
          ]),
          const SizedBox(height: 18),
          DropdownButtonFormField<WicketType?>(
                  isExpanded: true,
            key: ValueKey('$_wide$_noBall$_bye$_legBye'),
            initialValue: _out,
            decoration: const InputDecoration(labelText: 'Wicket'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Not out')),
              for (final t in {..._allowed, ?_out})
                DropdownMenuItem(value: t, child: Text(wicketName(t))),
            ],
            onChanged: (v) => setState(() => _out = v),
          ),
          if (_out == WicketType.runOut &&
              widget.ball.nonStrikerId.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final id in [widget.ball.batsmanId, widget.ball.nonStrikerId])
                ChoiceChip(
                  label: Text('${view.nameOf(id)} out'),
                  selected: _outId == id,
                  onSelected: (_) => setState(() => _outId = id),
                ),
            ]),
          ],
          if (needsFielder) ...[
            const SizedBox(height: 14),
            DropdownButtonFormField<String?>(
              initialValue: _fielder,
              isExpanded: true,
              decoration: InputDecoration(
                  labelText:
                      _out == WicketType.caught ? 'Caught by' : 'Fielder'),
              items: [
                const DropdownMenuItem(
                    value: null, child: Text('Not recorded')),
                for (final p in view.current.bowlingTeam.playingXI)
                  DropdownMenuItem(value: p.id, child: Text(p.name)),
              ],
              onChanged: (v) => setState(() => _fielder = v),
            ),
          ],
          const SizedBox(height: 22),
          FilledButton(onPressed: _save, child: const Text('Save correction')),
          const SizedBox(height: 4),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.wicket),
            onPressed: _remove,
            child: const Text('Remove this ball'),
          ),
        ],
      ),
    );
  }
}
