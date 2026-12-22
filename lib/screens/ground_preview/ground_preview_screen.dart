import 'dart:math';

import 'package:flutter/material.dart';

import '../../models/match.dart';
import '../../theme/app_colors.dart';
import 'normal_ground_painter.dart';
import 'shot_marker.dart';
import 'turf_ground_painter.dart';

/// Shows a visual cricket ground where the user taps to indicate where the
/// shot went. Returns the zone name (e.g. 'cover', 'midWicket') via
/// [Navigator.pop].
///
/// Usage:
/// ```dart
/// final zone = await Navigator.push<String>(
///   context,
///   MaterialPageRoute(
///     builder: (_) => GroundPreviewScreen(
///       runs: 4,
///       groundType: GroundType.normal,
///     ),
///   ),
/// );
/// ```
class GroundPreviewScreen extends StatefulWidget {
  /// The number of runs scored on this delivery.
  final int runs;

  /// Whether to show the circular or rectangular ground.
  final GroundType groundType;

  const GroundPreviewScreen({
    super.key,
    required this.runs,
    required this.groundType,
  });

  @override
  State<GroundPreviewScreen> createState() => _GroundPreviewScreenState();
}

class _GroundPreviewScreenState extends State<GroundPreviewScreen> {
  /// Where the user last tapped on the ground widget (local coords).
  Offset? _tapPoint;

  /// The detected zone name for the current tap point.
  String? _detectedZone;

  /// GlobalKey to get the ground widget's RenderBox for coordinate mapping.
  final _groundKey = GlobalKey();

  /// Size of the ground widget -- updated after first layout.
  Size _groundSize = Size.zero;

  // ---- Badge color for the run value ----
  Color get _runBadgeColor {
    switch (widget.runs) {
      case 4:
        return AppColors.four;
      case 6:
        return AppColors.six;
      case 0:
        return AppColors.dotBall;
      case 1:
        return Colors.white;
      case 2:
        return AppColors.two;
      case 3:
        return AppColors.three;
      default:
        return Colors.white;
    }
  }

  Color get _runBadgeTextColor {
    if (widget.runs == 1 || widget.runs > 6) return Colors.black;
    return Colors.white;
  }

  // ---- Pitch center in local coordinates (for trajectory line) ----
  Offset get _pitchCenter {
    if (widget.groundType == GroundType.turf) {
      // Pitch is at top of turf ground
      final margin = 6.0;
      final groundRect = Rect.fromLTRB(
        margin,
        margin,
        _groundSize.width - margin,
        _groundSize.height - margin,
      );
      final pitchHeight = groundRect.height * 0.22;
      final pitchTop = groundRect.top + groundRect.height * 0.04;
      return Offset(groundRect.center.dx, pitchTop + pitchHeight * 0.7);
    } else {
      return Offset(_groundSize.width / 2, _groundSize.height / 2);
    }
  }

  void _onTapGround(TapDownDetails details) {
    final box =
        _groundKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;

    final localPoint = box.globalToLocal(details.globalPosition);
    final size = box.size;

    if (widget.groundType == GroundType.normal) {
      final center = Offset(size.width / 2, size.height / 2);
      final radius = min(size.width, size.height) / 2 - 4;
      final dist = (localPoint - center).distance;
      if (dist > radius) return;
    }

    final zone = widget.groundType == GroundType.normal
        ? NormalGroundPainter.zoneFromPoint(localPoint, size)
        : TurfGroundPainter.zoneFromPoint(localPoint, size);

    // Auto-confirm on single tap — return zone immediately
    Navigator.pop(context, zone);
  }

  void _onPanUpdate(DragUpdateDetails details) {
    final box =
        _groundKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;

    final localPoint = box.globalToLocal(details.globalPosition);
    final size = box.size;

    if (widget.groundType == GroundType.normal) {
      final center = Offset(size.width / 2, size.height / 2);
      final radius = min(size.width, size.height) / 2 - 4;
      final dist = (localPoint - center).distance;
      if (dist > radius) return;
    }

    final zone = widget.groundType == GroundType.normal
        ? NormalGroundPainter.zoneFromPoint(localPoint, size)
        : TurfGroundPainter.zoneFromPoint(localPoint, size);

    setState(() {
      _tapPoint = localPoint;
      _groundSize = size;
      _detectedZone = zone;
    });
  }

  void _onPanEnd(DragEndDetails details) {
    // Auto-confirm on drag end — return last zone
    if (_detectedZone != null) {
      Navigator.pop(context, _detectedZone);
    }
  }

  void _confirm() {
    Navigator.pop(context, _detectedZone);
  }

  void _skip() {
    Navigator.pop(context, null);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppColors.backgroundDark : AppColors.backgroundLight,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            children: [
              // ---- Header ----
              _buildHeader(isDark),

              const SizedBox(height: 16),

              // ---- Ground ----
              Expanded(child: _buildGround(isDark)),

              const SizedBox(height: 12),

              // ---- Zone label (shows detected zone) ----
              if (_detectedZone != null) _buildZoneLabel(isDark),

              const SizedBox(height: 12),

              // ---- Bottom buttons ----
              _buildButtons(isDark),

              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    return Row(
      children: [
        // Back button
        GestureDetector(
          onTap: _skip,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isDark ? AppColors.cardDark : AppColors.cardLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.arrow_back_rounded,
              color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
              size: 20,
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Title
        Expanded(
          child: Text(
            'Where did the shot go?',
            style: TextStyle(
              color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        // Runs badge
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: _runBadgeColor,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: _runBadgeColor.withOpacity(0.4),
                blurRadius: 8,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Center(
            child: Text(
              '${widget.runs}',
              style: TextStyle(
                color: _runBadgeTextColor,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGround(bool isDark) {
    return Center(
      child: AspectRatio(
        aspectRatio: widget.groundType == GroundType.normal ? 1.0 : 0.7,
        child: GestureDetector(
          onTapDown: _onTapGround,
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          child: Container(
            key: _groundKey,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(
                widget.groundType == GroundType.normal ? 999 : 12,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                widget.groundType == GroundType.normal ? 999 : 12,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  // Keep _groundSize updated
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (_groundSize != size) {
                      _groundSize = size;
                    }
                  });

                  return Stack(
                    children: [
                      // Ground painter
                      CustomPaint(
                        size: size,
                        painter: widget.groundType == GroundType.normal
                            ? NormalGroundPainter(tapPoint: _tapPoint)
                            : TurfGroundPainter(tapPoint: _tapPoint),
                      ),

                      // Shot marker overlay
                      if (_tapPoint != null)
                        Positioned.fill(
                          child: ShotMarker(
                            position: _tapPoint!,
                            pitchCenter: _pitchCenter,
                            runs: widget.runs,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildZoneLabel(bool isDark) {
    final zoneDisplay = _formatZoneName(_detectedZone!);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: Container(
        key: ValueKey(_detectedZone),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: (isDark ? AppColors.cardDark : AppColors.cardLight)
              .withOpacity(0.9),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
          ),
        ),
        child: Text(
          zoneDisplay,
          style: TextStyle(
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildButtons(bool isDark) {
    return Row(
      children: [
        // Skip button
        Expanded(
          child: SizedBox(
            height: 50,
            child: OutlinedButton(
              onPressed: _skip,
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                  color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                'Skip',
                style: TextStyle(
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),

        const SizedBox(width: 12),

        // Confirm button
        Expanded(
          flex: 2,
          child: SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: _tapPoint != null ? _confirm : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                disabledBackgroundColor:
                    isDark ? AppColors.cardDark : AppColors.cardLightElevated,
                foregroundColor: Colors.white,
                disabledForegroundColor:
                    isDark ? AppColors.textTertiaryDark : AppColors.textTertiaryLight,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: _tapPoint != null ? 4 : 0,
              ),
              child: const Text(
                'Confirm',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Converts camelCase zone ids into readable labels.
  /// e.g. 'deepMidWicket' -> 'Deep Mid Wicket'
  String _formatZoneName(String zone) {
    final buf = StringBuffer();
    for (int i = 0; i < zone.length; i++) {
      final ch = zone[i];
      if (i == 0) {
        buf.write(ch.toUpperCase());
      } else if (ch == ch.toUpperCase() && ch != ch.toLowerCase()) {
        buf.write(' ');
        buf.write(ch);
      } else {
        buf.write(ch);
      }
    }
    return buf.toString();
  }
}
