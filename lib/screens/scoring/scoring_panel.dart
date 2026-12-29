import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../engines/rule_engine.dart';
import '../../engines/score_actions.dart';
import '../../models/ball.dart';
import '../../models/match.dart';
import '../../models/player.dart';
import '../../providers/match_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/match_view.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/match_widgets.dart';
import '../../widgets/win_bar.dart';
import '../ground_preview/ground_preview_screen.dart';
import 'edit_ball_sheet.dart';
import 'wicket_sheet.dart';

/// The working part of scoring: who is in, this over, and the buttons.
///
/// It never changes the match itself. It works out what the match needs next
/// (a batter, a bowler, the second innings) purely from its current state, asks
/// for that, and hands a [ScoreAction] to [onAction]. Because nothing depends
/// on what was tapped before, it picks up correctly after an undo, after the
/// app was closed mid-over, or when scoring moves to another phone.
class ScoringPanel extends StatefulWidget {
  const ScoringPanel({
    super.key,
    required this.match,
    required this.onAction,
    required this.onFinished,
    required this.onLeave,
  });

  final CricketMatch match;

  /// Applies an action. Completes once [match] reflects it.
  final Future<void> Function(ScoreAction) onAction;

  /// The match is over and the scorer has seen the result.
  final VoidCallback onFinished;

  /// The scorer backed out before a ball was bowled.
  final VoidCallback onLeave;

  @override
  State<ScoringPanel> createState() => _ScoringPanelState();
}

enum _Extra {
  wide('Wide'),
  noBall('No ball'),
  bye('Bye'),
  legBye('Leg bye');

  const _Extra(this.label);
  final String label;
}

class _ScoringPanelState extends State<ScoringPanel> {
  final Set<_Extra> _extras = {};
  bool _hitBox = false;
  bool _busy = false;
  bool _prompting = false;

  /// After a run out only the scorer knows who ended up facing.
  bool _askWhoFaces = false;

  /// The over start a bowler was already chosen for, so that having only one
  /// eligible bowler cannot ask the same question for ever.
  int _bowlerChosenAt = -1;

  MatchView get _view => MatchView(widget.match);

  @override
  void initState() {
    super.initState();
    _scheduleCheck();
  }

  @override
  void didUpdateWidget(covariant ScoringPanel old) {
    super.didUpdateWidget(old);
    _scheduleCheck();
  }

  void _scheduleCheck() {
    if (_prompting || _busy) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _askForWhatIsMissing());
  }

  Future<void> _run(ScoreAction action) async {
    await widget.onAction(action);
    // Let the parent hand over the updated match before looking at it again.
    await WidgetsBinding.instance.endOfFrame;
  }

  // ---------------------------------------------------------------------------
  // What does the match need next?
  // ---------------------------------------------------------------------------

  Future<void> _askForWhatIsMissing() async {
    if (_prompting || _busy || !mounted) return;
    _prompting = true;
    try {
      while (mounted && await _askNext()) {}
    } finally {
      _prompting = false;
    }
  }

  /// Handles one missing thing. True means look again.
  Future<bool> _askNext() async {
    final v = _view;
    final m = widget.match;
    if (m.isMatchComplete) return _askAfterMatch(v);
    if (v.inningsOver) return _askInningsBreak(v);
    if (m.currentBatsmanStrikeId == null) return _askBatter(v, striker: true);
    if (m.currentBatsmanNonStrikeId == null && !_batsAlone(v)) {
      return _askBatter(v, striker: false);
    }
    if (_askWhoFaces) return _askFacing(v);
    if (_needsBowler(v)) return _askBowler(v);
    return false;
  }

  List<Player> _available(MatchView v) =>
      RuleEngine.getAvailableBatsmen(v.current.team.playingXI);

  bool _batsAlone(MatchView v) =>
      widget.match.config.lastManStandingEnabled &&
      !widget.match.isSuperOver &&
      _available(v).isEmpty;

  bool _needsBowler(MatchView v) {
    final m = widget.match;
    if (m.currentBowlerId == null) return true;
    final balls = v.current.balls;
    if (balls.isEmpty || !balls.last.isLegal) return false;
    return v.current.legalBalls % 6 == 0 &&
        m.currentBowlerId == balls.last.bowlerId &&
        _bowlerChosenAt != v.current.legalBalls;
  }

  SheetExit _exitFor(MatchView v) =>
      v.current.balls.isEmpty ? SheetExit.leave : SheetExit.undo;

  /// Returns the chosen player, having dealt with undo or leave itself.
  Future<Player?> _choose(Future<Object?> picker) async {
    final picked = await picker;
    if (picked is Player) return picked;
    if (picked == SheetExit.undo) await _undo();
    if (picked == SheetExit.leave && mounted) widget.onLeave();
    return null;
  }

  Future<bool> _askBatter(MatchView v, {required bool striker}) async {
    final available = _available(v);
    if (available.isEmpty) {
      final other = widget.match.currentBatsmanNonStrikeId;
      if (striker && other != null && _batsAlone(v)) {
        await _run(ScoreActions.crease(other, null));
        return true;
      }
      // Fewer players turned up than the match was set up for.
      await _run(ScoreActions.endInnings());
      return true;
    }
    final opening = v.current.balls.isEmpty;
    final picked = await _choose(pickPlayer(
      context,
      title: opening
          ? (striker ? 'Who faces the first ball?' : 'Who is at the other end?')
          : 'Who bats next?',
      subtitle: opening ? '${v.current.team.name} batting' : null,
      players: available,
      suggestedId:
          opening ? available.first.id : RuleEngine.suggestBatsman(available)?.id,
      detail: (p) =>
          p.status == PlayerStatus.retiredHurt ? 'Retired hurt' : null,
      mustAnswer: true,
      exit: _exitFor(v),
    ));
    if (picked == null) return mounted && v.current.balls.isNotEmpty;
    await _run(ScoreActions.batter(picked.id));
    return true;
  }

  Future<bool> _askFacing(MatchView v) async {
    _askWhoFaces = false;
    final s = v.striker, n = v.nonStriker;
    if (s == null || n == null) return true;
    final picked = await _choose(pickPlayer(
      context,
      title: 'Who faces the next ball?',
      players: [s, n],
      mustAnswer: true,
      exit: SheetExit.undo,
    ));
    if (picked == null) return mounted;
    if (picked.id != s.id) await _run(ScoreActions.crease(n.id, s.id));
    return true;
  }

  Future<bool> _askBowler(MatchView v, {bool replacing = false}) async {
    final m = widget.match;
    final balls = v.current.balls;
    // Mid-over the current bowler is being replaced; between overs the one who
    // has just finished must rest.
    final resting = replacing
        ? v.bowler?.id
        : balls.isEmpty
            ? null
            : balls.last.bowlerId;
    final limit = m.config.bowlerLimitEnabled && !m.isSuperOver
        ? m.config.maxOversPerBowler * 6
        : null;
    final all = v.current.bowlingTeam.playingXI;

    String? blocked(Player p) {
      if (p.id == resting) return replacing ? 'Bowling now' : 'Bowled last over';
      if (limit != null && v.bowling(p.id).legalBalls >= limit) {
        return 'Overs finished';
      }
      return null;
    }

    final free = all.where((p) => blocked(p) == null).toList();
    final picked = await _choose(pickPlayer(
      context,
      title: balls.isEmpty
          ? 'Who bowls first?'
          : replacing
              ? 'Who takes over?'
              : 'Who bowls over ${v.current.legalBalls ~/ 6 + 1}?',
      subtitle: free.isEmpty
          ? 'Everyone has finished their overs, so anyone can be chosen.'
          : null,
      players: all,
      suggestedId: RuleEngine.suggestBowler(free, resting)?.id,
      // With nobody eligible the match still has to go on.
      blockedBecause: free.isEmpty ? null : blocked,
      detail: (p) {
        final f = v.bowling(p.id);
        return f.legalBalls == 0 && f.runs == 0
            ? null
            : '${f.score}  (${f.overs})';
      },
      mustAnswer: !replacing,
      exit: replacing ? null : _exitFor(v),
    ));
    if (picked == null) return mounted && !replacing && balls.isNotEmpty;
    _bowlerChosenAt = v.current.legalBalls;
    await _run(ScoreActions.bowler(picked.id));
    return true;
  }

  Future<bool> _askInningsBreak(MatchView v) async {
    final start = await showAppSheet<bool>(
      context,
      title: 'Innings over',
      subtitle: '${v.first.team.name} made ${v.first.score} '
          'in ${v.first.overs} overs.',
      mustAnswer: true,
      builder: (ctx) => _SheetButtons(
        primary: 'Start 2nd innings',
        onPrimary: () => Navigator.pop(ctx, true),
        note: v.headline,
        secondary: 'Undo last ball',
        onSecondary: () => Navigator.pop(ctx, false),
      ),
    );
    if (!mounted) return false;
    if (start == true) {
      _bowlerChosenAt = -1;
      await _run(ScoreActions.secondInnings());
    } else {
      await _undo();
    }
    return true;
  }

  Future<bool> _askAfterMatch(MatchView v) async {
    final m = widget.match;
    if (m.isNoResult) {
      widget.onFinished();
      return false;
    }
    final canSuperOver = v.isTied && m.config.superOverEnabled;
    final choice = await showAppSheet<String>(
      context,
      title: v.isTied ? 'Scores are level' : 'Match over',
      subtitle: v.isTied
          ? '${v.first.team.name} and ${v.second.team.name} '
              'both made ${v.first.runs}.'
          : m.result,
      mustAnswer: true,
      builder: (ctx) => _SheetButtons(
        primary: canSuperOver
            ? 'Play a super over'
            : v.isTied
                ? 'Finish as a tie'
                : 'See the scorecard',
        onPrimary: () =>
            Navigator.pop(ctx, canSuperOver ? 'super' : 'finish'),
        extra: canSuperOver ? 'Finish as a tie' : null,
        onExtra: () => Navigator.pop(ctx, 'finish'),
        secondary: 'Undo last ball',
        onSecondary: () => Navigator.pop(ctx, 'undo'),
      ),
    );
    if (!mounted) return false;
    switch (choice) {
      case 'super':
        _bowlerChosenAt = -1;
        await _run(ScoreActions.superOver());
        return true;
      case 'undo':
        await _undo();
        return true;
      default:
        if (v.isTied) await _run(ScoreActions.tied());
        if (mounted) widget.onFinished();
        return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Scoring
  // ---------------------------------------------------------------------------

  void _toggleExtra(_Extra e) => setState(() {
        if (_extras.remove(e)) return;
        switch (e) {
          case _Extra.wide:
            _extras.clear();
          case _Extra.noBall:
            _extras.remove(_Extra.wide);
          // Byes can come off a no-ball, but not off a wide or each other.
          case _Extra.bye:
            _extras.removeAll([_Extra.wide, _Extra.legBye]);
          case _Extra.legBye:
            _extras.removeAll([_Extra.wide, _Extra.bye]);
        }
        _extras.add(e);
      });

  bool get _isByes =>
      _extras.contains(_Extra.bye) || _extras.contains(_Extra.legBye);

  /// Runs [work] unless something is already happening, then checks what the
  /// match needs next.
  Future<void> _exclusive(Future<void> Function() work) async {
    if (_busy || _prompting) return;
    _busy = true;
    try {
      await work();
    } finally {
      _busy = false;
    }
    await _askForWhatIsMissing();
  }

  Ball? _delivery(int runs, {WicketResult? wicket, String? shotZone}) {
    final m = widget.match;
    final batter = m.currentBatsmanStrikeId;
    final bowler = m.currentBowlerId;
    if (batter == null || bowler == null) return null;
    return Ball(
      matchId: m.id,
      innings: m.currentInnings,
      overNumber: 0,
      ballNumber: 0,
      batsmanId: batter,
      bowlerId: bowler,
      baseRuns: runs,
      isWide: _extras.contains(_Extra.wide),
      isNoBall: _extras.contains(_Extra.noBall),
      // "Bye" then 0 means nobody ran, which is just a dot ball.
      isBye: runs > 0 && _extras.contains(_Extra.bye),
      isLegBye: runs > 0 && _extras.contains(_Extra.legBye),
      isHitBox: _hitBox,
      isWicket: wicket != null,
      wicketType: wicket?.type,
      outBatsmanId: wicket?.outId,
      caughtById:
          wicket?.type == WicketType.caught ? wicket?.fielderId : null,
      runOutById:
          wicket?.type == WicketType.runOut ? wicket?.fielderId : null,
      shotZone: shotZone,
    );
  }

  Future<void> _bowl(Ball? ball) async {
    if (ball == null) return;
    setState(() {
      _extras.clear();
      _hitBox = false;
    });
    HapticFeedback.lightImpact();
    await _run(ScoreActions.ball(ball));
  }

  Future<void> _score(int runs) => _exclusive(() async {
        String? zone;
        final offTheBat = !_isByes && !_extras.contains(_Extra.wide);
        if (runs > 0 &&
            offTheBat &&
            context.read<MatchProvider>().asksShotZone) {
          zone = await Navigator.of(context).push<String>(MaterialPageRoute(
            builder: (_) => GroundPreviewScreen(
                runs: runs, groundType: widget.match.config.groundType),
          ));
          if (!mounted) return;
        }
        await _bowl(_delivery(runs, shotZone: zone));
      });

  Future<void> _wicket() => _exclusive(() async {
        final result = await showWicketSheet(
          context,
          view: _view,
          isWide: _extras.contains(_Extra.wide),
          isNoBall: _extras.contains(_Extra.noBall),
          isByes: _isByes,
        );
        if (result == null || !mounted) return;
        _askWhoFaces = result.type == WicketType.runOut;
        await _bowl(_delivery(result.runs, wicket: result));
      });

  Future<void> _undo() async {
    _askWhoFaces = false;
    _bowlerChosenAt = -1;
    setState(_extras.clear);
    HapticFeedback.mediumImpact();
    await _run(ScoreActions.undo());
  }

  // ---------------------------------------------------------------------------
  // More
  // ---------------------------------------------------------------------------

  Future<void> _more() => _exclusive(() async {
        final v = _view;
        final m = widget.match;
        final settings = context.read<MatchProvider>();
        final used = v.current.team.id == m.team1.id
            ? m.team1PowerOversUsed
            : m.team2PowerOversUsed;
        final overStarted = v.thisOver.balls.isNotEmpty;
        final canPower = m.config.powerOverEnabled &&
            !overStarted &&
            (m.currentOverIsPowerOver || used.length < m.config.powerOverCount);

        final choice = await showAppSheet<String>(
          context,
          title: 'More',
          builder: (ctx) {
            Widget item(String key, String title, [String? note, Color? ink]) =>
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.gutter),
                  title: Text(title,
                      style: ink == null ? null : TextStyle(color: ink)),
                  subtitle: note == null ? null : Text(note),
                  onTap: () => Navigator.pop(ctx, key),
                );
            return ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 12),
              children: [
                item('5', '5 runs', 'All run, or overthrows'),
                item('7', '7 runs'),
                if (canPower)
                  item(
                      'power',
                      m.currentOverIsPowerOver
                          ? 'Cancel power over'
                          : 'Make this a power over',
                      'Runs count double. A wicket costs 5.'),
                if (m.config.hitBoxEnabled)
                  item('box', _hitBox ? 'Cancel hit box' : 'Hit box',
                      'For the next ball'),
                item('correct', 'Correct a ball'),
                item('swap', 'Swap batters', 'If the wrong one is facing'),
                item('retire', 'Retire a batter'),
                item('bowler', 'Change bowler', 'During an over, for an injury'),
                item('penalty', 'Penalty runs'),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.gutter),
                  title: const Text('Ask where each shot went'),
                  subtitle: const Text('Needed for the wagon wheel'),
                  value: settings.asksShotZone,
                  onChanged: (on) {
                    settings.setAsksShotZone(on);
                    Navigator.pop(ctx);
                  },
                ),
                item('abandon', 'Abandon match', null, AppColors.wicket),
              ],
            );
          },
        );
        if (choice == null || !mounted) return;
        switch (choice) {
          case '5' || '7':
            await _bowl(_delivery(int.parse(choice)));
          case 'power':
            await _run(ScoreActions.powerOver(!m.currentOverIsPowerOver));
          case 'box':
            setState(() => _hitBox = !_hitBox);
          case 'correct':
            final action = await pickBallToCorrect(context, v);
            if (action != null) await _run(action);
          case 'swap':
            final s = m.currentBatsmanStrikeId, n = m.currentBatsmanNonStrikeId;
            if (s != null && n != null) await _run(ScoreActions.crease(n, s));
          case 'retire':
            final who = await pickPlayer(
              context,
              title: 'Who is retiring?',
              subtitle: 'They can come back in later.',
              players: [?v.striker, ?v.nonStriker],
            );
            if (who is Player) await _run(ScoreActions.retire(who.id));
          case 'bowler':
            await _askBowler(v, replacing: true);
          case 'penalty':
            await _penalty(v);
          case 'abandon':
            await _abandon();
        }
      });

  Future<void> _penalty(MatchView v) async {
    final runs = await showAppSheet<int>(
      context,
      title: 'Penalty runs',
      subtitle: 'Changes the total only. It does not count as a ball.',
      builder: (ctx) => _SheetButtons(
        primary: 'Add 5 to ${v.current.team.name}',
        onPrimary: () => Navigator.pop(ctx, 5),
        secondary: 'Take 5 away',
        onSecondary: () => Navigator.pop(ctx, -5),
      ),
    );
    if (runs != null) await _run(ScoreActions.penalty(runs));
  }

  Future<void> _abandon() async {
    final sure = await confirm(
      context,
      title: 'Abandon this match?',
      message: 'It is saved with no result. In a tournament each team gets '
          'one point.',
      yes: 'Abandon match',
      no: 'Keep playing',
      destructive: true,
    );
    if (sure) await _run(ScoreActions.noResult('Match abandoned'));
  }

  // ---------------------------------------------------------------------------
  // Layout
  // ---------------------------------------------------------------------------

  /// What the next tap will mean, when it is not an ordinary ball.
  String? get _notice {
    final v = _view;
    if (_extras.contains(_Extra.wide)) {
      return 'Wide. Now tap the runs they ran, or 0.';
    }
    if (_extras.contains(_Extra.noBall)) {
      return _isByes
          ? 'No ball with byes. Now tap the runs they ran.'
          : 'No ball. Now tap the runs off the bat, or 0.';
    }
    if (_isByes) return '${_extras.first.label}. Now tap the runs they ran.';
    if (_hitBox) return 'Hit box on for this ball.';
    if (v.isFreeHit) return 'Free hit. Only a run out counts.';
    if (widget.match.currentOverIsPowerOver) {
      return 'Power over. Runs count double.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final v = _view;
    final last = v.lastOver;
    final dense = MediaQuery.sizeOf(context).height < 760;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.symmetric(
                horizontal: AppTheme.gutter, vertical: 2),
            children: [
              // Short phones keep the over in view instead of a second bowler.
              AtTheCrease(v, dense: dense),
              if (!dense) const SizedBox(height: 4),
              OverRow(
                v.thisOver,
                showBlanks: true,
                showTotal: false,
                onTap: (b) => _exclusive(() async {
                  final action = await editBallSheet(context, v, b);
                  if (action != null) await _run(action);
                }),
              ),
              const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Divider()),
              if (v.first.balls.isNotEmpty) ...[
                WinBar(v, compact: true),
              ],
              if (last != null)
                FactRow('Last over',
                    '${last.balls.map(ballLabel).join(' ')} = ${plural(last.runs, 'run')}'),
              if (v.current.balls.isNotEmpty)
                FactRow('Partnership', v.partnership),
            ],
          ),
        ),
        _pad(context),
      ],
    );
  }

  Widget _pad(BuildContext context) {
    // Keys give up height on short phones so the score stays in view.
    final tall =
        (MediaQuery.sizeOf(context).height * 0.078).clamp(48.0, 68.0);
    final short = math.max(44.0, tall * 0.7);
    final notice = _notice;

    Widget row(List<Widget> keys) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              for (final (i, k) in keys.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                k,
              ],
            ],
          ),
        );

    Widget run(int n) => _PadKey(
          '$n',
          height: tall,
          size: 24,
          look: n == 4
              ? _Look.tint
              : n == 6
                  ? _Look.solid
                  : _Look.plain,
          semantics: '$n ${n == 1 ? 'run' : 'runs'}',
          onTap: () => _score(n),
        );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTheme.gutter, 4, AppTheme.gutter, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (notice != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.primaryTint,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(notice,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary)),
                ),
              row([for (var n = 0; n <= 3; n++) run(n)]),
              row([
                run(4),
                run(6),
                _PadKey('Wicket',
                    flex: 2,
                    height: tall,
                    size: 18,
                    look: _Look.danger,
                    onTap: _wicket),
              ]),
              row([
                for (final e in _Extra.values)
                  _PadKey(e.label,
                      height: short,
                      look: _extras.contains(e) ? _Look.solid : _Look.plain,
                      selected: _extras.contains(e),
                      onTap: () => _toggleExtra(e)),
              ]),
              row([
                _PadKey('Undo',
                    icon: Icons.undo_rounded,
                    height: short,
                    size: 16,
                    look: _Look.quiet,
                    onTap: _view.current.balls.isEmpty
                        ? null
                        : () => _exclusive(_undo)),
                _PadKey('More',
                    height: short,
                    size: 16,
                    look: _Look.quiet,
                    onTap: _more),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

enum _Look { plain, tint, solid, danger, quiet }

class _PadKey extends StatelessWidget {
  const _PadKey(
    this.label, {
    required this.height,
    required this.look,
    required this.onTap,
    this.size = 14,
    this.flex = 1,
    this.icon,
    this.semantics,
    this.selected,
  });

  final String label;
  final double height;
  final double size;
  final int flex;
  final _Look look;
  final IconData? icon;
  final String? semantics;
  final bool? selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (Color fill, Color ink, Color? edge) = switch (look) {
      _Look.plain => (AppColors.card, AppColors.textPrimary, AppColors.outline),
      _Look.tint => (
          AppColors.primaryTint,
          AppColors.primary,
          AppColors.primaryBorder
        ),
      _Look.solid => (AppColors.primary, AppColors.onPrimary, null),
      _Look.danger => (AppColors.wicket, AppColors.onWicket, null),
      _Look.quiet => (AppColors.background, AppColors.textPrimary, null),
    };
    final colour = onTap == null ? AppColors.outline : ink;
    return Expanded(
      flex: flex,
      child: Semantics(
        button: true,
        selected: selected,
        label: semantics ?? label,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: fill,
          shape: RoundedRectangleBorder(
            borderRadius: AppTheme.buttonBorderRadius,
            side: edge == null ? BorderSide.none : BorderSide(color: edge),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: height,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: 20, color: colour),
                          const SizedBox(width: 8),
                        ],
                        Text(label,
                            style: TextStyle(
                                fontFamily: 'Roboto',
                                fontSize: size,
                                fontWeight: FontWeight.w600,
                                color: colour)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The button stack at the foot of a decision sheet.
class _SheetButtons extends StatelessWidget {
  const _SheetButtons({
    required this.primary,
    required this.onPrimary,
    required this.secondary,
    required this.onSecondary,
    this.extra,
    this.onExtra,
    this.note,
  });

  final String primary;
  final VoidCallback onPrimary;
  final String secondary;
  final VoidCallback onSecondary;
  final String? extra;
  final VoidCallback? onExtra;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppTheme.gutter, 0, AppTheme.gutter, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(note!, style: Theme.of(context).textTheme.titleMedium),
            ),
          FilledButton(onPressed: onPrimary, child: Text(primary)),
          if (extra != null) ...[
            const SizedBox(height: 8),
            OutlinedButton(onPressed: onExtra, child: Text(extra!)),
          ],
          const SizedBox(height: 4),
          TextButton(onPressed: onSecondary, child: Text(secondary)),
        ],
      ),
    );
  }
}
