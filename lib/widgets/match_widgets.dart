import 'package:flutter/material.dart';

import '../models/ball.dart';
import '../models/match.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/match_view.dart';
import 'animated_score.dart';

/// Digits that all take the same width, so columns line up and a changing
/// score does not shuffle sideways.
const _figures = [FontFeature.tabularFigures()];

/// The dark blue score at the top of home, scoring and watching.
class Scoreboard extends StatelessWidget {
  const Scoreboard({super.key, required this.view, this.caption});

  final MatchView view;

  /// Small line above the score, such as "Your match, 2nd innings".
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final done = view.match.isMatchComplete;
    // While it is being played the side batting leads. Afterwards the teams go
    // back to the order they batted in, as any scorecard would show them.
    final top = done ? view.first : view.current;
    final bottom = done ? view.second : view.other;

    return Container(
      width: double.infinity,
      color: AppColors.header,
      padding: const EdgeInsets.fromLTRB(
          AppTheme.gutter, 4, AppTheme.gutter, AppTheme.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (caption != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(caption!, style: _onNavy(14, muted: true)),
            ),
          if (done)
            _teamLine(top, 18, winner: view.match.winnerTeamId == top.team.id)
          else
            _leadLine(top),
          const SizedBox(height: 4),
          _teamLine(bottom, done ? 18 : 16,
              winner: done && view.match.winnerTeamId == bottom.team.id),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.headerChip,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(view.headline,
                      style: _onNavy(16, weight: FontWeight.w600)),
                ),
                if (view.headlineDetail != null) ...[
                  const SizedBox(width: 12),
                  Text(view.headlineDetail!, style: _onNavy(14, muted: true)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _leadLine(InningsView i) {
    final big = _onNavy(40, weight: FontWeight.w700).copyWith(height: 1.1);
    return Semantics(
      label: '${i.team.name} ${i.score}, ${i.overs} overs',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(i.team.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _onNavy(19, weight: FontWeight.w600)),
          ),
          const SizedBox(width: 12),
          AnimatedScoreNumber(value: i.runs, style: big),
          Text('/${i.wickets}', style: big),
          const SizedBox(width: 8),
          Text('${i.overs} ov', style: _onNavy(16, muted: true)),
        ],
      ),
    );
  }

  Widget _teamLine(InningsView i, double size, {bool winner = false}) {
    final style = winner
        ? _onNavy(size, weight: FontWeight.w700)
        : _onNavy(size, muted: true);
    return Row(
      children: [
        Expanded(
          child: Text(i.team.name,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
        ),
        const SizedBox(width: 12),
        Text(i.started ? '${i.score}  ${i.overs} ov' : 'Yet to bat',
            style: style),
      ],
    );
  }

  static TextStyle _onNavy(double size,
          {FontWeight weight = FontWeight.w400, bool muted = false}) =>
      TextStyle(
        fontFamily: 'Roboto',
        fontSize: size,
        fontWeight: weight,
        color: muted ? AppColors.onHeaderMuted : AppColors.onHeader,
        fontFeatures: _figures,
      );
}

/// One delivery: 4 is tinted, 6 is solid, a wicket is red.
class BallChip extends StatelessWidget {
  const BallChip(this.ball, {super.key, this.size = 34, this.onTap});

  final Ball ball;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (Color fill, Color ink, Color edge) = ball.isWicket
        ? (AppColors.wicket, AppColors.onWicket, AppColors.wicket)
        : ball.isSix
            ? (AppColors.primary, AppColors.onPrimary, AppColors.primary)
            : ball.isFour
                ? (
                    AppColors.primaryTint,
                    AppColors.primary,
                    AppColors.primaryBorder
                  )
                : (AppColors.card, AppColors.textPrimary, AppColors.outline);
    final chip = Container(
      width: size,
      height: size,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: edge),
        borderRadius: BorderRadius.circular(8),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          ballLabel(ball),
          style: TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: ink,
            fontFeatures: _figures,
          ),
        ),
      ),
    );
    if (onTap == null) return chip;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6), child: chip),
    );
  }
}

/// "Over 4" followed by its deliveries and, optionally, the total.
class OverRow extends StatelessWidget {
  const OverRow(this.over,
      {super.key, this.showBlanks = false, this.showTotal = true, this.onTap});

  final OverView over;

  /// Faint boxes for the balls still to come.
  final bool showBlanks;
  final bool showTotal;
  final void Function(Ball)? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final legal = over.balls.where((b) => b.isLegal).length;
    return Row(
      children: [
        SizedBox(
          width: 54,
          child: Text('Over ${over.number + 1}', style: text.bodySmall),
        ),
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            // Six balls fit on one line on all but the narrowest phones.
            final size = ((box.maxWidth - 25) / 6).clamp(28.0, 34.0);
            return Wrap(
              spacing: 5,
              runSpacing: 6,
              alignment: showTotal ? WrapAlignment.start : WrapAlignment.end,
              children: [
                for (final b in over.balls)
                  BallPopIn(
                    key: ValueKey(b.id),
                    isNewest: showBlanks && b == over.balls.last,
                    child: BallChip(b,
                        size: size,
                        onTap: onTap == null ? null : () => onTap!(b)),
                  ),
                if (showBlanks)
                  for (var i = legal; i < 6; i++)
                    Padding(
                      padding: EdgeInsets.symmetric(
                          vertical: onTap == null ? 0 : 6),
                      child: Container(
                        width: size,
                        height: size,
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.divider),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
              ],
            );
          }),
        ),
        if (showTotal) ...[
          const SizedBox(width: 10),
          Text('${over.runs}', style: text.titleSmall),
        ],
      ],
    );
  }
}

/// Both batters and the bowler. The dot marks who is facing.
class AtTheCrease extends StatelessWidget {
  const AtTheCrease(this.view, {super.key});
  final MatchView view;

  @override
  Widget build(BuildContext context) {
    final bowler = view.bowler;
    final figures = view.bowling(bowler?.id);
    return Column(
      children: [
        _batter(context, view.match.currentBatsmanStrikeId, facing: true),
        if (view.match.currentBatsmanNonStrikeId != null ||
            !view.match.config.lastManStandingEnabled)
          _batter(context, view.match.currentBatsmanNonStrikeId),
        const Padding(
            padding: EdgeInsets.symmetric(vertical: 6), child: Divider()),
        _line(
          context,
          name: bowler?.name ?? 'Choose a bowler',
          tag: bowler == null ? null : 'bowling',
          value: bowler == null ? '' : figures.score,
          detail: bowler == null ? '' : '${figures.overs} ov',
        ),
      ],
    );
  }

  Widget _batter(BuildContext context, String? id, {bool facing = false}) {
    final f = view.batter(id);
    return _line(
      context,
      name: view.player(id)?.name ?? 'Next batter',
      facing: facing && id != null,
      value: id == null ? '' : '${f.runs}',
      detail: id == null ? '' : plural(f.balls, 'ball'),
    );
  }

  Widget _line(BuildContext context,
      {required String name,
      String? tag,
      bool facing = false,
      required String value,
      required String detail}) {
    final text = Theme.of(context).textTheme;
    final weight = facing ? FontWeight.w600 : FontWeight.w400;
    return Semantics(
      label: '$name${facing ? ', on strike' : ''}, $value, $detail',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(right: 10),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: facing ? AppColors.primary : Colors.transparent,
              ),
            ),
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: name,
                  style: text.bodyLarge?.copyWith(fontWeight: weight),
                  children: [
                    if (tag != null)
                      TextSpan(text: '  $tag', style: text.bodySmall),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(value,
                style: text.titleMedium?.copyWith(fontFeatures: _figures)),
            SizedBox(
              width: 72,
              child: Text(detail,
                  textAlign: TextAlign.right,
                  style: text.bodySmall?.copyWith(fontFeatures: _figures)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A label on the left and its value on the right.
class FactRow extends StatelessWidget {
  const FactRow(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.bodySmall),
          const SizedBox(width: 16),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style: text.titleSmall?.copyWith(fontFeatures: _figures)),
          ),
        ],
      ),
    );
  }
}

/// A plain card with the app's standard padding.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.title, this.padding});
  final Widget child;
  final String? title;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding ?? const EdgeInsets.all(16),
        child: title == null
            ? child
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title!, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  child,
                ],
              ),
      ),
    );
  }
}

/// A match in a list: both teams in the order they batted, then the outcome.
class MatchTile extends StatelessWidget {
  const MatchTile(this.match, {super.key, this.onTap, this.footnote, this.trailing});

  final CricketMatch match;
  final VoidCallback? onTap;
  final String? footnote;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final view = MatchView.regular(match);
    final text = Theme.of(context).textTheme;

    Widget line(InningsView i) {
      final won = match.winnerTeamId == i.team.id;
      final style = text.bodyMedium?.copyWith(
        fontWeight: won ? FontWeight.w600 : FontWeight.w400,
        color: won || !match.isMatchComplete
            ? AppColors.textPrimary
            : AppColors.textSecondary,
        fontFeatures: _figures,
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Expanded(
              child: Text(i.team.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
          const SizedBox(width: 12),
          Text(i.started ? '${i.score}  (${i.overs})' : 'Yet to bat',
              style: style),
        ]),
      );
    }

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            line(view.first),
            line(view.second),
            const SizedBox(height: 2),
            Text(MatchView(match).headline,
                style: text.bodySmall),
            if (footnote != null) Text(footnote!, style: text.bodySmall),
            if (trailing != null) ...[const SizedBox(height: 10), trailing!],
          ],
        ),
      ),
    );
  }
}

/// Shown when a list has nothing in it.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.title, this.hint, {super.key});
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, textAlign: TextAlign.center, style: text.titleMedium),
          const SizedBox(height: 6),
          Text(hint, textAlign: TextAlign.center, style: text.bodySmall),
        ],
      ),
    );
  }
}

/// Switches between the two innings.
class InningsPicker extends StatelessWidget {
  const InningsPicker(
      {super.key, required this.view, required this.showSecond, required this.onChanged});
  final MatchView view;
  final bool showSecond;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          label: Text(view.first.team.name),
          selected: !showSecond,
          onSelected: (_) => onChanged(false),
        ),
        ChoiceChip(
          label: Text(view.second.team.name),
          selected: showSecond,
          onSelected: view.second.started ? (_) => onChanged(true) : null,
        ),
      ],
    );
  }
}
