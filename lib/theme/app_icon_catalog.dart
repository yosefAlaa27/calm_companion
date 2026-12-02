import 'package:flutter/material.dart';

enum AppIconCategory {
  classic('كلاسيكي', 'Classic'),
  gradient('متدرج', 'Gradient'),
  dark('داكن', 'Dark'),
  colorful('ملون', 'Colorful');

  final String nameAr;
  final String nameEn;

  const AppIconCategory(this.nameAr, this.nameEn);
}

class MizanAppIconOption {
  final String key;
  final String nameAr;
  final String nameEn;
  final AppIconCategory category;
  final List<Color> gradientColors;

  const MizanAppIconOption({
    required this.key,
    required this.nameAr,
    required this.nameEn,
    required this.category,
    required this.gradientColors,
  });
}

/// Single data-driven catalog of selectable app launcher icons.
/// Keep existing keys intact so migrated users preserve their selection.
class AppIconCatalog {
  static const String defaultKey = 'mizan';

  static const List<MizanAppIconOption> all = [
    // Classic
    MizanAppIconOption(
      key: 'mizan',
      nameAr: 'بنفسجي ملكي',
      nameEn: 'Royal Purple',
      category: AppIconCategory.classic,
      gradientColors: [Color(0xFF3B0764), Color(0xFF6200EA), Color(0xFFB388FF)],
    ),
    MizanAppIconOption(
      key: 'blue',
      nameAr: 'أزرق محيطي',
      nameEn: 'Ocean Blue',
      category: AppIconCategory.classic,
      gradientColors: [Color(0xFF1E3A8A), Color(0xFF155EEF), Color(0xFF53B1FD)],
    ),
    MizanAppIconOption(
      key: 'indigo',
      nameAr: 'نيلي عميق',
      nameEn: 'Deep Indigo',
      category: AppIconCategory.classic,
      gradientColors: [Color(0xFF312E81), Color(0xFF3B28CC), Color(0xFF8B93FF)],
    ),
    MizanAppIconOption(
      key: 'teal',
      nameAr: 'تركواز',
      nameEn: 'Vivid Teal',
      category: AppIconCategory.classic,
      gradientColors: [Color(0xFF115E59), Color(0xFF0D7A72), Color(0xFF2CE6D3)],
    ),
    MizanAppIconOption(
      key: 'brown',
      nameAr: 'بني دافئ',
      nameEn: 'Warm Espresso',
      category: AppIconCategory.classic,
      gradientColors: [Color(0xFF451A03), Color(0xFF8C3B00), Color(0xFFF59E0B)],
    ),

    // Gradient
    MizanAppIconOption(
      key: 'auroraViolet',
      nameAr: 'شفق بنفسجي',
      nameEn: 'Aurora Violet',
      category: AppIconCategory.gradient,
      gradientColors: [Color(0xFF5B21B6), Color(0xFF9333EA), Color(0xFFE879F9)],
    ),
    MizanAppIconOption(
      key: 'sunsetCoral',
      nameAr: 'غروب مرجاني',
      nameEn: 'Sunset Coral',
      category: AppIconCategory.gradient,
      gradientColors: [Color(0xFFBE123C), Color(0xFFF43F5E), Color(0xFFFB923C)],
    ),
    MizanAppIconOption(
      key: 'oceanCyan',
      nameAr: 'سماوي متدرج',
      nameEn: 'Ocean Cyan',
      category: AppIconCategory.gradient,
      gradientColors: [Color(0xFF0E7490), Color(0xFF06B6D4), Color(0xFF67E8F9)],
    ),
    MizanAppIconOption(
      key: 'royalGold',
      nameAr: 'ذهبي ملكي',
      nameEn: 'Royal Gold',
      category: AppIconCategory.gradient,
      gradientColors: [Color(0xFF78350F), Color(0xFFD97706), Color(0xFFFBBF24)],
    ),

    // Dark
    MizanAppIconOption(
      key: 'silverGray',
      nameAr: 'رمادي فضي',
      nameEn: 'Silver Slate',
      category: AppIconCategory.dark,
      gradientColors: [Color(0xFF1E293B), Color(0xFF475569), Color(0xFF94A3B8)],
    ),
    MizanAppIconOption(
      key: 'midnightObsidian',
      nameAr: 'أسود ليلي',
      nameEn: 'Midnight Obsidian',
      category: AppIconCategory.dark,
      gradientColors: [Color(0xFF09090B), Color(0xFF18181B), Color(0xFF52525B)],
    ),
    MizanAppIconOption(
      key: 'deepCosmos',
      nameAr: 'فضاء عميق',
      nameEn: 'Deep Cosmos',
      category: AppIconCategory.dark,
      gradientColors: [Color(0xFF0F172A), Color(0xFF1E1B4B), Color(0xFF4338CA)],
    ),
    MizanAppIconOption(
      key: 'crimsonNight',
      nameAr: 'قرمزي ليلي',
      nameEn: 'Crimson Night',
      category: AppIconCategory.dark,
      gradientColors: [Color(0xFF1F0910), Color(0xFF881337), Color(0xFFE11D48)],
    ),

    // Colorful
    MizanAppIconOption(
      key: 'orange',
      nameAr: 'برتقالي مشرق',
      nameEn: 'Vivid Orange',
      category: AppIconCategory.colorful,
      gradientColors: [Color(0xFF9A3412), Color(0xFFD9480F), Color(0xFFFF922B)],
    ),
    MizanAppIconOption(
      key: 'red',
      nameAr: 'أحمر قرمزي',
      nameEn: 'Crimson Red',
      category: AppIconCategory.colorful,
      gradientColors: [Color(0xFF991B1B), Color(0xFFD91E18), Color(0xFFFF6B6B)],
    ),
    MizanAppIconOption(
      key: 'berryMagenta',
      nameAr: 'توتي مشرق',
      nameEn: 'Berry Magenta',
      category: AppIconCategory.colorful,
      gradientColors: [Color(0xFF831843), Color(0xFFDB2777), Color(0xFFF472B6)],
    ),
  ];

  static String normalizeKey(String? key) {
    if (key == null) return defaultKey;
    for (final item in all) {
      if (item.key == key) return item.key;
    }
    return defaultKey;
  }

  static MizanAppIconOption byKey(String? key) {
    final normalized = normalizeKey(key);
    return all.firstWhere(
      (item) => item.key == normalized,
      orElse: () => all.first,
    );
  }
}
