import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../engines/score_actions.dart';
import '../../models/ball.dart';
import '../../models/match.dart';
import '../../providers/auth_provider.dart';
import '../../providers/lan_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/match_view.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/celebration_overlay.dart';
import '../../widgets/match_widgets.dart';
import '../live/live_viewer_screen.dart' show LiveTag;
import '../scorecard/scorecard_screen.dart';
import '../scoring/scoring_panel.dart';

/// Finds a match shared on the same Wi-Fi, watches it, and takes over scoring
/// if the other phone hands it across.
class JoinLiveScreen extends StatefulWidget {
  const JoinLiveScreen({super.key});

  @override
  State<JoinLiveScreen> createState() => _JoinLiveScreenState();
}

class _JoinLiveScreenState extends State<JoinLiveScreen> {
  late final LanProvider _lan = context.read<LanProvider>();
  CelebrationType? _celebration;
  String? _lastBallId;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _lan.addListener(_onChange);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _lan.discoverMatches());
  }

  @override
  void dispose() {
    _lan.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    _celebrateNewBall();
    final notice = _lan.ephemeralNotice;
    if (notice != null) {
      _lan.clearEphemeralNotice();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(notice)));
      });
    }
    if (_lan.hasPendingIncomingTransfer && !_asking) {
      _asking = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _askToTakeOver());
    }
  }

  void _celebrateNewBall() {
    final match = _lan.viewerMatch;
    if (match == null) return;
    final balls = MatchView(match).current.balls;
    final Ball? last = balls.isEmpty ? null : balls.last;
    if (last?.id == _lastBallId) return;
    // Joining halfway through is not an event, only what happens after it.
    final first = _lastBallId == null;
    _lastBallId = last?.id ?? '';
    if (first || last == null) return;
    final event = CelebrationType.of(last);
    if (event != null) setState(() => _celebration = event);
  }

  Future<void> _askToTakeOver() async {
    if (!mounted) return;
    final yes = await confirm(
      context,
      title: 'Take over scoring?',
      message: 'The scorer wants to hand this match to you. You can give it '
          'back at any time.',
      yes: 'Take over',
      no: 'Not now',
    );
    _asking = false;
    yes ? _lan.acceptTransfer() : _lan.rejectTransfer();
  }

  Future<void> _leave() async {
    _lastBallId = null;
    await _lan.leaveMatch();
  }

  /// Sends a scoring action to the phone that owns the match and waits for the
  /// updated score to come back.
  Future<void> _send(ScoreAction action) async {
    final before = _lan.viewerMatch;
    final updated = Completer<void>();
    void check() {
      if (!identical(_lan.viewerMatch, before) && !updated.isCompleted) {
        updated.complete();
      }
    }

    _lan.addListener(check);
    try {
      if (!_lan.sendScoreAction(action)) throw const _NotSent();
      await updated.future.timeout(const Duration(seconds: 5));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('The other phone did not answer. Check the Wi-Fi '
                'and try again.')));
      }
    } finally {
      _lan.removeListener(check);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lan = context.watch<LanProvider>();
    final match = lan.viewerMatch;
    if (match == null) return _Finder(lan: lan);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Stack(
        children: [
          if (lan.role == LanRole.scorer)
            _RemoteScoring(match: match, onAction: _send, lan: lan)
          else
            ScorecardScreen(
              match: match,
              onClose: _leave,
              tag: match.isMatchComplete
                  ? null
                  : lan.isViewing
                      ? const LiveTag('LIVE')
                      : const LiveTag('Reconnecting', live: false),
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

class _NotSent implements Exception {
  const _NotSent();
}

class _RemoteScoring extends StatelessWidget {
  const _RemoteScoring(
      {required this.match, required this.onAction, required this.lan});
  final CricketMatch match;
  final Future<void> Function(ScoreAction) onAction;
  final LanProvider lan;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: AppTheme.gutter,
        title: const Text('You are scoring'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: lan.releaseControl,
            child: const Text('Hand back'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Scoreboard(view: MatchView(match)),
          Expanded(
            child: ScoringPanel(
              match: match,
              onAction: onAction,
              onFinished: lan.releaseControl,
              onLeave: lan.releaseControl,
            ),
          ),
        ],
      ),
    );
  }
}

/// Looks for matches on this Wi-Fi.
class _Finder extends StatelessWidget {
  const _Finder({required this.lan});
  final LanProvider lan;

  @override
  Widget build(BuildContext context) {
    final found = lan.discoveredServers;
    return Scaffold(
      appBar: AppBar(title: const Text('Match on this Wi-Fi')),
      body: lan.isScanning
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  EmptyNote('Looking for matches nearby',
                      'Both phones need the same Wi-Fi or hotspot.'),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(AppTheme.gutter),
              children: [
                if (found.isEmpty)
                  const EmptyNote('No matches found',
                      'Ask the scorer to tap Share, then "Share on this Wi-Fi".')
                else
                  Card(
                    child: Column(
                      children: [
                        for (final (i, ip) in found.indexed) ...[
                          if (i > 0) const Divider(),
                          ListTile(
                            title: Text(found.length == 1
                                ? 'Match nearby'
                                : 'Match ${i + 1}'),
                            subtitle: Text(ip),
                            trailing:
                                const Icon(Icons.chevron_right_rounded),
                            onTap: () => lan.joinMatch(ip,
                                name: context
                                    .read<AuthProvider>()
                                    .greetingName),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: lan.discoverMatches,
                  child: const Text('Look again'),
                ),
              ],
            ),
    );
  }
}
