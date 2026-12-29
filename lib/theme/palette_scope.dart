import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Redraws everything when light and dark are switched.
///
/// [AppColors] is read directly rather than through the theme, so widgets
/// would otherwise keep the old colours until something else rebuilt them.
class PaletteScope extends StatefulWidget {
  const PaletteScope({super.key, required this.child});
  final Widget child;

  @override
  State<PaletteScope> createState() => _PaletteScopeState();
}

class _PaletteScopeState extends State<PaletteScope> {
  bool _drawnDark = AppColors.isDark;

  @override
  void didUpdateWidget(covariant PaletteScope old) {
    super.didUpdateWidget(old);
    if (_drawnDark == AppColors.isDark) return;
    _drawnDark = AppColors.isDark;
    void redraw(Element e) {
      e.markNeedsBuild();
      e.visitChildren(redraw);
    }

    (context as Element).visitChildren(redraw);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
