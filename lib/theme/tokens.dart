import 'package:flutter/material.dart';

enum MizanPaletteId {
  mizan,
  blue,
  indigo,
  teal,
  orange,
  red,
  silverGray,
  brown;

  static MizanPaletteId fromKey(String? key) {
    for (final p in MizanPaletteId.values) {
      if (p.name == key) return p;
    }
    // Silently fall back to default if a removed/unknown palette was saved.
    return MizanPaletteId.mizan;
  }
}

class MizanPaletteColors {
  final Color primary;
  final Color accent;
  final Color bg;
  final Color surface;
  final Color card;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  const MizanPaletteColors({
    required this.primary,
    required this.accent,
    required this.bg,
    required this.surface,
    required this.card,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
  });
}

class MizanPalette {
  final MizanPaletteId id;
  final String nameAr;
  final String nameEn;
  final List<Color> iconGradient;
  final MizanPaletteColors light;
  final MizanPaletteColors dark;

  const MizanPalette({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.iconGradient,
    required this.light,
    required this.dark,
  });

  MizanPaletteColors colorsFor(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}

/// Unified Design Tokens for Mizan 360.
/// All body text pairs maintain >= 4.5:1 WCAG contrast on their respective surfaces.
class MizanTokens {
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 14;
  static const double spaceLg = 18;
  static const double spaceXl = 24;

  static const double radiusSm = 10;
  static const double radiusMd = 14;
  static const double radiusLg = 18;
  static const double radiusXl = 24;

  static const Color primary = Color(0xFF6200EA);
  static const Color primaryDark = Color(0xFFB388FF);
  static const Color secondary = Color(0xFF7C3AED);
  static const Color secondaryDark = Color(0xFFD0B3FF);
  static const Color warning = Color(0xFFD97706);
  static const Color danger = Color(0xFFD91E18);
  static const Color info = Color(0xFF155EEF);

  static const Color bgLight = Color(0xFFF6F2FF);
  static const Color surfaceLight = Color(0xFFEDE5FF);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color borderLight = Color(0xFFD5C4FF);
  static const Color textPrimaryLight = Color(0xFF1E1B2E);
  static const Color textSecondaryLight = Color(0xFF4C4568);

  static const Color bgDark = Color(0xFF100E18);
  static const Color surfaceDark = Color(0xFF181424);
  static const Color cardDark = Color(0xFF1E1A2E);
  static const Color borderDark = Color(0xFF312A4A);
  static const Color textPrimaryDark = Color(0xFFF3F0FA);
  static const Color textSecondaryDark = Color(0xFFD0B3FF);

  // Home Widget Theme Colors
  static const Color widgetBlackBg = Color(0xFF1C1C1E);
  static const Color widgetBlackPill = Color(0xFF2C2C2E);
  static const Color widgetDarkBlueBg = Color(0xFF0F1B33);
  static const Color widgetDarkBluePill = Color(0xFF1A2B4C);
  static const Color widgetLightBlueBg = Color(0xFFDCEBFF);
  static const Color widgetLightBluePill = Color(0xFFC2DAFA);
  static const Color widgetLightBlueText = Color(0xFF0F172A);
  static const Color widgetGreen = Color(0xFF22C55E);
  static const Color widgetWhite = Color(0xFFFFFFFF);

  // Today Week Strip Neutral Circle
  static const Color statusNeutralLight = Color(0xFFE2E8F0);
  static const Color statusNeutralDark = Color(0xFF334155);

  static const List<MizanPalette> palettes = [
    MizanPalette(
      id: MizanPaletteId.mizan,
      nameAr: 'بنفسجي',
      nameEn: 'Purple',
      iconGradient: [Color(0xFF3B0764), Color(0xFF6200EA), Color(0xFFB388FF)],
      light: MizanPaletteColors(
        primary: Color(0xFF6200EA),
        accent: Color(0xFF7C3AED),
        bg: Color(0xFFF6F2FF),
        surface: Color(0xFFEDE5FF),
        card: Color(0xFFFFFFFF),
        border: Color(0xFFD5C4FF),
        textPrimary: Color(0xFF1E1B2E),
        textSecondary: Color(0xFF4C4568),
        textMuted: Color(0xFF6D648C),
      ),
      dark: MizanPaletteColors(
        primary: Color(0xFFB388FF),
        accent: Color(0xFFD0B3FF),
        bg: Color(0xFF100E18),
        surface: Color(0xFF181424),
        card: Color(0xFF1E1A2E),
        border: Color(0xFF312A4A),
        textPrimary: Color(0xFFF3F0FA),
        textSecondary: Color(0xFFD0B3FF),
        textMuted: Color(0xFF9F92C7),
      ),
    ),
    MizanPalette(
      id: MizanPaletteId.blue,
      nameAr: 'أزرق',
      nameEn: 'Blue',
      iconGradient: [Color(0xFF1E3A8A), Color(0xFF155EEF), Color(0xFF53B1FD)],
      light: MizanPaletteColors(
        primary: Color(0xFF155EEF),
        accent: Color(0xFF2970FF),
        bg: Color(0xFFF3F7FF),
        surface: Color(0xFFDBEAFE),
        card: Color(0xFFFFFFFF),
        border: Color(0xFFBFDBFE),
        textPrimary: Color(0xFF0F172A),
        textSecondary: Color(0xFF334155),
        textMuted: Color(0xFF475569),
      ),
      dark: MizanPaletteColors(
        primary: Color(0xFF53B1FD),
        accent: Color(0xFF84CAFF),
        bg: Color(0xFF0B111E),
        surface: Color(0xFF131C30),
        card: Color(0xFF17233B),
        border: Color(0xFF25385E),
        textPrimary: Color(0xFFF1F5F9),
        textSecondary: Color(0xFFBFDBFE),
        textMuted: Color(0xFF93A8C8),
      ),
    ),
    MizanPalette(
      id: MizanPaletteId.indigo,
      nameAr: 'نيلي',
      nameEn: 'Indigo',
      iconGradient: [Color(0xFF312E81), Color(0xFF3B28CC), Color(0xFF8B93FF)],
      light: MizanPaletteColors(
        primary: Color(0xFF3B28CC),
        accent: Color(0xFF5B4BFF),
        bg: Color(0xFFF4F5FF),
        surface: Color(0xFFE0E7FF),
        card: Color(0xFFFFFFFF),
        border: Color(0xFFC7D2FE),
        textPrimary: Color(0xFF1E1B4B),
        textSecondary: Color(0xFF3730A3),
        textMuted: Color(0xFF534FB0),
      ),
      dark: MizanPaletteColors(
        primary: Color(0xFF8B93FF),
        accent: Color(0xFFB0B7FF),
        bg: Color(0xFF0D0E1D),
        surface: Color(0xFF151730),
        card: Color(0xFF1B1E3D),
        border: Color(0xFF2D3263),
        textPrimary: Color(0xFFEEF2FF),
        textSecondary: Color(0xFFC7D2FE),
        textMuted: Color(0xFF9BA5D9),
      ),
    ),
    MizanPalette(
      id: MizanPaletteId.teal,
      nameAr: 'تركواز',
      nameEn: 'Teal',
      iconGradient: [Color(0xFF115E59), Color(0xFF0D7A72), Color(0xFF2CE6D3)],
      light: MizanPaletteColors(
        primary: Color(0xFF0D7A72),
        accent: Color(0xFF00B8A9),
        bg: Color(0xFFF0FDFC),
        surface: Color(0xFFCCFBF1),
        card: Color(0xFFFFFFFF),
        border: Color(0xFF99F6E4),
        textPrimary: Color(0xFF0B2226),
        textSecondary: Color(0xFF1E4E52),
        textMuted: Color(0xFF3D7075),
      ),
      dark: MizanPaletteColors(
        primary: Color(0xFF2CE6D3),
        accent: Color(0xFF64FFDA),
        bg: Color(0xFF091416),
        surface: Color(0xFF102226),
        card: Color(0xFF152C30),
        border: Color(0xFF21454B),
        textPrimary: Color(0xFFECFEFF),
        textSecondary: Color(0xFF99F6E4),
        textMuted: Color(0xFF7DBBBF),
      ),
    ),
    MizanPalette(
      id: MizanPaletteId.orange,
      nameAr: 'برتقالي',
      nameEn: 'Orange',
      iconGradient: [Color(0xFF9A3412), Color(0xFFD9480F), Color(0xFFFF922B)],
      light: MizanPaletteColors(
        primary: Color(0xFFC2410C),
        accent: Color(0xFFFF6B00),
        bg: Color(0xFFFFF7F0),
        surface: Color(0xFFFFEDD5),
        card: Color(0xFFFFFFFF),
        border: Color(0xFFFED7AA),
        textPrimary: Color(0xFF24140D),
        textSecondary: Color(0xFF613924),
        textMuted: Color(0xFF82533B),
      ),
      dark: MizanPaletteColors(
        primary: Color(0xFFFF922B),
        accent: Color(0xFFFFB74D),
        bg: Color(0xFF17100B),
        surface: Color(0xFF241810),
        card: Color(0xFF2B1D14),
        border: Color(0xFF472F20),
        textPrimary: Color(0xFFFFF7ED),
        textSecondary: Color(0xFFFED7AA),
        textMuted: Color(0xFFC29A80),
      ),
    ),
    MizanPalette(
      id: MizanPaletteId.red,
      nameAr: 'أحمر',
      nameEn: 'Red',
      iconGradient: [Color(0xFF991B1B), Color(0xFFD91E18), Color(0xFFFF6B6B)],
      light: MizanPaletteColors(
        primary: Color(0xFFD91E18),
        accent: Color(0xFFFF3B30),
        bg: Color(0xFFFFF5F5),
        surface: Color(0xFFFEE2E2),
        card: Color(0xFFFFFFFF),
        border: Color(0xFFFECACA),
        textPrimary: Color(0xFF240F12),
        textSecondary: Color(0xFF662E35),
        textMuted: Color(0xFF874950),
      ),
      dark: MizanPaletteColors(
        primary: Color(0xFFFF6B6B),
        accent: Color(0xFFFF9E9E),
        bg: Color(0xFF180E10),
        surface: Color(0xFF261519),
        card: Color(0xFF2E1A1F),
        border: Color(0xFF4D2B33),
        textPrimary: Color(0xFFFEF2F2),
        textSecondary: Color(0xFFFECACA),
        textMuted: Color(0xFFC78E95),
      ),
    ),
    MizanPalette(
      id: MizanPaletteId.silverGray,
      nameAr: 'رمادي فضي',
      nameEn: 'Silver Gray',
      iconGradient: [Color(0xFF1E293B), Color(0xFF475569), Color(0xFF94A3B8)],
      light: MizanPaletteColors(
        primary: Color(0xFF1E293B),
        accent: Color(0xFF475569),
        bg: Color(0xFFF4F6F8),
        surface: Color(0xFFE2E8F0),
        card: Color(0xFFFFFFFF),
        border: Color(0xFFCBD5E1),
        textPrimary: Color(0xFF0F172A),
        textSecondary: Color(0xFF334155),
        textMuted: Color(0xFF52627A),
      ),
      dark: MizanPaletteColors(
        primary: Color(0xFF94A3B8),
        accent: Color(0xFFE2E8F0),
        bg: Color(0xFF0E1116),
        surface: Color(0xFF171C24),
        card: Color(0xFF1D232E),
        border: Color(0xFF2E3747),
        textPrimary: Color(0xFFF1F5F9),
        textSecondary: Color(0xFFCBD5E1),
        textMuted: Color(0xFF94A3B8),
      ),
    ),
    MizanPalette(
      id: MizanPaletteId.brown,
      nameAr: 'بني',
      nameEn: 'Brown',
      iconGradient: [Color(0xFF451A03), Color(0xFF8C3B00), Color(0xFFF59E0B)],
      light: MizanPaletteColors(
        primary: Color(0xFF8C3B00),
        accent: Color(0xFFC25E00),
        bg: Color(0xFFFCF8F4),
        surface: Color(0xFFF5E6D3),
        card: Color(0xFFFFFFFF),
        border: Color(0xFFE7CDB0),
        textPrimary: Color(0xFF23160E),
        textSecondary: Color(0xFF573B27),
        textMuted: Color(0xFF78573F),
      ),
      dark: MizanPaletteColors(
        primary: Color(0xFFF59E0B),
        accent: Color(0xFFFBBF24),
        bg: Color(0xFF140F0B),
        surface: Color(0xFF201710),
        card: Color(0xFF281D15),
        border: Color(0xFF423023),
        textPrimary: Color(0xFFFAF3EB),
        textSecondary: Color(0xFFE7CDB0),
        textMuted: Color(0xFFBA9C80),
      ),
    ),
  ];

  static MizanPalette paletteFor(MizanPaletteId id) {
    for (final p in palettes) {
      if (p.id == id) return p;
    }
    return palettes.first;
  }
}
