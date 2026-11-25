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

  // Accents Light
  static const Color primaryLavender = Color(0xFF6F69AF);
  static const Color lavenderLight = Color(0xFFEDEBF7);
  static const Color oliveSagePrimary = Color(0xFF4C6653);
  static const Color oliveSageLight = Color(0xFFE1EAE3);
  static const Color clayTerracotta = Color(0xFFC36644);
  static const Color clayLight = Color(0xFFF7ECE7);
  static const Color starGold = Color(0xFFB5873E);

  // Text Light
  static const Color textPrimaryLight = Color(0xFF1B2126);
  static const Color textSecondaryLight = Color(0xFF55626E);
  static const Color textMutedLight = Color(0xFF8895A2);

  // --- Dark Palette (Serene Dusk & Night Sky) ---
  static const Color darkBg = Color(0xFF0F131A);
  static const Color darkSurface = Color(0xFF161C26);
  static const Color cardDark = Color(0xFF1B2330);
  static const Color borderDark = Color(0xFF283446);

  // Accents Dark
  static const Color primaryLavenderDark = Color(0xFFA19BD8);
  static const Color oliveSageDark = Color(0xFF82A68D);
  static const Color clayTerracottaDark = Color(0xFFDA7E5D);
  static const Color starGoldDark = Color(0xFFE3BD75);

  // Text Dark
  static const Color textPrimaryDark = Color(0xFFEFF3F8);
  static const Color textSecondaryDark = Color(0xFFA4B3C4);
  static const Color textMutedDark = Color(0xFF6E7E91);

  // Web Desktop Backdrop
  static const Color webOuterBackdropLight = Color(0xFFE5E8EE);
  static const Color webOuterBackdropDark = Color(0xFF090C10);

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
    Color(0xFF4C6653), // Deep Olive
    Color(0xFF6F69AF), // StayFree Lavender
    Color(0xFFC36644), // Clay Terracotta
    Color(0xFF3B7A84), // Twilight Teal
    Color(0xFFB5873E), // Desert Amber
    Color(0xFFA6586F), // Rose Stone
    Color(0xFF3A698A), // Navy Horizon
  ];

  // 16-Color Harmonious Palette for Mizan 360 Customization
  static const List<Color> habitPalette16 = [
    Color(0xFF6F69AF), // StayFree Lavender
    Color(0xFF4C6653), // Olive Sage
    Color(0xFFC36644), // Clay Terracotta
    Color(0xFF3B7A84), // Twilight Teal
    Color(0xFFB5873E), // Desert Amber
    Color(0xFFA6586F), // Rose Earth
    Color(0xFF3A698A), // Calm Azure
    Color(0xFF4A5899), // Dusk Indigo
    Color(0xFF2E5B44), // Forest Pine
    Color(0xFFD46857), // Coral Blossom
    Color(0xFF5A677B), // Muted Slate
    Color(0xFF7E4E7C), // Royal Plum
    Color(0xFF2F7E64), // Emerald Palm
    Color(0xFF9E7B35), // Warm Ochre
    Color(0xFF444C57), // Charcoal Stone
    Color(0xFF8B5E83), // Dusty Mauve
  ];
}
