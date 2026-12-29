import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/match.dart';
import '../../providers/match_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/match_view.dart';
import 'normal_ground_painter.dart';
import 'turf_ground_painter.dart';

/// Asks where a scoring shot went. One tap on the ground answers it and closes
/// the screen with the zone's name; Skip closes it with null.
class GroundPreviewScreen extends StatelessWidget {
  const GroundPreviewScreen(
      {super.key, required this.runs, required this.groundType});

  final int runs;
  final GroundType groundType;

  bool get _round => groundType == GroundType.normal;

  void _tap(BuildContext context, Offset point, Size size) {
    if (_round) {
      final fromMiddle = (point - size.center(Offset.zero)).distance;
      if (fromMiddle > min(size.width, size.height) / 2 - 4) return;
    }
    Navigator.pop(
      context,
      _round
          ? NormalGroundPainter.zoneFromPoint(point, size)
          : TurfGroundPainter.zoneFromPoint(point, size),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(plural(runs, 'run', 'runs'))),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.gutter),
          child: Column(
            children: [
              Text('Where did the shot go?',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text('Tap the ground.',
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 16),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: _round ? 1 : 0.7,
                    child: LayoutBuilder(builder: (context, box) {
                      final size = box.biggest;
                      return GestureDetector(
                        onTapUp: (d) => _tap(context, d.localPosition, size),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(_round ? 999 : 12),
                          child: CustomPaint(
                            size: size,
                            painter: _round
                                ? NormalGroundPainter(tapPoint: null)
                                : TurfGroundPainter(tapPoint: null),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Skip'),
                ),
              ),
              TextButton(
                onPressed: () {
                  context.read<MatchProvider>().setAsksShotZone(false);
                  Navigator.pop(context);
                },
                child: const Text('Stop asking'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
