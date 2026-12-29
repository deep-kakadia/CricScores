import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Builds the light and dark themes from [AppColors].
class AppTheme {
  AppTheme._();

  static const double cardRadius = 14;
  static const double chipRadius = 10;
  static const double buttonRadius = 10;
  static const double inputRadius = 10;
  static const double bottomSheetRadius = 20;

  /// Space between the content and the screen edge, on every screen.
  static const double gutter = 20;

  static final BorderRadius cardBorderRadius = BorderRadius.circular(cardRadius);
  static final BorderRadius chipBorderRadius = BorderRadius.circular(chipRadius);
  static final BorderRadius buttonBorderRadius =
      BorderRadius.circular(buttonRadius);

  static final ThemeData lightTheme = _build(false);
  static final ThemeData darkTheme = _build(true);

  static ThemeData _build(bool dark) {
    final was = AppColors.isDark;
    AppColors.isDark = dark;
    try {
      return _theme(dark ? Brightness.dark : Brightness.light);
    } finally {
      AppColors.isDark = was;
    }
  }

  static ThemeData _theme(Brightness brightness) {
    final primary = AppColors.primary;
    final onPrimary = AppColors.onPrimary;
    final surface = AppColors.card;
    final background = AppColors.background;
    final ink = AppColors.textPrimary;
    final muted = AppColors.textSecondary;
    final line = AppColors.divider;
    final outline = AppColors.outline;
    final text = _text(ink, muted);
    final shape = RoundedRectangleBorder(borderRadius: buttonBorderRadius);
    const buttonText = TextStyle(
        fontFamily: 'Roboto', fontSize: 16, fontWeight: FontWeight.w600);
    const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 14);

    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(inputRadius),
          borderSide: BorderSide(color: c, width: w),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'Roboto',
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: primary,
        onPrimary: onPrimary,
        primaryContainer: AppColors.primaryTint,
        onPrimaryContainer: primary,
        secondary: primary,
        onSecondary: onPrimary,
        secondaryContainer: AppColors.primaryTint,
        onSecondaryContainer: primary,
        surface: surface,
        onSurface: ink,
        onSurfaceVariant: muted,
        surfaceContainerHighest: background,
        surfaceTint: Colors.transparent,
        outline: outline,
        outlineVariant: line,
        error: AppColors.wicket,
        onError: AppColors.onWicket,
      ),
      scaffoldBackgroundColor: background,
      cardColor: surface,
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.header,
        foregroundColor: AppColors.onHeader,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 4,
        iconTheme: const IconThemeData(color: AppColors.onHeader),
        actionsIconTheme: const IconThemeData(color: AppColors.onHeader),
        titleTextStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: AppColors.onHeader,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 6),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: cardBorderRadius,
          side: BorderSide(color: line),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          elevation: 0,
          padding: buttonPadding,
          minimumSize: const Size(0, 48),
          shape: shape,
          textStyle: buttonText,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          padding: buttonPadding,
          minimumSize: const Size(0, 48),
          shape: shape,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          backgroundColor: surface,
          side: BorderSide(color: outline),
          padding: buttonPadding,
          minimumSize: const Size(0, 48),
          shape: shape,
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: shape,
          textStyle: buttonText.copyWith(fontSize: 15),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        elevation: 1,
        highlightElevation: 2,
        shape: shape,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: border(outline),
        enabledBorder: border(outline),
        focusedBorder: border(primary, 2),
        errorBorder: border(AppColors.wicket),
        focusedErrorBorder: border(AppColors.wicket, 2),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        hintStyle: text.bodyLarge?.copyWith(color: muted),
        labelStyle: text.bodyLarge?.copyWith(color: muted),
        prefixIconColor: muted,
        suffixIconColor: muted,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: AppColors.primaryTint,
        disabledColor: background,
        checkmarkColor: primary,
        labelStyle: text.labelLarge?.copyWith(color: ink),
        secondaryLabelStyle: text.labelLarge?.copyWith(color: primary),
        shape: RoundedRectangleBorder(borderRadius: chipBorderRadius),
        side: BorderSide(color: outline),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(shape),
          side: WidgetStatePropertyAll(BorderSide(color: outline)),
          textStyle: WidgetStatePropertyAll(buttonText.copyWith(fontSize: 14)),
          backgroundColor: WidgetStateProperty.resolveWith((s) =>
              s.contains(WidgetState.selected)
                  ? AppColors.primaryTintFor(brightness)
                  : surface),
          foregroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? primary : ink),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(bottomSheetRadius)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(bottomSheetRadius)),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyLarge,
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      listTileTheme: ListTileThemeData(
        iconColor: primary,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        titleTextStyle: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
        subtitleTextStyle: text.bodyMedium?.copyWith(color: muted),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: primary,
        unselectedLabelColor: muted,
        indicatorColor: primary,
        dividerColor: line,
        indicatorSize: TabBarIndicatorSize.label,
        labelPadding: const EdgeInsets.symmetric(horizontal: 12),
        labelStyle: buttonText.copyWith(fontSize: 15),
        unselectedLabelStyle:
            buttonText.copyWith(fontSize: 15, fontWeight: FontWeight.w500),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.header,
        contentTextStyle: const TextStyle(
            fontFamily: 'Roboto', fontSize: 15, color: AppColors.onHeader),
        shape: shape,
        behavior: SnackBarBehavior.floating,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
      iconTheme: IconThemeData(color: muted, size: 24),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? onPrimary : muted),
        trackColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? primary : background),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? primary : outline),
      ),
    );
  }

  static TextTheme _text(Color ink, Color muted) {
    TextStyle s(double size, FontWeight w, [Color? c, double? height]) =>
        TextStyle(
          fontFamily: 'Roboto',
          fontSize: size,
          fontWeight: w,
          color: c ?? ink,
          height: height,
          letterSpacing: 0,
        );
    return TextTheme(
      displayLarge: s(52, FontWeight.w700, null, 1.1),
      displayMedium: s(44, FontWeight.w700, null, 1.1),
      displaySmall: s(36, FontWeight.w700, null, 1.15),
      headlineLarge: s(28, FontWeight.w700),
      headlineMedium: s(26, FontWeight.w700),
      headlineSmall: s(23, FontWeight.w700),
      titleLarge: s(20, FontWeight.w600),
      titleMedium: s(17, FontWeight.w600),
      titleSmall: s(15, FontWeight.w600),
      bodyLarge: s(16, FontWeight.w400),
      bodyMedium: s(15, FontWeight.w400),
      bodySmall: s(14, FontWeight.w400, muted),
      labelLarge: s(14, FontWeight.w500),
      labelMedium: s(13, FontWeight.w500, muted),
      labelSmall: s(12, FontWeight.w500, muted),
    );
  }
}
