import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../engines/rule_engine.dart';
import '../../models/ball.dart';
import '../../models/match.dart';
import '../../models/player.dart';
import '../../providers/match_provider.dart';
import '../../services/scorecard_pdf.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/match_view.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/graphs_tab_widget.dart';
import '../../widgets/match_live_tab.dart';
import '../../widgets/match_widgets.dart';
import '../../widgets/squads_tab_widget.dart';
import 'player_profile_screen.dart';

/// A whole match on one screen. Used for finished matches, for the scorer
/// checking the card mid-match, and for anyone watching live.
class ScorecardScreen extends StatefulWidget {
  const ScorecardScreen({
    super.key,
    required this.match,
    this.tag,
    this.onClose,
    this.title,
  });

  final CricketMatch match;

  /// Shown at the top right when watching live.
  final Widget? tag;

  /// Replaces the back arrow with a close button.
  final VoidCallback? onClose;
  final String? title;

  @override
  State<ScorecardScreen> createState() => _ScorecardScreenState();
}

class _ScorecardScreenState extends State<ScorecardScreen>
    with TickerProviderStateMixin {
  late TabController _tabs = _newController();

  /// While this phone is scoring the match, show the live copy.
  CricketMatch _match(BuildContext context) {
    final current = context.watch<MatchProvider>().currentMatch;
    return current?.id == widget.match.id ? current! : widget.match;
  }

  List<String> _names(CricketMatch m) => [
        m.isMatchComplete ? 'Summary' : 'Live',
        'Scorecard',
        if (m.isSuperOver) 'Super over',
        'Overs',
        'Graphs',
        'Squads',
        'Commentary',
      ];

  TabController _newController() =>
      TabController(length: _names(widget.match).length, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final match = _match(context);
    final names = _names(match);
    if (names.length != _tabs.length) {
      // A super over has just begun: one more tab, same place.
      final at = _tabs.index;
      _tabs.dispose();
      _tabs = TabController(length: names.length, vsync: this, initialIndex: at);
    }
    final view = MatchView(match);

    return Scaffold(
      appBar: AppBar(
        leading: widget.onClose == null
            ? null
            : IconButton(
                icon: const Icon(Icons.close_rounded),
                tooltip: 'Stop watching',
                onPressed: widget.onClose,
              ),
        title: Text(
            widget.title ?? '${match.team1.name} v ${match.team2.name}'),
        actions: [
          if (match.isMatchComplete || widget.tag == null)
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: 'Share scorecard',
              onPressed: () => _share(match),
            ),
          if (widget.tag != null)
            Padding(
              padding: const EdgeInsets.only(right: AppTheme.gutter),
              child: Center(child: widget.tag),
            ),
        ],
      ),
      body: Column(
        children: [
          Scoreboard(view: view),
          Material(
            color: AppColors.card,
            child: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tabs: [for (final n in names) Tab(text: n)],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                MatchLiveTab(match: match),
                _InningsTab(MatchView.regular(match)),
                if (match.isSuperOver) _InningsTab(view),
                _OversTab(MatchView.regular(match)),
                GraphsTabWidget(match: match),
                SquadsTabWidget(match: match),
                _CommentaryTab(view),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _share(CricketMatch match) async {
    final choice = await showAppSheet<String>(
      context,
      title: 'Share scorecard',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
            title: const Text('Full scorecard'),
            subtitle: const Text('PDF with both innings'),
            onTap: () => Navigator.pop(ctx, 'pdf'),
          ),
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
            title: const Text('Short summary'),
            subtitle: const Text('Text message with the scores'),
            onTap: () => Navigator.pop(ctx, 'text'),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'text') {
      await SharePlus.instance.share(ShareParams(text: summaryText(match)));
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
        const SnackBar(content: Text('Preparing the scorecard...')));
    try {
      final file = await ScorecardPdf.build(match);
      messenger.hideCurrentSnackBar();
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        text: '${match.team1.name} v ${match.team2.name}',
      ));
    } catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
          SnackBar(content: Text('Could not make the PDF: $e')));
    }
  }
}

/// The match in a few lines, for pasting into a chat.
String summaryText(CricketMatch match) {
  final v = MatchView.regular(match);
  final out = StringBuffer('${match.team1.name} v ${match.team2.name}\n');
  for (final i in [v.first, v.second].where((i) => i.started)) {
    out.write('\n${i.team.name} ${i.score} (${i.overs} overs)');
    final ids = {for (final b in i.balls) b.batsmanId}.toList()
      ..sort((a, b) => v.batter(b, i).runs.compareTo(v.batter(a, i).runs));
    if (ids.isNotEmpty) {
      final f = v.batter(ids.first, i);
      out.write('\nTop scorer: ${v.nameOf(ids.first)} ${f.runs} (${f.balls})');
    }
    out.write('\n');
  }
  if (match.isMatchComplete) {
    out.write('\n${match.result ?? ''}');
    final best =
        match.isNoResult ? null : RuleEngine.calculatePlayerOfMatch(match);
    if (best != null) out.write('\nPlayer of the match: ${best.name}');
  }
  out.write('\n\nScored with CricScores');
  return out.toString();
}

const _tabPadding = EdgeInsets.fromLTRB(16, 12, 16, 24);

// ---------------------------------------------------------------------------
// Scorecard
// ---------------------------------------------------------------------------

class _InningsTab extends StatefulWidget {
  const _InningsTab(this.view);
  final MatchView view;

  @override
  State<_InningsTab> createState() => _InningsTabState();
}

class _InningsTabState extends State<_InningsTab>
    with AutomaticKeepAliveClientMixin {
  /// Null until the reader chooses, so the card follows the live innings.
  bool? _second;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final v = widget.view;
    final showSecond = _second ?? v.isChase;
    final innings = showSecond ? v.second : v.first;
    return ListView(
      padding: _tabPadding,
      children: [
        InningsPicker(
          view: v,
          showSecond: showSecond,
          onChanged: (s) => setState(() => _second = s),
        ),
        const SizedBox(height: 8),
        if (innings.balls.isEmpty)
          const EmptyNote('No balls bowled yet',
              'The scorecard fills in as the innings is played.')
        else ...[
          _BattingCard(v, innings),
          _BowlingCard(v, innings),
          _WicketsCard(v, innings),
          _PartnershipsCard(v, innings),
        ],
      ],
    );
  }
}

/// A row of a stats table: a name (with a note under it) and number columns.
class _TableRow extends StatelessWidget {
  const _TableRow(this.name, this.cells,
      {this.note, this.header = false, this.onTap});
  final String name;
  final String? note;
  final List<(String, double)> cells;
  final bool header;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cellStyle = (header ? text.labelMedium : text.bodyMedium)?.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()]);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding:
            EdgeInsets.symmetric(horizontal: 14, vertical: header ? 8 : 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: header
                          ? text.labelMedium
                          : text.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w500)),
                  if (note != null) Text(note!, style: text.labelMedium),
                ],
              ),
            ),
            for (final (i, (value, width)) in cells.indexed)
              SizedBox(
                width: width,
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  style: i == 0 && !header
                      ? cellStyle?.copyWith(fontWeight: FontWeight.w700)
                      : cellStyle,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

void _openProfile(BuildContext context, Player? p) {
  if (p == null) return;
  Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PlayerProfileScreen(player: p)));
}

class _BattingCard extends StatelessWidget {
  const _BattingCard(this.view, this.innings);
  final MatchView view;
  final InningsView innings;

  @override
  Widget build(BuildContext context) {
    // Batting order: the order they first appeared at either end.
    final order = <String>{};
    final outs = <String, Ball>{};
    var wides = 0, noBalls = 0, byes = 0, legByes = 0, off = 0;
    for (final b in innings.balls) {
      order.add(b.batsmanId);
      if (b.nonStrikerId.isNotEmpty) order.add(b.nonStrikerId);
      if (b.dismissedId != null) outs[b.dismissedId!] = b;
      wides += b.wideRuns;
      noBalls += b.noBallPenalty;
      byes += b.byeRuns;
      legByes += b.legByeRuns;
      off += teamRuns(b);
    }
    final live = !view.match.isMatchComplete &&
        identical(innings.balls, view.current.balls);
    if (live) {
      for (final id in [
        view.match.currentBatsmanStrikeId,
        view.match.currentBatsmanNonStrikeId
      ]) {
        if (id != null) order.add(id);
      }
    }
    final extras = wides + noBalls + byes + legByes;
    final waiting =
        innings.team.playingXI.where((p) => !order.contains(p.id)).toList();
    final adjustments = innings.runs - off;
    final wicketCosts = innings.balls.fold(
        0, (s, b) => s + teamRuns(b) - b.runsScored);
    final text = Theme.of(context).textTheme;

    String status(String id) {
      final out = outs[id];
      if (out != null) return view.dismissal(out);
      final p = view.player(id);
      if (live && p?.status == PlayerStatus.retiredHurt) return 'retired hurt';
      return 'not out';
    }

    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _TableRow('Batting',
              [('R', 32), ('B', 32), ('4s', 28), ('6s', 28), ('SR', 46)],
              header: true),
          const Divider(),
          for (final id in order)
            () {
              final f = view.batter(id, innings);
              return _TableRow(
                view.nameOf(id),
                [
                  ('${f.runs}', 32),
                  ('${f.balls}', 32),
                  ('${f.fours}', 28),
                  ('${f.sixes}', 28),
                  (
                    f.balls == 0
                        ? '-'
                        : (f.runs * 100 / f.balls).toStringAsFixed(0),
                    46
                  ),
                ],
                note: status(id),
                onTap: () => _openProfile(context, view.player(id)),
              );
            }(),
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: [
                FactRow(
                  'Extras',
                  extras == 0
                      ? '0'
                      : '$extras (${[
                          if (wides > 0) 'wd $wides',
                          if (noBalls > 0) 'nb $noBalls',
                          if (byes > 0) 'b $byes',
                          if (legByes > 0) 'lb $legByes',
                        ].join(', ')})',
                ),
                if (wicketCosts != 0)
                  FactRow('Power over wickets', '$wicketCosts'),
                if (adjustments != 0)
                  FactRow('Penalty runs',
                      adjustments > 0 ? '+$adjustments' : '$adjustments'),
                FactRow('Total', '${innings.score}  (${innings.overs} overs)'),
                if (waiting.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${live ? 'Yet to bat' : 'Did not bat'}: '
                      '${waiting.map((p) => p.name).join(', ')}',
                      style: text.bodySmall,
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BowlingCard extends StatelessWidget {
  const _BowlingCard(this.view, this.innings);
  final MatchView view;
  final InningsView innings;

  @override
  Widget build(BuildContext context) {
    final maidens = <String, int>{};
    for (final o in MatchView.oversOf(innings)) {
      if (RuleEngine.isMaiden(o.balls)) {
        final id = o.balls.last.bowlerId;
        maidens[id] = (maidens[id] ?? 0) + 1;
      }
    }
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          const _TableRow('Bowling',
              [('O', 36), ('M', 28), ('R', 32), ('W', 28), ('Econ', 46)],
              header: true),
          const Divider(),
          for (final id in {for (final b in innings.balls) b.bowlerId})
            () {
              final f = view.bowling(id, innings);
              return _TableRow(
                view.nameOf(id),
                [
                  (f.overs, 36),
                  ('${maidens[id] ?? 0}', 28),
                  ('${f.runs}', 32),
                  ('${f.wickets}', 28),
                  (
                    f.legalBalls == 0
                        ? '-'
                        : (f.runs * 6 / f.legalBalls).toStringAsFixed(1),
                    46
                  ),
                ],
                onTap: () => _openProfile(context, view.player(id)),
              );
            }(),
        ],
      ),
    );
  }
}

class _WicketsCard extends StatelessWidget {
  const _WicketsCard(this.view, this.innings);
  final MatchView view;
  final InningsView innings;

  @override
  Widget build(BuildContext context) {
    var total = 0, wickets = 0;
    final rows = <Widget>[];
    for (final b in innings.balls) {
      total += teamRuns(b);
      if (!b.isWicket) continue;
      wickets++;
      rows.add(FactRow('${total < 0 ? 0 : total}/$wickets',
          '${view.nameOf(b.dismissedId)} (${b.overNumber}.${b.ballNumber})'));
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    return Panel(title: 'Fall of wickets', child: Column(children: rows));
  }
}

class _PartnershipsCard extends StatelessWidget {
  const _PartnershipsCard(this.view, this.innings);
  final MatchView view;
  final InningsView innings;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    final pair = <String>{};
    var runs = 0, balls = 0;
    void close() {
      if (pair.isEmpty) return;
      rows.add(FactRow(
        pair.take(2).map((id) => view.nameOf(id).split(' ').last).join(' and '),
        '$runs ($balls)',
      ));
      pair.clear();
      runs = balls = 0;
    }

    for (final b in innings.balls) {
      pair.add(b.batsmanId);
      if (b.nonStrikerId.isNotEmpty) pair.add(b.nonStrikerId);
      runs += b.runsScored;
      if (b.isLegal) balls++;
      if (b.isWicket) close();
    }
    close();
    return Panel(title: 'Partnerships', child: Column(children: rows));
  }
}

// ---------------------------------------------------------------------------
// Overs
// ---------------------------------------------------------------------------

class _OversTab extends StatefulWidget {
  const _OversTab(this.view);
  final MatchView view;

  @override
  State<_OversTab> createState() => _OversTabState();
}

class _OversTabState extends State<_OversTab>
    with AutomaticKeepAliveClientMixin {
  bool? _second;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final v = widget.view;
    final showSecond = _second ?? v.isChase;
    final overs = MatchView.oversOf(showSecond ? v.second : v.first);
    return ListView(
      padding: _tabPadding,
      children: [
        InningsPicker(
          view: v,
          showSecond: showSecond,
          onChanged: (s) => setState(() => _second = s),
        ),
        const SizedBox(height: 8),
        if (overs.isEmpty)
          const EmptyNote('No balls bowled yet', 'Each over appears here.')
        else
          Panel(
            child: Column(
              children: [
                for (final (i, o) in overs.reversed.indexed) ...[
                  if (i > 0)
                    const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Divider()),
                  OverRow(o),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 54, top: 6),
                      child: Text(
                          {for (final b in o.balls) v.nameOf(b.bowlerId)}
                              .join(', '),
                          style: Theme.of(context).textTheme.bodySmall),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Commentary
// ---------------------------------------------------------------------------

enum _Filter {
  all('All'),
  boundaries('Fours and sixes'),
  wickets('Wickets'),
  extras('Extras');

  const _Filter(this.label);
  final String label;

  bool allows(Ball b) => switch (this) {
        all => true,
        boundaries => b.isFour || b.isSix,
        wickets => b.isWicket,
        extras => b.extraRuns > 0,
      };
}

class _CommentaryTab extends StatefulWidget {
  const _CommentaryTab(this.view);
  final MatchView view;

  @override
  State<_CommentaryTab> createState() => _CommentaryTabState();
}

class _CommentaryTabState extends State<_CommentaryTab>
    with AutomaticKeepAliveClientMixin {
  _Filter _filter = _Filter.all;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final v = widget.view;
    final main = MatchView.regular(v.match);
    final innings = [
      if (v.match.isSuperOver) ...[v.second, v.first],
      main.second,
      main.first,
    ];
    final balls = [
      for (final i in innings) ...i.balls.reversed.where(_filter.allows),
    ];
    final text = Theme.of(context).textTheme;

    return ListView.builder(
      padding: _tabPadding,
      itemCount: balls.isEmpty ? 2 : balls.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in _Filter.values)
                ChoiceChip(
                  label: Text(f.label),
                  selected: _filter == f,
                  onSelected: (_) => setState(() => _filter = f),
                ),
            ]),
          );
        }
        if (balls.isEmpty) {
          return const EmptyNote('Nothing here yet', 'Try another filter.');
        }
        final b = balls[i - 1];
        final said = b.commentary?.trim() ?? '';
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BallChip(b),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(said.isEmpty ? v.describe(b) : said,
                        style: text.bodyMedium),
                    const SizedBox(height: 2),
                    Text(
                      '${b.overNumber}.${b.ballNumber}  '
                      '${v.nameOf(b.bowlerId)} to ${v.nameOf(b.batsmanId)}',
                      style: text.labelMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
