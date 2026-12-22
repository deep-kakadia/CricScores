import 'package:flutter/material.dart';

/// All color constants used across the CricScores app.
class AppColors {
  AppColors._();

  // ---------------------------------------------------------------------------
  // Brand Colors
  // ---------------------------------------------------------------------------
  static const Color primary = Color(0xFF1B5E20);
  static const Color primaryLight = Color(0xFF2E7D32);
  static const Color primaryDark = Color(0xFF0D3B13);
  static const Color accent = Color(0xFFFFD600);
  static const Color accentLight = Color(0xFFFFE54C);
  static const Color accentDark = Color(0xFFC7A500);

  // ---------------------------------------------------------------------------
  // Dark Mode Palette
  // ---------------------------------------------------------------------------
  static const Color backgroundDark = Color(0xFF121212);
  static const Color surfaceDark = Color(0xFF1E1E1E);
  static const Color cardDark = Color(0xFF252525);
  static const Color cardDarkElevated = Color(0xFF2C2C2C);
  static const Color dividerDark = Color(0xFF333333);
  static const Color textPrimaryDark = Color(0xFFFFFFFF);
  static const Color textSecondaryDark = Color(0xFFB0B0B0);
  static const Color textTertiaryDark = Color(0xFF757575);

  // ---------------------------------------------------------------------------
  // Light Mode Palette
  // ---------------------------------------------------------------------------
  static const Color backgroundLight = Color(0xFFFAFAFA);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color cardLightElevated = Color(0xFFF5F5F5);
  static const Color dividerLight = Color(0xFFE0E0E0);
  static const Color textPrimaryLight = Color(0xFF212121);
  static const Color textSecondaryLight = Color(0xFF616161);
  static const Color textTertiaryLight = Color(0xFF9E9E9E);

  // ---------------------------------------------------------------------------
  // Cricket Event Colors
  // ---------------------------------------------------------------------------
  static const Color four = Color(0xFF2196F3);
  static const Color six = Color(0xFF9C27B0);
  static const Color wicket = Color(0xFFF44336);
  static const Color extra = Color(0xFFFFC107);
  static const Color dotBall = Color(0xFF757575);
  static const Color single = Color(0xFFFFFFFF);
  static const Color singleDark = Color(0xFF212121);
  static const Color two = Color(0xFF4CAF50);
  static const Color three = Color(0xFF00BCD4);
  static const Color powerOver = Color(0xFFFF9800);
  static const Color hitBox = Color(0xFF7B1FA2);

  // ---------------------------------------------------------------------------
  // Status / Semantic Colors
  // ---------------------------------------------------------------------------
  static const Color success = Color(0xFF4CAF50);
  static const Color warning = Color(0xFFFFC107);
  static const Color error = Color(0xFFF44336);
  static const Color info = Color(0xFF2196F3);

  // ---------------------------------------------------------------------------
  // Team Colors (defaults for team 1 / team 2)
  // ---------------------------------------------------------------------------
  static const Color team1Default = Color(0xFF1B5E20);
  static const Color team2Default = Color(0xFF1565C0);

  // ---------------------------------------------------------------------------
  // Ball-by-ball timeline indicator colors
  // ---------------------------------------------------------------------------
  static Color ballColor(int runs, {bool isWicket = false, bool isExtra = false}) {
    if (isWicket) return wicket;
    if (isExtra) return extra;
    switch (runs) {
      case 0:
        return dotBall;
      case 1:
        return single;
      case 2:
        return two;
      case 3:
        return three;
      case 4:
        return four;
      case 6:
        return six;
      default:
        return single;
    }
  }
}
