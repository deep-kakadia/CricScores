import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/live_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/celebration_overlay.dart';
import '../../widgets/match_widgets.dart';
import '../scorecard/scorecard_screen.dart';

/// Watching someone else's match over the internet.
class LiveViewerScreen extends StatefulWidget {
  const LiveViewerScreen({super.key});

  @override
  State<LiveViewerScreen> createState() => _LiveViewerScreenState();
}

class _LiveViewerScreenState extends State<LiveViewerScreen> {
  StreamSubscription<void>? _balls;
  CelebrationType? _celebration;

  @override
  void initState() {
    super.initState();
    _balls = context.read<LiveProvider>().ballEvents.listen((ball) {
      final event = CelebrationType.of(ball);
      if (event != null && mounted) setState(() => _celebration = event);
    });
  }

  @override
  void dispose() {
    _balls?.cancel();
    super.dispose();
  }

  Future<void> _leave() async {
    final live = context.read<LiveProvider>();
    final ended =
        live.sharingEnded || (live.viewerMatch?.isMatchComplete ?? false);
    if (!ended) {
      final sure = await confirm(
        context,
        title: 'Stop watching?',
        message: 'You can join again with the same key.',
        yes: 'Stop watching',
        no: 'Keep watching',
      );
      if (!sure || !mounted) return;
    }
    final navigator = Navigator.of(context);
    await live.stopWatching();
    if (navigator.mounted) navigator.pop();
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
            Scaffold(
              appBar: AppBar(
                title: const Text('Live match'),
                leading: IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Stop watching',
                  onPressed: _leave,
                ),
              ),
              body: const Center(
                child: EmptyNote('Joined',
                    'The score appears as soon as the scorer sends it.'),
              ),
            )
          else
            ScorecardScreen(
              match: match,
              onClose: _leave,
              tag: match.isMatchComplete
                  ? null
                  : live.sharingEnded
                      ? const LiveTag('Ended', live: false)
                      : live.connection == LiveConnection.live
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

/// Red while updates are arriving, plain when they are not.
class LiveTag extends StatelessWidget {
  const LiveTag(this.label, {super.key, this.live = true});
  final String label;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: live ? AppColors.wicketOnLight : AppColors.headerChip,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label,
          style: const TextStyle(
              fontFamily: 'Roboto',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white)),
    );
  }
}
