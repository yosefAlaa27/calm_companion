import 'package:flutter/material.dart';

/// Mizan 360 Harmonized Palette.
/// - Light Mode: Clean, airy StayFree surfaces (#FFFFFF, #F8F9FB, soft lavender/sage/clay).
/// - Dark Mode: Serene dusk/night-sky palette (deep calm navy-slate #10141C / #171E29).
class MizanColors {
  // --- Light Palette ---
  static const Color lightBg = Color(0xFFF7F8FA);
  static const Color lightSurface = Color(0xFFEFF1F5);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color borderLight = Color(0xFFE5E8ED);

  // Accents Light (Vivid & Saturated, Non-Neon)
  static const Color primaryLavender = Color(0xFF5B4BDB);
  static const Color lavenderLight = Color(0xFFEAE7FB);
  static const Color oliveSagePrimary = Color(0xFF1E8E5A);
  static const Color oliveSageLight = Color(0xFFDDF3E8);
  static const Color clayTerracotta = Color(0xFFD94F30);
  static const Color clayLight = Color(0xFFFCE8E3);
  static const Color starGold = Color(0xFFD48806);

  // Text Light
  static const Color textPrimaryLight = Color(0xFF1B2126);
  static const Color textSecondaryLight = Color(0xFF55626E);
  static const Color textMutedLight = Color(0xFF8895A2);

  // --- Dark Palette (Serene Dusk & Night Sky) ---
  static const Color darkBg = Color(0xFF0F131A);
  static const Color darkSurface = Color(0xFF161C26);
  static const Color cardDark = Color(0xFF1B2330);
  static const Color borderDark = Color(0xFF283446);

  // Accents Dark (Rich & Readable)
  static const Color primaryLavenderDark = Color(0xFF8C82F0);
  static const Color oliveSageDark = Color(0xFF4DC48B);
  static const Color clayTerracottaDark = Color(0xFFEB7357);
  static const Color starGoldDark = Color(0xFFF0B43A);

  // Text Dark
  static const Color textPrimaryDark = Color(0xFFEFF3F8);
  static const Color textSecondaryDark = Color(0xFFA4B3C4);
  static const Color textMutedDark = Color(0xFF6E7E91);

  // Web Desktop Backdrop
  static const Color webOuterBackdropLight = Color(0xFFE5E8EE);
  static const Color webOuterBackdropDark = Color(0xFF090C10);

  // Alarm & Mission Vibrant Accents (Dark + Light contrast-safe variants)
  static const Color alarmBgPureDark = Color(0xFF090B10);
  static const Color alarmCyanAccent = Color(0xFF06B6D4);
  static const Color alarmCyanLight = Color(0xFF0E7490);
  static const Color alarmTealAccent = Color(0xFF2DD4BF);
  static const Color alarmTealLight = Color(0xFF0F766E);
  static const Color alarmAmberAccent = Color(0xFFFBBF24);
  static const Color alarmAmberLight = Color(0xFFB45309);
  static const Color alarmIndigoAccent = Color(0xFF818CF8);
  static const Color alarmIndigoLight = Color(0xFF4338CA);
  static const Color alarmMathBoxFill = Color(0xFF102033);
  static const Color alarmMathBoxBorder = Color(0xFF3B82F6);
  static const Color alarmKeypadButton = Color(0xFF2E323A);
  static const Color alarmKeypadBackspace = Color(0xFF424752);
  static const Color alarmSubmitAccent = Color(0xFF0EA5E9);
  static const Color alarmErrorSoft = Color(0xFFF87171);

  // Compatibility Aliases
  static const Color desertSandBg = lightBg;
  static const Color desertSandSurface = lightSurface;
  static const Color desertNightBg = darkBg;
  static const Color desertNightSurface = darkSurface;
  static const Color oliveSageDarkPrimary = oliveSageDark;
  static const Color textStonePrimaryLight = textPrimaryLight;
  static const Color textStoneSecondaryLight = textSecondaryLight;
  static const Color textStoneMutedLight = textMutedLight;
  static const Color textStonePrimaryDark = textPrimaryDark;
  static const Color textStoneSecondaryDark = textSecondaryDark;
  static const Color textStoneMutedDark = textMutedDark;

  // Habit Custom Colors Palette
  static const List<Color> habitColorPalette = [
    Color(0xFF1E8E5A), // Emerald Green
    Color(0xFF5B4BDB), // Royal Violet
    Color(0xFFD94F30), // Terracotta Flame
    Color(0xFF0E8A9D), // Deep Turquoise
    Color(0xFFD48806), // Rich Saffron Gold
    Color(0xFFC92A6D), // Ruby Rose
    Color(0xFF1A6ED8), // Cobalt Blue
  ];

  // 16-Color Vivid & Saturated Palette (High Contrast, Non-Neon)
  static const List<Color> habitPalette16 = [
    Color(0xFF5B4BDB), // 1. Royal Violet
    Color(0xFF1E8E5A), // 2. Emerald Green
    Color(0xFFD94F30), // 3. Terracotta Flame
    Color(0xFF0E8A9D), // 4. Deep Turquoise
    Color(0xFFD48806), // 5. Rich Saffron Gold
    Color(0xFFC92A6D), // 6. Ruby Rose
    Color(0xFF1A6ED8), // 7. Cobalt Blue
    Color(0xFF3F51B5), // 8. Deep Indigo
    Color(0xFF0B6E4F), // 9. Forest Jade
    Color(0xFFE04848), // 10. Warm Crimson
    Color(0xFF00796B), // 11. Persian Teal
    Color(0xFF8E24AA), // 12. Imperial Plum
    Color(0xFF2E7D32), // 13. Olive Emerald
    Color(0xFFB85D00), // 14. Burnt Amber
    Color(0xFF283593), // 15. Midnight Sapphire
    Color(0xFFAD1457), // 16. Deep Magenta
  ];
}
