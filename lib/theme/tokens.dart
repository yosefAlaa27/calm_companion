import 'package:flutter/material.dart';

enum MizanPaletteId {
  mizan,
  oceanWhite,
  emeraldWhite,
  forest,
  midnight;

  static MizanPaletteId fromKey(String? key) {
    for (final p in MizanPaletteId.values) {
      if (p.name == key) return p;
    }
    // Silently fall back to default if a removed palette (e.g. sunset, rose) was saved.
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
  final MizanPaletteColors light;
  final MizanPaletteColors dark;

  const MizanPalette({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.light,
    required this.dark,
  });

  MizanPaletteColors colorsFor(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}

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
  static const Color textPrimaryLight = Color(0xFF1B2126);
  static const Color textSecondaryLight = Color(0xFF47535E);

  // Dark surfaces & high-contrast text (>= 4.5:1)
  static const Color bgDark = Color(0xFF0F131A);
  static const Color surfaceDark = Color(0xFF161C26);
  static const Color cardDark = Color(0xFF1B2330);
  static const Color borderDark = Color(0xFF283446);
  static const Color textPrimaryDark = Color(0xFFEFF3F8);
  static const Color textSecondaryDark = Color(0xFFAEC0D4);

  static const List<MizanPalette> palettes = [
    MizanPalette(
      id: MizanPaletteId.mizan,
      nameAr: 'ميزان',
      nameEn: 'Mizan',
      light: MizanPaletteColors(
        primary: Color(0xFF5B4BDB),
        accent: Color(0xFF1E8E5A),
        bg: Color(0xFFF7F8FA),
        surface: Color(0xFFEFF1F5),
        card: Color(0xFFFFFFFF),
        border: Color(0xFFE5E8ED),
        textPrimary: Color(0xFF1B2126),
        textSecondary: Color(0xFF47535E),
        textMuted: Color(0xFF5E6A75),
      ),
      dark: MizanPaletteColors(
        primary: Color(0xFF8C82F0),
        accent: Color(0xFF4DC48B),
        bg: Color(0xFF0F131A),
        surface: Color(0xFF161C26),
        card: Color(0xFF1B2330),
        border: Color(0xFF283446),
        textPrimary: Color(0xFFEFF3F8),
        textSecondary: Color(0xFFAEC0D4),
        textMuted: Color(0xFF8FA4BA),
      ),
    ),
    MizanPalette(
      id: MizanPaletteId.oceanWhite,
      nameAr: 'أزرق محيطي وأبيض',
      nameEn: 'Ocean Blue & White',
      light: MizanPaletteColors(
        primary: Color(0xFF0284C7),
        accent: Color(0xFF0EA5E9),
        bg: Color(0xFFFFFFFF),
        surface: Color(0xFFF1F5F9),
        card: Color(0xFFFAFAFC),
        border: Color(0xFFE2E8F0),
        textPrimary: Color(0xFF0F172A),
        textSecondary: Color(0xFF334155),
        textMuted: Color(0xFF475569),
      ),
      dark: MizanPaletteColors(
        primary: Color(0xFF38BDF8),
        accent: Color(0xFF2DD4BF),
        bg: Color(0xFF08121A),
        surface: Color(0xFF0E1D29),
        card: Color(0xFF132636),
        border: Color(0xFF1E3A52),
        textPrimary: Color(0xFFF0F9FF),
        textSecondary: Color(0xFFA5C8E4),
        textMuted: Color(0xFF84ABC9),
      ),
    ),
    MizanPalette(
      id: MizanPaletteId.emeraldWhite,
      nameAr: 'زمردي وأبيض',
      nameEn: 'Emerald & White',
      light: MizanPaletteColors(
        primary: Color(0xFF059669),
        accent: Color(0xFF0D9488),
        bg: Color(0xFFFFFFFF),
        surface: Color(0xFFF2FBF7),
        card: Color(0xFFFAFCFB),
        border: Color(0xFFD1FAE5),
        textPrimary: Color(0xFF062E22),
        textSecondary: Color(0xFF1E5242),
        textMuted: Color(0xFF3B6E5E),
      ),
      dark: MizanPaletteColors(
        primary: Color(0xFF34D399),
        accent: Color(0xFF2DD4BF),
        bg: Color(0xFF071510),
        surface: Color(0xFF0E241C),
        card: Color(0xFF133025),
        border: Color(0xFF1E4A39),
        textPrimary: Color(0xFFECFDF5),
        textSecondary: Color(0xFFA7E3C9),
        textMuted: Color(0xFF7EC2A6),
      ),
    ),
    MizanPalette(
      id: MizanPaletteId.forest,
      nameAr: 'الغابة',
      nameEn: 'Forest',
      light: MizanPaletteColors(
        primary: Color(0xFF15803D),
        accent: Color(0xFFCA8A04),
        bg: Color(0xFFF3FAF5),
        surface: Color(0xFFE6F4EA),
        card: Color(0xFFFFFFFF),
        border: Color(0xFFCBE5D2),
        textPrimary: Color(0xFF132A1B),
        textSecondary: Color(0xFF345740),
        textMuted: Color(0xFF4B6E57),
      ),
      dark: MizanPaletteColors(
        primary: Color(0xFF4ADE80),
        accent: Color(0xFFFACC15),
        bg: Color(0xFF0A140E),
        surface: Color(0xFF112117),
        card: Color(0xFF162B1E),
        border: Color(0xFF23422F),
        textPrimary: Color(0xFFECFDF5),
        textSecondary: Color(0xFFA7D7B8),
        textMuted: Color(0xFF87BA99),
      ),
    ),
    MizanPalette(
      id: MizanPaletteId.midnight,
      nameAr: 'منتصف الليل',
      nameEn: 'Midnight',
      light: MizanPaletteColors(
        primary: Color(0xFF0891B2),
        accent: Color(0xFF2563EB),
        bg: Color(0xFFF4F7FA),
        surface: Color(0xFFE8EEF5),
        card: Color(0xFFFFFFFF),
        border: Color(0xFFD4DFEB),
        textPrimary: Color(0xFF0F172A),
        textSecondary: Color(0xFF334155),
        textMuted: Color(0xFF475569),
      ),
      dark: MizanPaletteColors(
        primary: Color(0xFF06B6D4),
        accent: Color(0xFF22D3EE),
        bg: Color(0xFF000000),
        surface: Color(0xFF0A0E12),
        card: Color(0xFF11161C),
        border: Color(0xFF1F2933),
        textPrimary: Color(0xFFF8FAFC),
        textSecondary: Color(0xFF94A3B8),
        textMuted: Color(0xFF7D90A8),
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
