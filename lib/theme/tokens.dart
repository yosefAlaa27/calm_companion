import 'package:flutter/material.dart';

/// Unified Design Tokens for Mizan 360.
/// All body text pairs maintain >= 4.5:1 WCAG contrast on their respective surfaces.
class MizanTokens {
  // Spacing scale
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 14;
  static const double spaceLg = 18;
  static const double spaceXl = 24;

  // Radii scale
  static const double radiusSm = 10;
  static const double radiusMd = 14;
  static const double radiusLg = 18;
  static const double radiusXl = 24;

  // Brand / Semantic vibrant non-neon colors
  static const Color primary = Color(0xFF5B4BDB);
  static const Color primaryDark = Color(0xFF8C82F0);
  static const Color secondary = Color(0xFF1E8E5A);
  static const Color secondaryDark = Color(0xFF4DC48B);
  static const Color warning = Color(0xFFD48806);
  static const Color danger = Color(0xFFD94F30);
  static const Color info = Color(0xFF0E8A9D);

  // Light surfaces & high-contrast text (>= 4.5:1)
  static const Color bgLight = Color(0xFFF7F8FA);
  static const Color surfaceLight = Color(0xFFEFF1F5);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color borderLight = Color(0xFFE5E8ED);
  static const Color textPrimaryLight = Color(0xFF1B2126); // ~15:1 on white
  static const Color textSecondaryLight = Color(0xFF47535E); // ~7.6:1 on white

  // Dark surfaces & high-contrast text (>= 4.5:1)
  static const Color bgDark = Color(0xFF0F131A);
  static const Color surfaceDark = Color(0xFF161C26);
  static const Color cardDark = Color(0xFF1B2330);
  static const Color borderDark = Color(0xFF283446);
  static const Color textPrimaryDark = Color(0xFFEFF3F8); // ~13.8:1 on cardDark
  static const Color textSecondaryDark = Color(0xFFAEC0D4); // ~7.5:1 on cardDark
}
