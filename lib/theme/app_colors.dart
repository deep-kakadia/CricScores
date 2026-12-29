import 'package:flutter/material.dart';

/// Every colour in the app.
///
/// One dark blue scoreboard, one blue for things you can tap, and red for
/// wickets. Everything else is neutral, so the score is what stands out.
///
/// The plain names follow the current theme ([isDark] is set by the app before
/// anything is drawn). The `...Light` / `...Dark` names are fixed values, for
/// building the two themes.
class AppColors {
  AppColors._();

  static bool isDark = false;
  static Color _pick(int light, int dark) => Color(isDark ? dark : light);

  // -- Scoreboard ------------------------------------------------------------
  static Color get header => _pick(0xFF12305A, 0xFF15263F);
  static Color get headerChip => _pick(0xFF1D4175, 0xFF20385A);
  static const Color onHeader = Color(0xFFFFFFFF);
  static const Color onHeaderMuted = Color(0xFFB9CBE4);

  // -- Actions ---------------------------------------------------------------
  static const Color primaryOnLight = Color(0xFF1A5BB8);
  static const Color primaryOnDark = Color(0xFF6BA3F5);
  static Color get primary => isDark ? primaryOnDark : primaryOnLight;

  /// Text or icons on a [primary] fill.
  static Color get onPrimary => _pick(0xFFFFFFFF, 0xFF0B1626);
  static Color get primaryTint => _pick(0xFFE6EEFA, 0xFF1C304E);
  static Color primaryTintFor(Brightness b) =>
      Color(b == Brightness.dark ? 0xFF1C304E : 0xFFE6EEFA);
  static Color get primaryBorder => _pick(0xFF9DBBE6, 0xFF3A5A88);
  static Color get primaryLight => primary;
  static Color get primaryDark => header;

  /// Highlight. Kept as a name so older screens stay in the same palette.
  static Color get accent => primary;
  static Color get accentLight => primaryTint;
  static Color get accentDark => primary;

  // -- Cricket events --------------------------------------------------------
  static const Color wicketOnLight = Color(0xFFB8291B);
  static const Color wicketOnDark = Color(0xFFF2705F);
  static Color get wicket => isDark ? wicketOnDark : wicketOnLight;
  static Color get onWicket => _pick(0xFFFFFFFF, 0xFF2A0C07);
  static Color get wicketTint => _pick(0xFFFBEAE8, 0xFF3A1F1C);

  static Color get four => _pick(0xFF4A86D8, 0xFF6BA3F5);
  static Color get six => _pick(0xFF12305A, 0xFFC4DAFA);
  static Color get extra => _pick(0xFF8A5A00, 0xFFE0AE55);
  static Color get dotBall => _pick(0xFF7A858D, 0xFF8C98A1);
  static Color get single => _pick(0xFF7A858D, 0xFF8C98A1);
  static Color get singleDark => textPrimary;
  static Color get two => _pick(0xFF566068, 0xFFA3AEB4);
  static Color get three => _pick(0xFF566068, 0xFFA3AEB4);
  static Color get powerOver => extra;
  static Color get hitBox => primary;

  // -- Status ----------------------------------------------------------------
  static Color get success => _pick(0xFF1E7449, 0xFF58C08C);
  static Color get warning => _pick(0xFF8A5A00, 0xFFE0AE55);
  static Color get error => wicket;
  static Color get info => primary;

  // -- Surfaces and text, following the theme --------------------------------
  static Color get background => isDark ? backgroundDark : backgroundLight;
  static Color get card => isDark ? cardDark : cardLight;
  static Color get divider => isDark ? dividerDark : dividerLight;
  static Color get outline => _pick(0xFFC5CCD0, 0xFF46525C);
  static Color get textPrimary => isDark ? textPrimaryDark : textPrimaryLight;
  static Color get textSecondary =>
      isDark ? textSecondaryDark : textSecondaryLight;

  static const Color backgroundLight = Color(0xFFF4F6F7);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color cardLightElevated = Color(0xFFF4F6F7);
  static const Color dividerLight = Color(0xFFE1E5E7);
  static const Color textPrimaryLight = Color(0xFF14181B);
  static const Color textSecondaryLight = Color(0xFF566068);
  static const Color textTertiaryLight = Color(0xFF636E76);

  static const Color backgroundDark = Color(0xFF0F1419);
  static const Color surfaceDark = Color(0xFF1A2129);
  static const Color cardDark = Color(0xFF1A2129);
  static const Color cardDarkElevated = Color(0xFF242D37);
  static const Color dividerDark = Color(0xFF2C3640);
  static const Color textPrimaryDark = Color(0xFFF1F4F5);
  static const Color textSecondaryDark = Color(0xFFA9B4BB);
  static const Color textTertiaryDark = Color(0xFF97A3AB);

  // -- Charts: two teams told apart by lightness as well as hue --------------
  static Color get team1Default => _pick(0xFF1A5BB8, 0xFF6BA3F5);
  static Color get team2Default => _pick(0xFFD98324, 0xFFF0B56B);

  /// Colour for a number of runs in charts and lists.
  static Color ballColor(int runs, {bool isWicket = false, bool isExtra = false}) {
    if (isWicket) return wicket;
    if (isExtra) return extra;
    return switch (runs) { 4 => four, 6 => six, 0 => dotBall, _ => two };
  }
}
