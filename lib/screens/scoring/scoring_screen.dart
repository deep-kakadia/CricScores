import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../engines/score_actions.dart';
import '../../models/ball.dart';
import '../../providers/lan_provider.dart';
import '../../providers/live_provider.dart';
import '../../providers/match_provider.dart';
import '../../utils/match_view.dart';
import '../../widgets/celebration_overlay.dart';
import '../../widgets/match_widgets.dart';
import '../scorecard/scorecard_screen.dart';
import 'scoring_panel.dart';
import 'share_sheet.dart';

/// Score a match ball by ball.
///
/// The buttons live in [ScoringPanel]. This screen applies what they produce
/// to the saved match and tells anyone watching.
class ScoringScreen extends StatefulWidget {
  const ScoringScreen({super.key});

  @override
  State<ScoringScreen> createState() => _ScoringScreenState();
}

class _ScoringScreenState extends State<ScoringScreen> {
  CelebrationType? _celebration;
  late final LanProvider _lan = context.read<LanProvider>();
  late final MatchProvider _matches = context.read<MatchProvider>();

  /// Actions run strictly one after another, whichever phone they came from.
  Future<void> _queue = Future.value();

  @override
  void initState() {
    super.initState();
    _lan.onRemoteScoreAction = _apply;
    _lan.addListener(_showNotice);
    _matches; // looked up now, because dispose is too late
  }

  @override
  void dispose() {
    _lan.removeListener(_showNotice);
    _lan.onRemoteScoreAction = null;
    // The home screen is underneath and still shows the score from before.
    Future.microtask(_matches.loadAllMatches);
    super.dispose();
  }

  void _showNotice() {
    final notice = _lan.ephemeralNotice;
    if (notice == null) return;
    _lan.clearEphemeralNotice();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(notice)));
    });
  }

  Future<void> _apply(ScoreAction action) {
    final run = _queue.then((_) => _applyNow(action));
    _queue = run.catchError((Object e) {
      debugPrint('Scoring action failed: $e');
    });
    return run;
  }

  Future<void> _applyNow(ScoreAction action) async {
    if (!mounted) return;
    final provider = context.read<MatchProvider>();
    final live = context.read<LiveProvider>();
    final before = {for (final b in provider.currentBalls) b.id};

    try {
      await ScoreActions.apply(provider, action);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('That could not be saved: $e')));
      }
      rethrow;
    }

    final match = provider.currentMatch;
    if (match == null) return;
    final after = {for (final b in provider.currentBalls) b.id};

    // Watchers get the ball exactly as recorded, with its over and runs.
    Ball? added;
    if (action['kind'] == 'ball' && after.length > before.length) {
      added = provider.currentBalls.last;
    }
    if (_lan.isHosting) {
      if (added != null) _lan.broadcastBall(added);
      _lan.broadcastUpdate(match);
    }
    if (live.isBroadcasting) {
      if (action['kind'] == 'undo' || action['kind'] == 'delete') {
        before.difference(after).forEach(live.broadcastBallRemoved);
      }
      added != null
          ? live.broadcastBall(match, added)
          : live.broadcastState(match);
    }

    if (added != null && mounted) {
      final event = CelebrationType.of(added);
      if (event != null) setState(() => _celebration = event);
      if (added.isWicket) HapticFeedback.heavyImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = context.watch<MatchProvider>().currentMatch;
    if (match == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Live scoring')),
        body: const Center(
          child: EmptyNote('No match open', 'Start or continue one from home.'),
        ),
      );
    }
    final lan = context.watch<LanProvider>();
    final live = context.watch<LiveProvider>();
    final sharing = live.isBroadcasting || lan.isHosting;

    return Scaffold(
      appBar: AppBar(
        title: Text(match.isSuperOver ? 'Super over' : 'Scoring'),
        actions: [
          IconButton(
            icon: const Icon(Icons.article_outlined),
            tooltip: 'Full scorecard',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => ScorecardScreen(match: match))),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: () => showShareSheet(context, match),
            icon: Icon(sharing
                ? Icons.sensors_rounded
                : Icons.podcasts_rounded),
            label: Text(sharing ? 'Sharing' : 'Share'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Scoreboard(view: MatchView(match)),
              Expanded(
                child: lan.isAdmin && lan.hasTransferredControl
                    ? _SomeoneElseScoring(
                        name: lan.activeScorerLabel,
                        onTakeBack: lan.takeBackControl,
                      )
                    : ScoringPanel(
                        match: match,
                        onAction: _apply,
                        onLeave: () => Navigator.of(context).maybePop(),
                        onFinished: () =>
                            Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                              builder: (_) => ScorecardScreen(match: match)),
                        ),
                      ),
              ),
            ],
          ),
          if (_celebration != null)
            CelebrationOverlay(
              key: ValueKey(_celebration),
              type: _celebration!,
              onComplete: () {
                if (mounted) setState(() => _celebration = null);
              },
            ),
        ],
      ),
    );
  }
}

class _SomeoneElseScoring extends StatelessWidget {
  const _SomeoneElseScoring({required this.name, required this.onTakeBack});
  final String? name;
  final VoidCallback onTakeBack;

  @override
  Widget build(BuildContext context) {
    final who = (name ?? '').trim().isEmpty ? 'Another phone' : name!;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          EmptyNote('$who is scoring',
              'The score here updates as they go. Keep this screen open.'),
          FilledButton(
              onPressed: onTakeBack, child: const Text('Take scoring back')),
        ],
      ),
    );
  }
}
