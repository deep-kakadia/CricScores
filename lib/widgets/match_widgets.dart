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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            constraints: const BoxConstraints(minHeight: 44),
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
                  Text(view.headlineDetail!,
                      textAlign: TextAlign.right,
                      style: _onNavy(14).copyWith(height: 1.35)),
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
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 54),
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text('Over ${over.number + 1}', style: text.bodySmall),
          ),
        ),
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            // Boxes shrink so that six balls stay on one line.
            final size = ((box.maxWidth - 25) / 6).floorToDouble().clamp(24.0, 34.0);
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

/// A row of a stats table: a name (with a note under it) and number columns.
/// The live screen and the scorecard share it, so their columns always match.
class StatRow extends StatelessWidget {
  const StatRow(
    this.name,
    this.cells, {
    super.key,
    this.note,
    this.header = false,
    this.marked = false,
    this.dense = false,
    this.boldAt = 0,
    this.inset = 14,
    this.onTap,
  });

  const StatRow.battingHeader({Key? key, bool dense = false, double inset = 14})
      : this('Batting', const ['R', 'B', '4s', '6s', 'SR'],
            key: key, header: true, dense: dense, inset: inset);

  const StatRow.bowlingHeader({Key? key, bool dense = false, double inset = 14})
      : this('Bowling', const ['O', 'M', 'R', 'W', 'Econ'],
            key: key, header: true, dense: dense, inset: inset);

  StatRow.batter(String name, BatterFigures f,
      {Key? key,
      String? note,
      bool marked = false,
      bool dense = false,
      double inset = 14,
      VoidCallback? onTap})
      : this(name,
            ['${f.runs}', '${f.balls}', '${f.fours}', '${f.sixes}', f.strikeRate],
            key: key, note: note, marked: marked, dense: dense, inset: inset, onTap: onTap);

  StatRow.bowler(String name, BowlerFigures f,
      {Key? key,
      bool marked = false,
      bool dense = false,
      double inset = 14,
      VoidCallback? onTap})
      : this(name,
            [f.overs, '${f.maidens}', '${f.runs}', '${f.wickets}', f.economy],
            key: key, boldAt: 3, marked: marked, dense: dense, inset: inset, onTap: onTap);

  final String name;
  final String? note;
  final List<String> cells;
  final bool header;

  /// On strike, or bowling now. Shown with a star, as on television.
  final bool marked;

  /// Closer rows, for short phones.
  final bool dense;

  /// The column that matters most: runs for a batter, wickets for a bowler.
  final int boldAt;
  final double inset;
  final VoidCallback? onTap;

  static const _widths = [32.0, 30.0, 28.0, 28.0, 48.0];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cellStyle = (header ? text.labelMedium : text.bodyMedium)
        ?.copyWith(fontFeatures: _figures);
    final nameStyle = header
        ? text.labelMedium
        : text.bodyMedium?.copyWith(
            fontWeight: marked ? FontWeight.w700 : FontWeight.w500);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
            horizontal: inset, vertical: dense ? 3 : (header ? 7 : 8)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                          child: header
                              ? Text(name, maxLines: 1, style: nameStyle)
                              : _FittedName(name, nameStyle)),
                      if (marked)
                        Text(' *',
                            semanticsLabel: ', now',
                            style: nameStyle?.copyWith(
                                color: AppColors.primary)),
                    ],
                  ),
                  if (note != null) Text(note!, style: text.labelMedium),
                ],
              ),
            ),
            for (final (i, value) in cells.indexed)
              SizedBox(
                width: _widths[i],
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  // Large text settings shrink a number rather than cut it.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: i == boldAt && !header
                          ? cellStyle?.copyWith(fontWeight: FontWeight.w700)
                          : cellStyle,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A full name where it fits, otherwise "S Menon".
class _FittedName extends StatelessWidget {
  const _FittedName(this.name, this.style);
  final String name;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final painter = TextPainter(
        text: TextSpan(
            text: name, style: DefaultTextStyle.of(context).style.merge(style)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final fits = painter.width <= box.maxWidth;
      painter.dispose();
      final parts = name.trim().split(RegExp(r'\s+'));
      return Text(
        fits || parts.length < 2
            ? name
            : '${parts.first.characters.first} ${parts.last}',
        semanticsLabel: name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    });
  }
}

/// Both batters and both bowlers with full figures, the way cricket
/// scoreboards show them.
class AtTheCrease extends StatelessWidget {
  const AtTheCrease(this.view,
      {super.key, this.inset = 0, this.dense = false});
  final MatchView view;
  final double inset;

  /// For short phones: closer rows, and only whoever is bowling now.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final match = view.match;
    final bowler = view.bowler;
    final other = view.otherBowler;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatRow.battingHeader(dense: dense, inset: inset),
        const Divider(),
        _batter(match.currentBatsmanStrikeId, facing: true),
        if (match.currentBatsmanNonStrikeId != null ||
            !match.config.lastManStandingEnabled)
          _batter(match.currentBatsmanNonStrikeId),
        const Divider(),
        StatRow.bowlingHeader(dense: dense, inset: inset),
        const Divider(),
        if (bowler != null)
          StatRow.bowler(bowler.name, view.bowling(bowler.id),
              marked: true, dense: dense, inset: inset),
        if (bowler == null && other == null)
          StatRow('Next bowler', const [], dense: dense, inset: inset),
        if (other != null && (!dense || bowler == null))
          StatRow.bowler(other.name, view.bowling(other.id), dense: dense, inset: inset),
      ],
    );
  }

  Widget _batter(String? id, {bool facing = false}) {
    final p = view.player(id);
    return p == null
        ? StatRow('Next batter', const [], dense: dense, inset: inset)
        : StatRow.batter(p.name, view.batter(id),
            marked: facing, dense: dense, inset: inset);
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
