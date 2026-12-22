import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/ball.dart';
import '../../models/match.dart';
import '../../providers/live_provider.dart';
import '../../theme/app_colors.dart';
import '../../utils/join_key.dart';
import '../../widgets/animated_score.dart';
import '../../widgets/celebration_overlay.dart';
import '../scorecard/scorecard_screen.dart';

/// Watches someone else's match.
///
/// The match itself is rendered by [ScorecardScreen] — the same screen used
/// after a match finishes, with its Live / Scorecard / Squads / Overs / Graphs
/// / Highlights tabs. Re-using it means a viewer gets the full experience
/// rather than a cut-down "remote" view, and anything added to the scorecard
/// shows up here for free.
class LiveViewerScreen extends StatefulWidget {
  const LiveViewerScreen({super.key});

  @override
  State<LiveViewerScreen> createState() => _LiveViewerScreenState();
}

class _LiveViewerScreenState extends State<LiveViewerScreen> {
  StreamSubscription<Ball>? _ballSub;
  CelebrationType? _celebration;

  @override
  void initState() {
    super.initState();
    _ballSub = context.read<LiveProvider>().ballEvents.listen(_onBall);
  }

  void _onBall(Ball ball) {
    if (!mounted) return;
    // Mirrors what the scorer sees on their own device, so both ends react to
    // a boundary or a wicket at the same moment.
    CelebrationType? type;
    if (ball.isWicket) {
      type = CelebrationType.wicket;
    } else if (ball.baseRuns == 6) {
      type = CelebrationType.six;
    } else if (ball.baseRuns == 4) {
      type = CelebrationType.four;
    }
    if (type != null) setState(() => _celebration = type);
  }

  @override
  void dispose() {
    _ballSub?.cancel();
    super.dispose();
  }

  Future<void> _leave() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Stop watching?'),
        content: const Text(
          'You can join again any time with the same key.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep watching'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await context.read<LiveProvider>().stopWatching();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveProvider>();
    final match = live.viewerMatch;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Stack(
        children: [
          if (match == null)
            const _WaitingForScorer()
          else
            // Keyed on the ball count so the scorecard rebuilds its derived
            // state when a new delivery lands.
            ScorecardScreen(
              key: ValueKey(
                '${match.id}-${match.innings1Balls.length}-${match.innings2Balls.length}',
              ),
              match: match,
            ),

          // Connection badge and animated score, pinned above the scorecard so
          // they stay visible whichever tab the viewer is on.
          Positioned(
            top: MediaQuery.of(context).padding.top + 4,
            left: 0,
            right: 0,
            child: Column(
              children: [
                _LiveBadge(connection: live.connection),
                if (match != null) ...[
                  const SizedBox(height: 6),
                  _FloatingScore(match: match),
                ],
              ],
            ),
          ),

          if (_celebration != null)
            CelebrationOverlay(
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

class _WaitingForScorer extends StatelessWidget {
  const _WaitingForScorer();

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Live match')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 24),
              Text(
                live.statusMessage ?? 'Connecting...',
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Waiting for the scorer to send the first update.',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.connection});
  final LiveConnection connection;

  @override
  Widget build(BuildContext context) {
    final (label, colour, icon) = switch (connection) {
      LiveConnection.live => ('LIVE', AppColors.wicket, Icons.circle),
      LiveConnection.connecting => ('CONNECTING', AppColors.warning, Icons.sync),
      LiveConnection.retrying =>
        ('RECONNECTING', AppColors.warning, Icons.sync_problem),
      LiveConnection.offline => ('OFFLINE', AppColors.dotBall, Icons.cloud_off),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: colour,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}

/// Small reusable card showing a match's join key, for the scorer to read out.
class ShareKeyCard extends StatelessWidget {
  const ShareKeyCard({
    super.key,
    required this.joinKey,
    this.viewerCount = 0,
    this.onStop,
  });

  final String joinKey;
  final int viewerCount;
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text('Match key', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SelectableText(
              JoinKey.format(joinKey),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 3,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              viewerCount == 1 ? '1 person watching' : '$viewerCount watching',
              style: theme.textTheme.bodySmall,
            ),
            if (onStop != null) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: onStop,
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text('Stop sharing'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}


/// Compact live score that stays on screen across all scorecard tabs.
class _FloatingScore extends StatelessWidget {
  const _FloatingScore({required this.match});
  final CricketMatch match;

  @override
  Widget build(BuildContext context) {
    final innings = match.currentInnings;
    final runs = innings == 1 ? match.innings1Runs : match.innings2Runs;
    final wickets =
        innings == 1 ? match.innings1Wickets : match.innings2Wickets;
    final balls = innings == 1 ? match.innings1Overs : match.innings2Overs;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: AnimatedScoreLine(
        compact: true,
        // Never show a negative total: a power-over wicket penalty can take the
        // stored score below zero, which is kept exact for undo but is not a
        // real cricket score.
        runs: runs < 0 ? 0 : runs,
        wickets: wickets,
        oversText: '${balls ~/ 6}.${balls % 6}',
      ),
    );
  }
}
