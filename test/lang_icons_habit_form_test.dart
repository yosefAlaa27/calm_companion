import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:calm_companion/l10n/app_localizations.dart';
import 'package:calm_companion/models/focus_category.dart';
import 'package:calm_companion/models/habit_icon_catalog.dart';
import 'package:calm_companion/services/notification_service.dart';
import 'package:calm_companion/widgets/habit_frequency_widgets.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('ar');
  });

  group('Localization & Key Parity', () {
    test('AR and EN maps in app_localizations.dart have exact key parity', () {
      final content = File('lib/l10n/app_localizations.dart').readAsStringSync();
      final enStart = content.indexOf("'en': {");
      final arStart = content.indexOf("'ar': {");
      expect(enStart, greaterThan(0));
      expect(arStart, greaterThan(enStart));

      final keyRx = RegExp(r"'([a-zA-Z0-9_]+)':");
      final enKeys = keyRx
          .allMatches(content.substring(enStart + "'en': {".length, arStart))
          .map((m) => m.group(1)!)
          .toSet();
      final arKeys = keyRx
          .allMatches(content.substring(arStart + "'ar': {".length))
          .map((m) => m.group(1)!)
          .toSet();

      final missingInAr = enKeys.difference(arKeys);
      final missingInEn = arKeys.difference(enKeys);
      expect(missingInAr, isEmpty, reason: 'Missing in AR: $missingInAr');
      expect(missingInEn, isEmpty, reason: 'Missing in EN: $missingInEn');
    });

    test('No hardcoded Arabic string literals in localized screens/widgets outside allowlist', () {
      // Files tracked in LANG_PLAN.md for follow-up migration + explicit digit/weekday tables
      const allowlist = <String>{
        'habit_form_screen.dart',
        'habit_full_screen_alert.dart',
        'home_screen.dart',
        'settings_screen.dart',
        'wellbeing_screen.dart',
        'habit_frequency_widgets.dart', // 1-letter weekday labels & Arabic-Indic digit normalization
        'limit_rule_widgets.dart', // 1-letter weekday labels
        'numeric_progress_dialog.dart',
      };

      final arabicRx = RegExp(r'[\u0600-\u06FF]');
      final stringLiteralRx = RegExp(r'''(['"])([^'"]*[\u0600-\u06FF][^'"]*)\1''');
      final violations = <String>[];

      for (final dirPath in ['lib/screens', 'lib/widgets']) {
        final dir = Directory(dirPath);
        for (final entity in dir.listSync()) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final fileName = entity.uri.pathSegments.last;
          if (allowlist.contains(fileName)) continue;

          final lines = entity.readAsLinesSync();
          for (int i = 0; i < lines.length; i++) {
            final trimmed = lines[i].trim();
            if (trimmed.startsWith('//') || trimmed.startsWith('///')) continue;
            // Ignore Arabic-Indic digit normalization constant
            if (trimmed.contains('٠١٢٣٤٥٦٧٨٩')) continue;
            if (arabicRx.hasMatch(trimmed) && stringLiteralRx.hasMatch(trimmed)) {
              violations.add('$fileName:${i + 1}: $trimmed');
            }
          }
        }
      }

      expect(violations, isEmpty, reason: 'Unexpected hardcoded Arabic literals:\n${violations.join('\n')}');
    });

    test('Default FocusCategory localizes in AR/EN, migrates legacy saved JSON, and keeps custom names', () {
      final l10nEn = AppLocalizations(const Locale('en'));
      final l10nAr = AppLocalizations(const Locale('ar'));

      final legacyStudy = FocusCategory.fromJson({
        'id': 'cat_study',
        'name': 'مذاكرة',
        'colorValue': 0xFF5B4BDB,
      });
      expect(legacyStudy.defaultKey, 'focus_cat_study');
      expect(legacyStudy.localizedName(l10nEn), 'Study');
      expect(legacyStudy.localizedName(l10nAr), 'مذاكرة');

      final customCat = FocusCategory.fromJson({
        'id': 'cat_custom_1',
        'name': 'مشروع التخرج',
        'colorValue': 0xFF123456,
      });
      expect(customCat.defaultKey, isNull);
      expect(customCat.localizedName(l10nEn), 'مشروع التخرج');
      expect(customCat.localizedName(l10nAr), 'مشروع التخرج');
    });

    test('formatLocalizedHabitDate formats dates by locale with Latin digits', () {
      final date = DateTime(2026, 12, 17);
      expect(formatLocalizedHabitDate(date, const Locale('en')), '17 December 2026');
      final arFormatted = formatLocalizedHabitDate(date, const Locale('ar'));
      expect(arFormatted, contains('17'));
      expect(arFormatted, contains('2026'));
      expect(RegExp(r'[\u0660-\u0669]').hasMatch(arFormatted), isFalse);
    });
  });

  group('Habit Form & Full-Screen Alarm Channel', () {
    test('orderedWeekdays respects startOfWeek setting', () {
      expect(orderedWeekdays(1), [1, 2, 3, 4, 5, 6, 7]);
      expect(orderedWeekdays(6), [6, 7, 1, 2, 3, 4, 5]);
      expect(orderedWeekdays(7), [7, 1, 2, 3, 4, 5, 6]);
    });

    test('Removed notification channels (#6, #8, #9, legacy alarm) are deleted on startup', () {
      expect(
        AndroidNotificationScheduler.deletedChannelIds,
        containsAll([
          'mizan_habit_alarms',
          'mizan_habit_alarms_v3_sound_only',
          'mizan_focus_service',
          'mizan_focus_alerts',
        ]),
      );
    });
  });

  group('Habit Icon Catalog (300+ unique icons)', () {
    test('Catalog has 300+ unique ids, zero duplicate glyphs, and bilingual keywords', () {
      expect(HabitIconCatalog.all.length, greaterThanOrEqualTo(300));

      final keys = <String>{};
      final glyphSigs = <String>{};
      final countsByCat = <HabitOutlineCategory, int>{};

      for (final item in HabitIconCatalog.all) {
        expect(keys.add(item.iconKey), isTrue, reason: 'Duplicate iconKey: ${item.iconKey}');
        final sig = '${item.icon.fontFamily}:${item.icon.codePoint}';
        expect(glyphSigs.add(sig), isTrue, reason: 'Duplicate glyph for ${item.iconKey}');
        expect(item.labelAr.trim(), isNotEmpty, reason: 'Empty labelAr for ${item.iconKey}');
        expect(item.labelEn.trim(), isNotEmpty, reason: 'Empty labelEn for ${item.iconKey}');
        expect(item.tagsAr, isNotEmpty, reason: 'Empty tagsAr for ${item.iconKey}');
        expect(item.tagsEn, isNotEmpty, reason: 'Empty tagsEn for ${item.iconKey}');
        countsByCat[item.category] = (countsByCat[item.category] ?? 0) + 1;
      }

      for (final cat in HabitOutlineCategory.values) {
        final c = countsByCat[cat] ?? 0;
        expect(c, inInclusiveRange(15, 30), reason: 'Category $cat has $c icons');
      }
    });

    test('Search matches BOTH Arabic and English keywords regardless of UI language', () {
      bool anyMatch(String q) => HabitIconCatalog.all.any((i) => i.matches(q));
      expect(anyMatch('water'), isTrue);
      expect(anyMatch('ماء'), isTrue);
      expect(anyMatch('reading'), isTrue);
      expect(anyMatch('قراءة'), isTrue);
      expect(anyMatch('sport'), isTrue);
      expect(anyMatch('رياضة'), isTrue);
    });

    test('Every old historical icon key resolves to a non-generic icon (except check)', () {
      final genericIcon = HabitIconCatalog.iconForKey(HabitIconCatalog.defaultIconKey);
      const historicalRemovedKeys = [
        'bills', 'budget', 'call_friend', 'calligraphy', 'cooking_new',
        'crafting', 'design', 'drawing', 'gaming_limit', 'groceries',
        'guitar', 'journaling', 'kids', 'listen_calm', 'memory',
        'milestone', 'nature_walk', 'pets', 'photography', 'plants',
        'podcast_listen', 'public_speak', 'repair', 'slow_down', 'smile',
        'sparkle', 'tea_time', 'trash', 'typing', 'window_break',
      ];
      final allLegacyKeys = {
        ...HabitIconCatalog.legacyAliases.keys,
        ...historicalRemovedKeys,
      };
      for (final oldKey in allLegacyKeys) {
        final resolved = HabitIconCatalog.resolveKey(oldKey);
        expect(resolved, isNot(HabitIconCatalog.defaultIconKey),
            reason: 'Old key "$oldKey" fell back to generic default');
        expect(HabitIconCatalog.iconForKey(oldKey), isNot(genericIcon),
            reason: 'Old key "$oldKey" resolved to generic icon');
      }
      for (final entry in HabitIconCatalog.legacyAliases.entries) {
        expect(HabitIconCatalog.resolveKey(entry.key), entry.value);
        expect(HabitIconCatalog.iconForKey(entry.key), HabitIconCatalog.iconForKey(entry.value));
      }
      expect(HabitIconCatalog.resolveKey('sunnah_prayers'), 'mosque');
      expect(HabitIconCatalog.resolveKey('tafsir'), 'book');
      expect(HabitIconCatalog.resolveKey('treadmill'), 'run');
    });
  });
}
