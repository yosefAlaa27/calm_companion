import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calm_companion/models/app_limit_rule.dart';
import 'package:calm_companion/models/app_usage_info.dart';
import 'package:calm_companion/models/habit.dart';
import 'package:calm_companion/services/habit_ordering.dart';
import 'package:calm_companion/services/storage_service.dart';
import 'package:calm_companion/services/website_blocker_helper.dart';
import 'package:calm_companion/services/wellbeing_service.dart';

AppUsageInfo _mockApp(String pkg, String name, {int mins = 0}) => AppUsageInfo(
      packageName: pkg,
      appName: name,
      icon: Icons.apps_rounded,
      usedMinutesToday: mins,
      usedSecondsToday: mins * 60,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Part A - Completed Habits Display ordering (Move to Bottom vs Keep in Place)', () {
    test('Move to Bottom moves completed habits down; Keep in Place preserves order', () {
      final date = DateTime(2026, 12, 18);
      final h1 = Habit(
        id: 'h1',
        title: 'First',
        periods: [HabitPeriod.morning],
        completedDates: ['2026-12-18'],
      );
      final h2 = Habit(id: 'h2', title: 'Second', periods: [HabitPeriod.morning]);
      final h3 = Habit(id: 'h3', title: 'Third', periods: [HabitPeriod.evening]);

      final movedToBottom = orderHabitsForDate(
        [h1, h2, h3],
        date: date,
        startOfWeek: DateTime.saturday,
        sortMode: 'custom',
        customOrder: ['h1', 'h2', 'h3'],
        completedDisplayMode: 'bottom',
      );
      expect(movedToBottom.map((h) => h.id).toList(), ['h2', 'h3', 'h1']);

      final keptInPlace = orderHabitsForDate(
        [h1, h2, h3],
        date: date,
        startOfWeek: DateTime.saturday,
        sortMode: 'custom',
        customOrder: ['h1', 'h2', 'h3'],
        completedDisplayMode: 'inline',
      );
      expect(keptInPlace.map((h) => h.id).toList(), ['h1', 'h2', 'h3']);

      // Filtered category (morning): completed morning habit moves to bottom when mode is bottom.
      final morningOnly = orderHabitsForDate(
        [h1, h2, h3],
        date: date,
        startOfWeek: DateTime.saturday,
        sortMode: 'custom',
        customOrder: ['h1', 'h2', 'h3'],
        periodFilter: HabitPeriod.morning,
        completedDisplayMode: 'bottom',
      );
      expect(morningOnly.map((h) => h.id).toList(), ['h2', 'h1']);
    });

    test('StorageService persists bottom and inline completedHabitsDisplayMode', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      expect(storage.loadCompletedHabitsDisplayMode(), 'bottom');

      await storage.saveCompletedHabitsDisplayMode('inline');
      expect(storage.loadCompletedHabitsDisplayMode(), 'inline');

      await storage.saveCompletedHabitsDisplayMode('bottom');
      expect(storage.loadCompletedHabitsDisplayMode(), 'bottom');
    });
  });

  group('Part C - App-wide vibration & haptic removal guard', () {
    test('Zero HapticFeedback / vibration package in lib/ and zero VIBRATE permission in AndroidManifest.xml', () {
      final libDir = Directory('lib');
      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));

      for (final file in dartFiles) {
        final content = file.readAsStringSync();
        expect(content.contains('HapticFeedback'), isFalse,
            reason: 'HapticFeedback found in ${file.path}');
        expect(content.contains('package:vibration/'), isFalse,
            reason: 'vibration package import found in ${file.path}');
      }

      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest.contains('android.permission.VIBRATE'), isFalse,
          reason: 'VIBRATE permission must be removed from AndroidManifest.xml');
    });
  });

  group('Part D - Website domain extraction and rule matching', () {
    test('extractNormalizedDomain cleans schemes, www/m prefixes, paths, queries, and ports', () {
      expect(extractNormalizedDomain('https://www.youtube.com/watch?v=123'), 'youtube.com');
      expect(extractNormalizedDomain('http://m.facebook.com/home'), 'facebook.com');
      expect(extractNormalizedDomain('MOBILE.twitter.com:443/explore?q=1'), 'twitter.com');
      expect(extractNormalizedDomain('reddit.com'), 'reddit.com');
      expect(extractNormalizedDomain('not a url'), isNull);
      expect(extractNormalizedDomain('localhost'), isNull);
      expect(extractNormalizedDomain(''), isNull);
    });

    test('domainMatchesRule matches exact domain and subdomains only', () {
      expect(domainMatchesRule('youtube.com', 'youtube.com'), isTrue);
      expect(domainMatchesRule('music.youtube.com', 'youtube.com'), isTrue);
      expect(domainMatchesRule('notyoutube.com', 'youtube.com'), isFalse);
      expect(websiteRuleKey('youtube.com'), 'web:youtube.com');
      expect(isWebsiteRuleKey('web:youtube.com'), isTrue);
      expect(websiteDomainFromKey('web:youtube.com'), 'youtube.com');
    });
  });

  group('Part E - Limits sorting & separate Apps/Websites sort persistence', () {
    test('sortAppsByLimitsMode handles byUsage, blockedFirst, and byName accurately', () {
      final apps = [
        _mockApp('com.z', 'Zebra', mins: 10),
        _mockApp('com.a', 'Alpha', mins: 50),
        _mockApp('com.b', 'Beta', mins: 20),
      ];
      final rules = <String, AppLimitRule>{
        'com.z': const AppLimitRule(
          packageName: 'com.z',
          method: LimitMethod.specificIntervals,
          fullDay: true,
        ),
      };

      expect(
        sortAppsByLimitsMode(apps, rules, LimitsSortMode.byUsage)
            .map((a) => a.packageName)
            .toList(),
        ['com.a', 'com.b', 'com.z'],
      );

      expect(
        sortAppsByLimitsMode(apps, rules, LimitsSortMode.blockedFirst)
            .map((a) => a.packageName)
            .toList(),
        ['com.z', 'com.a', 'com.b'],
      );

      expect(
        sortAppsByLimitsMode(apps, rules, LimitsSortMode.byName)
            .map((a) => a.packageName)
            .toList(),
        ['com.a', 'com.b', 'com.z'],
      );
    });

    test('WellbeingService persists Apps and Websites sort modes separately', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb = WellbeingService(prefs);

      expect(wb.loadAppsSortMode(), LimitsSortMode.byUsage.name);
      expect(wb.loadWebsitesSortMode(), LimitsSortMode.byUsage.name);

      await wb.saveAppsSortMode(LimitsSortMode.blockedFirst.name);
      await wb.saveWebsitesSortMode(LimitsSortMode.byName.name);

      final wbReloaded = WellbeingService(prefs);
      expect(wbReloaded.loadAppsSortMode(), LimitsSortMode.blockedFirst.name);
      expect(wbReloaded.loadWebsitesSortMode(), LimitsSortMode.byName.name);
    });
  });

  group('Part F - Strict Block persistence, absolute endTimestampMs, and lock enforcement', () {
    test('StrictBlockSession persists absolute endTimestampMs and blocks rule edits/deletes/pauses while active', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb = WellbeingService(prefs);

      const rule = AppLimitRule(
        packageName: 'com.instagram.android',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
      );
      await wb.saveLimitRule(rule);

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final created = await wb.activateStrictBlock(
        durationMinutes: 120,
        targets: ['com.instagram.android', 'web:youtube.com'],
        nowMs: nowMs,
      );

      final session = wb.loadStrictBlockSession();
      expect(session, isNotNull);
      expect(session!.isActiveAt(nowMs), isTrue);
      expect(session.endTimestampMs, created.endTimestampMs);
      expect(session.endTimestampMs, nowMs + 120 * 60 * 1000);
      expect(session.locksTarget('com.instagram.android', nowMs), isTrue);
      expect(session.locksTarget('web:youtube.com', nowMs), isTrue);
      expect(session.locksTarget('com.other', nowMs), isFalse);

      // Cannot delete, pause, or disable a locked rule while Strict Block is active.
      await wb.deleteLimitRule('com.instagram.android');
      expect(wb.loadLimitRules().containsKey('com.instagram.android'), isTrue);

      await wb.pauseLimitRule('com.instagram.android', indefinitely: true);
      expect(wb.loadLimitRules()['com.instagram.android']!.enabled, isTrue);

      await wb.toggleLimitRuleEnabled('com.instagram.android', false);
      expect(wb.loadLimitRules()['com.instagram.android']!.enabled, isTrue);

      // Export & import preserves Strict Block session and sort modes.
      final exported = wb.exportUserSettings();
      expect(exported['strictBlockSession'], isNotNull);
      expect(exported['appsSortMode'], isNotNull);
      expect(exported['websitesSortMode'], isNotNull);
    });
  });
}
