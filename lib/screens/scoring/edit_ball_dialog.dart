import 'package:flutter/material.dart';

import '../../models/ball.dart';
import '../../theme/app_colors.dart';

/// Corrects a delivery that was already recorded.
///
/// Returns the replacement ball, the sentinel [EditBallResult.deleted] when
/// the delivery should be removed, or null when cancelled.
class EditBallResult {
  final Ball? ball;
  final bool deleted;

  const EditBallResult.edited(Ball this.ball) : deleted = false;
  const EditBallResult.remove()
      : ball = null,
        deleted = true;
}

class EditBallDialog extends StatefulWidget {
  const EditBallDialog({
    super.key,
    required this.ball,
    required this.batsmanName,
    required this.bowlerName,
  });

  final Ball ball;
  final String batsmanName;
  final String bowlerName;

  @override
  State<EditBallDialog> createState() => _EditBallDialogState();
}

class _EditBallDialogState extends State<EditBallDialog> {
  late int _runs;
  late bool _wide;
  late bool _noBall;
  late bool _bye;
  late bool _legBye;
  late bool _wicket;
  WicketType? _wicketType;

  @override
  void initState() {
    super.initState();
    final b = widget.ball;
    _runs = b.baseRuns;
    _wide = b.isWide;
    _noBall = b.isNoBall;
    _bye = b.isBye;
    _legBye = b.isLegBye;
    _wicket = b.isWicket;
    _wicketType = b.wicketType;
  }

  /// Keeps the extras mutually consistent: a delivery cannot be both a wide
  /// and a no-ball, and byes are not scored off a wide.
  void _setExtra({bool? wide, bool? noBall, bool? bye, bool? legBye}) {
    setState(() {
      if (wide != null) {
        _wide = wide;
        if (wide) {
          _noBall = false;
          _bye = false;
          _legBye = false;
        }
      }
      if (noBall != null) {
        _noBall = noBall;
        if (noBall) _wide = false;
      }
      if (bye != null) {
        _bye = bye;
        if (bye) {
          _legBye = false;
          _wide = false;
        }
      }
      if (legBye != null) {
        _legBye = legBye;
        if (legBye) {
          _bye = false;
          _wide = false;
        }
      }
      // Only a run-out can dismiss a batter on a wide.
      if (_wide && _wicket && _wicketType != WicketType.runOut) {
        _wicketType = WicketType.runOut;
      }
    });
  }

  void _save() {
    final replacement = widget.ball.copyWith(
      baseRuns: _runs,
      isWide: _wide,
      isNoBall: _noBall,
      isBye: _bye,
      isLegBye: _legBye,
      isWicket: _wicket,
      wicketType: _wicket ? (_wicketType ?? WicketType.bowled) : null,
    );
    Navigator.pop(context, EditBallResult.edited(replacement));
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove this delivery?'),
        content: const Text(
          'The rest of the innings will be renumbered and the score '
          'recalculated.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.wicket),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      Navigator.pop(context, const EditBallResult.remove());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = widget.ball;

    return AlertDialog(
      title: Text('Over ${b.overNumber}.${b.ballNumber}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.batsmanName}  to  ${widget.bowlerName}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),

            Text('Runs off the bat', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final r in [0, 1, 2, 3, 4, 5, 6])
                  ChoiceChip(
                    label: Text('$r'),
                    selected: _runs == r,
                    onSelected: (_) => setState(() => _runs = r),
                  ),
              ],
            ),
            const SizedBox(height: 16),

            Text('Extra', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilterChip(
                  label: const Text('Wide'),
                  selected: _wide,
                  onSelected: (v) => _setExtra(wide: v),
                ),
                FilterChip(
                  label: const Text('No ball'),
                  selected: _noBall,
                  onSelected: (v) => _setExtra(noBall: v),
                ),
                FilterChip(
                  label: const Text('Bye'),
                  selected: _bye,
                  onSelected: (v) => _setExtra(bye: v),
                ),
                FilterChip(
                  label: const Text('Leg bye'),
                  selected: _legBye,
                  onSelected: (v) => _setExtra(legBye: v),
                ),
              ],
            ),
            const SizedBox(height: 16),

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Wicket'),
              value: _wicket,
              onChanged: (v) => setState(() {
                _wicket = v;
                _wicketType ??= WicketType.bowled;
              }),
            ),
            if (_wicket)
              DropdownButtonFormField<WicketType>(
                initialValue: _wicketType ?? WicketType.bowled,
                decoration: const InputDecoration(labelText: 'How out'),
                items: [
                  for (final t in WicketType.values)
                    DropdownMenuItem(
                      value: t,
                      // Only a run-out stands on a wide.
                      enabled: !_wide || t == WicketType.runOut,
                      child: Text(_wicketLabel(t)),
                    ),
                ],
                onChanged: (v) => setState(() => _wicketType = v),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _confirmDelete,
          style: TextButton.styleFrom(foregroundColor: AppColors.wicket),
          child: const Text('Remove'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }

  static String _wicketLabel(WicketType t) => switch (t) {
        WicketType.bowled => 'Bowled',
        WicketType.caught => 'Caught',
        WicketType.runOut => 'Run out',
        WicketType.lbw => 'LBW',
        WicketType.stumped => 'Stumped',
        WicketType.hitWicket => 'Hit wicket',
        WicketType.retiredHurt => 'Retired hurt',
        WicketType.retiredOut => 'Retired out',
      };
}
