import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calm_companion/l10n/app_localizations.dart';
import 'package:calm_companion/models/app_limit_rule.dart';
import 'package:calm_companion/models/app_usage_info.dart';
import 'package:calm_companion/models/habit.dart';
import 'package:calm_companion/screens/limit_rule_flow.dart';
import 'package:calm_companion/screens/wellbeing_screen.dart';
import 'package:calm_companion/services/limit_rule_engine.dart';
import 'package:calm_companion/services/notification_action_handler.dart';
import 'package:calm_companion/services/notification_service.dart';
import 'package:calm_companion/services/wellbeing_list_helper.dart';
import 'package:calm_companion/services/wellbeing_service.dart';

AppUsageInfo _app(String pkg, String name, {int mins = 0, int secs = 0, int launches = 0}) =>
    AppUsageInfo(
      packageName: pkg,
      appName: name,
      icon: Icons.apps_rounded,
      usedMinutesToday: mins,
      usedSecondsToday: secs > 0 ? secs : mins * 60,
      launchCount: launches,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Part A - Wellbeing list sorting, groups, pause, and filter persistence', () {
    test('Usage filter sorts apps by today usage highest to lowest', () {
      final installed = [
        _app('com.low', 'Low App'),
        _app('com.high', 'High App'),
        _app('com.mid', 'Mid App'),
      ];
      final usage = {
        'com.low': _app('com.low', 'Low App', mins: 5),
        'com.high': _app('com.high', 'High App', mins: 90),
        'com.mid': _app('com.mid', 'Mid App', mins: 30),
      };

      final sorted = sortAppsByUsage(installed, usage);
      expect(sorted.map((a) => a.packageName).toList(), [
        'com.high',
        'com.mid',
        'com.low',
      ]);
    });

    test('Blocked partition puts numbered groups first, then individually blocked apps', () {
      final installed = [
        _app('com.a', 'Alpha'),
        _app('com.b', 'Beta'),
        _app('com.c', 'Gamma'),
        _app('com.d', 'Delta'),
        _app('com.e', 'Epsilon'),
      ];
      final usage = {
        'com.a': _app('com.a', 'Alpha', mins: 10),
        'com.b': _app('com.b', 'Beta', mins: 20),
        'com.c': _app('com.c', 'Gamma', mins: 50),
        'com.d': _app('com.d', 'Delta', mins: 40),
        'com.e': _app('com.e', 'Epsilon', mins: 60),
      };
      final rules = <String, AppLimitRule>{
        'com.a': const AppLimitRule(
          packageName: 'com.a',
          method: LimitMethod.useLimit,
          allowedMinutes: 30,
          groupId: 'grp_2',
          groupNumber: 2,
          sharedGroupCounter: true,
        ),
        'com.b': const AppLimitRule(
          packageName: 'com.b',
          method: LimitMethod.useLimit,
          allowedMinutes: 30,
          groupId: 'grp_2',
          groupNumber: 2,
          sharedGroupCounter: true,
        ),
        'com.c': const AppLimitRule(
          packageName: 'com.c',
          method: LimitMethod.launchCount,
          allowedLaunches: 5,
          groupId: 'grp_1',
          groupNumber: 1,
          sharedGroupCounter: true,
        ),
        'com.d': const AppLimitRule(
          packageName: 'com.d',
          method: LimitMethod.launchCount,
          allowedLaunches: 5,
          groupId: 'grp_1',
          groupNumber: 1,
          sharedGroupCounter: true,
        ),
        'com.e': const AppLimitRule(
          packageName: 'com.e',
          method: LimitMethod.specificIntervals,
          fullDay: true,
        ),
      };

      final part = partitionBlockedItems(
        installedApps: installed,
        rules: rules,
        usageByPkg: usage,
      );

      expect(part.groups.map((g) => g.groupNumber).toList(), [1, 2]);
      expect(part.groups[0].apps.length, 2);
      expect(part.groups[1].apps.length, 2);
      expect(part.individualApps.map((a) => a.packageName).toList(), ['com.e']);
    });

    test('Group numbering allocation is sequential and stable across saves', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb = WellbeingService(prefs);

      final n1 = await wb.allocateGroupNumber();
      final n2 = await wb.allocateGroupNumber();
      final n3 = await wb.allocateGroupNumber();
      expect([n1, n2, n3], [1, 2, 3]);
    });

    test('Timed pause allows app until pausedUntilMs and auto-resumes on expiry', () {
      final base = DateTime(2026, 12, 17, 12, 0);
      final pausedUntil = base.add(const Duration(minutes: 30)).millisecondsSinceEpoch;
      final rule = AppLimitRule(
        packageName: 'com.test',
        method: LimitMethod.specificIntervals,
        fullDay: true,
        enabled: true,
        pausedUntilMs: pausedUntil,
      );

      // During pause -> allowed
      final during = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: base.add(const Duration(minutes: 15)),
        ),
      );
      expect(during.type, RuleDecisionType.allow);

      // Exactly at expiry -> auto re-activated and blocks
      final after = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: base.add(const Duration(minutes: 30)),
        ),
      );
      expect(after.type, RuleDecisionType.block);
    });

    test('Indefinite pause stays allowed until re-enabled', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb = WellbeingService(prefs);

      const rule = AppLimitRule(
        packageName: 'com.test',
        method: LimitMethod.specificIntervals,
        fullDay: true,
      );
      await wb.saveLimitRule(rule);
      await wb.pauseLimitRule('com.test', indefinitely: true);

      final paused = wb.loadLimitRules()['com.test']!;
      expect(paused.isPausedIndefinitely, isTrue);
      final decision = LimitRuleEngine.evaluate(
        paused,
        const AppRuleState(),
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: DateTime(2026, 12, 18, 12, 0),
        ),
      );
      expect(decision.type, RuleDecisionType.allow);

      await wb.resumeLimitRule('com.test');
      final resumed = wb.loadLimitRules()['com.test']!;
      expect(resumed.isPausedIndefinitely, isFalse);
      final decisionAfter = LimitRuleEngine.evaluate(
        resumed,
        const AppRuleState(),
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: DateTime(2026, 12, 18, 12, 0),
        ),
      );
      expect(decisionAfter.type, RuleDecisionType.block);
    });

    test('Limits filter chip persists across WellbeingService instances', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb1 = WellbeingService(prefs);
      expect(wb1.loadLimitsFilter(), 'usage');

      await wb1.saveLimitsFilter('blocked');
      final wb2 = WellbeingService(prefs);
      expect(wb2.loadLimitsFilter(), 'blocked');

      await wb2.saveLimitsFilter('usage');
      expect(wb1.loadLimitsFilter(), 'usage');
    });

    test('formatRulePauseStatus returns localized remaining time or indefinite label', () {
      final l10nEn = AppLocalizations(const Locale('en'));
      final l10nAr = AppLocalizations(const Locale('ar'));
      const nowMs = 1700000000000;

      const timed = AppLimitRule(
        packageName: 'com.a',
        method: LimitMethod.useLimit,
        enabled: true,
        pausedUntilMs: nowMs + 25 * 60 * 1000,
      );
      expect(formatRulePauseStatus(timed, l10nEn, nowMs), 'Paused · 25m left');
      expect(formatRulePauseStatus(timed, l10nAr, nowMs), 'متوقف مؤقتاً · متبقي 25 د');

      const indef = AppLimitRule(
        packageName: 'com.a',
        method: LimitMethod.useLimit,
        enabled: false,
      );
      expect(formatRulePauseStatus(indef, l10nEn, nowMs), 'Paused until enabled');
      expect(formatRulePauseStatus(indef, l10nAr, nowMs), 'متوقف حتى التفعيل');
    });
  });

  group('Part B - Notifications audit: non-empty title/body, no Skip action, bilingual', () {
    test('Habit notification actions contain only Mark as done and Remind in 15 min (no Skip)', () {
      final enActions = AndroidNotificationScheduler.habitActionsForLocale('en');
      final arActions = AndroidNotificationScheduler.habitActionsForLocale('ar');

      expect(enActions.map((a) => a.id).toList(), ['habit_done', 'habit_later']);
      expect(arActions.map((a) => a.id).toList(), ['habit_done', 'habit_later']);
      expect(enActions.every((a) => a.title.trim().isNotEmpty), isTrue);
      expect(arActions.every((a) => a.title.trim().isNotEmpty), isTrue);
    });

    test('Habit notification titles and bodies are non-empty in both AR and EN', () {
      final habit = Habit(id: 'h1', title: 'Read');
      for (final lang in ['ar', 'en']) {
        expect(habitNotificationTitle(habit, localeCode: lang).trim(), isNotEmpty);
        for (int seed = 0; seed < 10; seed++) {
          expect(
            habitNotificationBody(seed: seed, localeCode: lang).trim(),
            isNotEmpty,
          );
        }
      }
    });

    test('All 11 removed/legacy channels and IDs are cleaned up; standard channel uses v2 no-vibration', () {
      expect(
        AndroidNotificationScheduler.channelStandardId,
        'mizan_habit_reminders_v2',
      );
      expect(
        AndroidNotificationScheduler.deletedChannelIds,
        containsAll([
          'mizan_wellbeing_monitor',
          'mizan_wellbeing_bg_silent',
          'mizan_wellbeing_warn',
          'mizan_wellbeing_session',
          'mizan_focus_service',
          'mizan_focus_alerts',
          'mizan_focus_notifications',
          'mizan_habit_reminders',
          'mizan_habit_alarms',
          'mizan_habit_alarms_v2',
          'mizan_habit_alarms_v3_sound_only',
        ]),
      );
      expect(
        AndroidNotificationScheduler.removedNotificationIds,
        containsAll([9001, 9002, 9101, 9103, 9201, 9202, 9203, 9204]),
      );
    });

    test('Legacy removed habit_skip action cancels notification safely without crashing', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cancelled = <int>[];

      final res = await applyNotificationAction(
        prefs: prefs,
        actionId: 'habit_skip',
        payload: '{"habitId":"h1","date":"2026-12-17"}',
        notificationId: 42,
        cancelNotification: (id) async => cancelled.add(id),
      );

      expect(res.handled, isFalse);
      expect(cancelled, [42]);
    });

    test('rescheduleOnceAfterUpdate runs full reschedule once and skips on second launch', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final svc = NotificationService(scheduler: WebNoOpNotificationScheduler());
      final habits = [
        Habit(
          id: 'h1',
          title: 'Read',
          hasAlert: true,
          alertHour: 9,
          alertMinute: 0,
        ),
      ];

      final first = await svc.rescheduleOnceAfterUpdate(prefs, habits);
      final second = await svc.rescheduleOnceAfterUpdate(prefs, habits);

      expect(first, isTrue);
      expect(second, isFalse);
      expect(prefs.getBool('mizan_notif_reschedule_v4'), isTrue);
    });

    test('Only HabitAlarmService posts native notifications (with non-empty title/body & no vibration); WellbeingMonitorService and Focus services post none', () {
      final alarmContent = File(
        'android/app/src/main/kotlin/com/calmdaily/calm_companion/HabitAlarmService.kt',
      ).readAsStringSync();
      final builders = RegExp(r'NotificationCompat\.Builder\([\s\S]*?\.build\(\)')
          .allMatches(alarmContent)
          .toList();
      expect(builders, isNotEmpty);
      for (final m in builders) {
        final block = m.group(0)!;
        expect(block.contains('.setContentTitle('), isTrue);
        expect(block.contains('.setContentText('), isTrue);
      }
      expect(alarmContent.contains('enableVibration(false)'), isTrue);

      final removedNotifFiles = [
        'android/app/src/main/kotlin/com/calmdaily/calm_companion/WellbeingMonitorService.kt',
        'android/app/src/main/kotlin/com/calmdaily/calm_companion/FocusForegroundService.kt',
        'android/app/src/main/kotlin/com/calmdaily/calm_companion/FocusLeaveAlarmReceiver.kt',
      ];
      for (final path in removedNotifFiles) {
        final content = File(path).readAsStringSync();
        expect(content.contains('NotificationCompat.Builder'), isFalse,
            reason: 'Removed notification builder still present in $path');
        expect(content.contains('.notify('), isFalse,
            reason: 'Removed notification notify() call still present in $path');
        expect(content.contains('startForeground('), isFalse,
            reason: 'Foreground service notification still present in $path');
      }
    });
  });

  group('Part C - Edit Rule flow starts on Step 1 and clears obsolete fields', () {
    testWidgets('Editing an existing Quick Block rule starts on method picker and clears quickBlockEndMs when switched to Mindful Pause', (tester) async {
      final existing = AppLimitRule(
        packageName: 'com.brave.browser',
        method: LimitMethod.quickBlock,
        quickBlockEndMs: DateTime.now().add(const Duration(minutes: 30)).millisecondsSinceEpoch,
        allowedMinutes: 90,
        allowedLaunches: 12,
        enabled: false,
        pausedUntilMs: 9999999999999,
      );
      AppLimitRule? savedRule;

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  savedRule = await Navigator.of(ctx).push<AppLimitRule>(
                    MaterialPageRoute(
                      builder: (_) => LimitRuleFlowScreen(
                        app: _app('com.brave.browser', 'Brave'),
                        existingRule: existing,
                      ),
                    ),
                  );
                },
                child: const Text('Open Edit'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open Edit'));
      await tester.pumpAndSettle();

      // Must start on Step 1 (Choose Restriction Method) with all methods visible including Wait Timer
      expect(find.byKey(const Key('method_card_quickBlock')), findsOneWidget);
      expect(find.byKey(const Key('method_card_mindfulPause')), findsOneWidget);
      expect(find.byKey(const Key('method_card_waitTimer')), findsOneWidget);
      expect(find.byKey(const Key('rule_flow_primary_btn')), findsNothing);

      // Select Mindful Pause -> enters Step 2
      await tester.tap(find.byKey(const Key('method_card_mindfulPause')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rule_flow_primary_btn')), findsOneWidget);

      // Back button returns cleanly to Step 1
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('method_card_mindfulPause')), findsOneWidget);

      // Select Mindful Pause again and save
      await tester.tap(find.byKey(const Key('method_card_mindfulPause')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rule_flow_primary_btn')));
      await tester.pumpAndSettle();

      expect(savedRule, isNotNull);
      expect(savedRule!.method, LimitMethod.mindfulPause);
      expect(savedRule!.quickBlockEndMs, 0);
      expect(savedRule!.allowedMinutes, 0);
      expect(savedRule!.allowedLaunches, 0);
      expect(savedRule!.enabled, isTrue);
      expect(savedRule!.pausedUntilMs, 0);
    });
  });

  group('Part D - Website daily usage, Websites UI parity, Website groups & Group password protection', () {
    test('Per-day website usage returns only today websites ordered by usage and resets on a new day', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb = WellbeingService(prefs);

      final day1 = DateTime(2026, 12, 19, 14, 0);
      final day2 = DateTime(2026, 12, 20, 9, 0);

      // Start of day with no visits -> empty
      expect(await wb.getWebsiteUsageToday(now: day1), isEmpty);

      await wb.recordWebsiteUsageLocal('https://www.reddit.com/r/flutter', addSeconds: 180, addOpens: 2, now: day1);
      await wb.recordWebsiteUsageLocal('youtube.com', addSeconds: 900, addOpens: 5, now: day1);
      await wb.recordWebsiteUsageLocal('x.com', addSeconds: 45, addOpens: 1, now: day1);

      final day1List = await wb.getWebsiteUsageToday(now: day1);
      expect(day1List.map((e) => e.appName).toList(), ['youtube.com', 'reddit.com', 'x.com']);
      expect(day1List.first.usedMinutesToday, 15);
      expect(day1List.first.launchCount, 5);

      // New day -> zero unused websites from yesterday
      expect(await wb.getWebsiteUsageToday(now: day2), isEmpty);
    });

    test('buildTodayWebsiteItems includes today-used + ruled websites and partitionBlockedItems groups website rules', () {
      final todayUsage = [
        AppUsageInfo(
          packageName: 'web:youtube.com',
          appName: 'youtube.com',
          icon: Icons.language_rounded,
          usedMinutesToday: 25,
          usedSecondsToday: 1500,
          launchCount: 4,
        ),
        AppUsageInfo(
          packageName: 'web:reddit.com',
          appName: 'reddit.com',
          icon: Icons.language_rounded,
          usedMinutesToday: 10,
          usedSecondsToday: 600,
          launchCount: 2,
        ),
      ];
      final webRules = <String, AppLimitRule>{
        'web:youtube.com': const AppLimitRule(
          packageName: 'web:youtube.com',
          method: LimitMethod.useLimit,
          allowedMinutes: 30,
          groupId: 'grp_web_1',
          groupNumber: 1,
          sharedGroupCounter: true,
        ),
        'web:reddit.com': const AppLimitRule(
          packageName: 'web:reddit.com',
          method: LimitMethod.useLimit,
          allowedMinutes: 30,
          groupId: 'grp_web_1',
          groupNumber: 1,
          sharedGroupCounter: true,
        ),
        'web:news.ycombinator.com': const AppLimitRule(
          packageName: 'web:news.ycombinator.com',
          method: LimitMethod.mindfulPause,
          pauseSeconds: 5,
        ),
      };

      final catalog = buildTodayWebsiteItems(
        todayWebsiteUsage: todayUsage,
        websiteRules: webRules,
      );
      expect(catalog.length, 3);

      final usageByKey = {for (final w in catalog) w.packageName: w};
      final part = partitionBlockedItems(
        installedApps: catalog,
        rules: webRules,
        usageByPkg: usageByKey,
      );
      expect(part.groups.length, 1);
      expect(part.groups.first.isWebsiteGroup, isTrue);
      expect(part.groups.first.apps.map((a) => a.appName).toList(), ['youtube.com', 'reddit.com']);
      expect(part.individualApps.map((a) => a.appName).toList(), ['news.ycombinator.com']);
    });

    test('Group password hashes storage, verifies, exports/imports, and cleans up on group delete', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb = WellbeingService(prefs);

      expect(wb.hasGroupPassword('grp_1'), isFalse);
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'web:youtube.com',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_1',
        groupNumber: 1,
        sharedGroupCounter: true,
      ));
      await wb.setGroupPassword('grp_1', 'secret123');
      expect(wb.hasGroupPassword('grp_1'), isTrue);
      expect(wb.verifyGroupPassword('grp_1', 'wrong'), isFalse);
      expect(wb.verifyGroupPassword('grp_1', 'secret123'), isTrue);

      // Raw password must never be stored in plaintext
      final storedHash = wb.loadGroupPasswords()['grp_1']!;
      expect(storedHash.contains('secret123'), isFalse);
      expect(storedHash.length, 64);

      // Export & import preserves password protection for active group
      final exported = wb.exportUserSettings();
      SharedPreferences.setMockInitialValues({});
      final prefs2 = await SharedPreferences.getInstance();
      final wb2 = WellbeingService(prefs2);
      await wb2.importUserSettings(exported);
      expect(wb2.hasGroupPassword('grp_1'), isTrue);
      expect(wb2.verifyGroupPassword('grp_1', 'secret123'), isTrue);

      // Deleting the group removes its password
      await wb2.deleteGroupRules('grp_1');
      expect(wb2.hasGroupPassword('grp_1'), isFalse);
    });

    testWidgets('Websites tab shows today usage, website group card, 4th Set Password action, and locks group behind password', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb = _LocalWellbeingService(prefs);

      await wb.recordWebsiteUsageLocal('youtube.com', addSeconds: 1200, addOpens: 3);
      await wb.recordWebsiteUsageLocal('reddit.com', addSeconds: 600, addOpens: 2);
      await wb.recordWebsiteUsageLocal('x.com', addSeconds: 300, addOpens: 1);
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'web:youtube.com',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_web_1',
        groupNumber: 1,
        sharedGroupCounter: true,
      ), appName: 'youtube.com');
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'web:reddit.com',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_web_1',
        groupNumber: 1,
        sharedGroupCounter: true,
      ), appName: 'reddit.com');

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: WellbeingScreen(wellbeingService: wb),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Limits tab -> Websites segment
      await tester.tap(find.text('الحدود'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('limits_selector_websites')));
      await tester.pumpAndSettle();

      // Group card renders; grouped websites are strictly hidden outside the group,
      // while ungrouped websites (x.com) remain visible.
      expect(find.byKey(const Key('wellbeing_group_card_1')), findsOneWidget);
      expect(find.textContaining('2 مواقع'), findsOneWidget);
      expect(find.text('youtube.com'), findsNothing);
      expect(find.text('reddit.com'), findsNothing);
      expect(find.text('x.com'), findsOneWidget);

      // Tap group card -> opens Group Management Modal with NO whole-group pause/edit/delete
      // buttons, only password lock + per-member action menus.
      await tester.tap(find.byKey(const Key('wellbeing_group_card_1')));
      await tester.pumpAndSettle();
      expect(find.text('مواقع المجموعة 1'), findsOneWidget);
      expect(find.text('youtube.com'), findsOneWidget);
      expect(find.text('reddit.com'), findsOneWidget);
      expect(find.byKey(const Key('group_sheet_pause_btn')), findsNothing);
      expect(find.byKey(const Key('group_sheet_edit_btn')), findsNothing);
      expect(find.byKey(const Key('group_sheet_delete_btn')), findsNothing);
      expect(find.byKey(const Key('group_sheet_password_btn')), findsOneWidget);
      expect(find.byKey(const Key('group_member_menu_web:youtube.com')), findsOneWidget);
      expect(find.byKey(const Key('group_member_menu_web:reddit.com')), findsOneWidget);

      // Pause picker opened from a group member starts at 0 hr 0 min (never 30 min)
      await tester.tap(find.byKey(const Key('group_member_menu_web:youtube.com')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إيقاف القاعدة مؤقتاً'));
      await tester.pumpAndSettle();
      expect(find.text('إيقاف لمدة 0 د'), findsOneWidget);
      expect(find.text('إيقاف لمدة 30 د'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Re-open group sheet, tap password button and set '1234'
      await tester.tap(find.byKey(const Key('wellbeing_group_card_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group_sheet_password_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('group_password_input_field')), '1234');
      await tester.enterText(find.byKey(const Key('group_password_confirm_field')), '1234');
      await tester.tap(find.byKey(const Key('group_password_save_btn')));
      await tester.pumpAndSettle();
      expect(wb.hasGroupPassword('grp_web_1'), isTrue);

      // External pause control must be hidden once password-locked
      expect(find.byKey(const Key('wellbeing_group_pause_1')), findsNothing);

      // Re-tap group card -> must prompt for password instead of opening group sheet directly
      await tester.tap(find.byKey(const Key('wellbeing_group_card_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group_password_unlock_field')), findsOneWidget);
      expect(find.text('مواقع المجموعة 1'), findsNothing);

      // Wrong password rejected
      await tester.enterText(find.byKey(const Key('group_password_unlock_field')), '0000');
      await tester.tap(find.byKey(const Key('group_password_unlock_confirm_btn')));
      await tester.pumpAndSettle();
      expect(find.text('كلمة المرور غير صحيحة. حاول مرة أخرى.'), findsOneWidget);

      // Correct password unlocks and opens Group Management Modal
      await tester.enterText(find.byKey(const Key('group_password_unlock_field')), '1234');
      await tester.tap(find.byKey(const Key('group_password_unlock_confirm_btn')));
      await tester.pumpAndSettle();
      expect(find.text('مواقع المجموعة 1'), findsOneWidget);
    });

    testWidgets('Forgot password allows deleting group without password in Normal mode, but blocks deletion when Strict Block is active', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb = _LocalWellbeingService(prefs);

      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'web:youtube.com',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_web_1',
        groupNumber: 1,
        sharedGroupCounter: true,
      ), appName: 'youtube.com');
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'web:reddit.com',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_web_1',
        groupNumber: 1,
        sharedGroupCounter: true,
      ), appName: 'reddit.com');
      await wb.setGroupPassword('grp_web_1', '9876');

      // 1. Activate Strict Block -> Forgot password delete MUST be blocked
      await wb.activateStrictBlock(
        durationMinutes: 30,
        targets: const ['web:youtube.com', 'web:reddit.com'],
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: WellbeingScreen(wellbeingService: wb),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('الحدود'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('limits_selector_websites')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('wellbeing_group_card_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group_password_forgot_delete_btn')));
      await tester.pumpAndSettle();

      // Strict block error shown; group rules and password remain intact
      expect(find.textContaining('لا يمكن التعديل أو الإيقاف المؤقت أو الحذف'), findsWidgets);
      expect(wb.loadLimitRules().length, 2);
      expect(wb.hasGroupPassword('grp_web_1'), isTrue);

      // Close unlock sheet and clear Strict Block (normal mode)
      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pumpAndSettle();
      await prefs.remove('guest_mizan_strict_block_v1');

      // 2. Normal mode (Strict Block OFF) -> Forgot password delete succeeds without password
      await tester.tap(find.byKey(const Key('wellbeing_group_card_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group_password_forgot_delete_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group_forgot_delete_confirm_btn')));
      await tester.pumpAndSettle();

      expect(wb.loadLimitRules(), isEmpty);
      expect(wb.hasGroupPassword('grp_web_1'), isFalse);
      expect(find.byKey(const Key('wellbeing_group_card_1')), findsNothing);
    });
  });

  group('Part E - Group isolation, conflict prevention, search & member restoration', () {
    test('Data layer prevents overwriting grouped item with standalone rule or duplicating into another group', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb = _LocalWellbeingService(prefs);

      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'com.whatsapp',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_1',
        groupNumber: 1,
        sharedGroupCounter: true,
      ));
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'com.google.android.youtube',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_1',
        groupNumber: 1,
        sharedGroupCounter: true,
      ));

      expect(wb.isInGroup('com.whatsapp'), isTrue);
      expect(wb.groupNumberForItem('com.whatsapp'), 1);
      expect(wb.findGroupedConflicts(['com.whatsapp', 'com.gmail']), {'com.whatsapp': 1});

      // Attempt standalone overwrite -> rejected
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'com.whatsapp',
        method: LimitMethod.mindfulPause,
        pauseSeconds: 10,
      ));
      expect(wb.loadLimitRules()['com.whatsapp']!.groupId, 'grp_1');
      expect(wb.loadLimitRules()['com.whatsapp']!.method, LimitMethod.useLimit);

      // Attempt putting into a second group -> rejected
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'com.whatsapp',
        method: LimitMethod.useLimit,
        allowedMinutes: 15,
        groupId: 'grp_2',
        groupNumber: 2,
        sharedGroupCounter: true,
      ));
      expect(wb.loadLimitRules()['com.whatsapp']!.groupId, 'grp_1');

      // Attempt excluding grouped app -> rejected
      await wb.excludePackage('com.whatsapp');
      expect(wb.isPackageExcluded('com.whatsapp'), isFalse);
      expect(wb.isInGroup('com.whatsapp'), isTrue);

      // Removing member from group restores it out of the group
      await wb.removeItemFromGroup('grp_1', 'com.whatsapp');
      expect(wb.isInGroup('com.whatsapp'), isFalse);
      expect(wb.loadLimitRules().containsKey('com.whatsapp'), isFalse);
      expect(wb.isInGroup('com.google.android.youtube'), isTrue);
    });

    testWidgets('Apps & Websites group members are hidden outside, surface parent group on search, and return when removed', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb = _LocalWellbeingService(prefs);

      // Group 1 (Apps): YouTube + WhatsApp (Instagram stays ungrouped)
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'com.google.android.youtube',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_apps_1',
        groupNumber: 1,
        sharedGroupCounter: true,
      ), appName: 'YouTube');
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'com.whatsapp',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_apps_1',
        groupNumber: 1,
        sharedGroupCounter: true,
      ), appName: 'WhatsApp');

      // Group 2 (Websites): youtube.com + reddit.com (x.com stays ungrouped)
      await wb.recordWebsiteUsageLocal('youtube.com', addSeconds: 900, addOpens: 3);
      await wb.recordWebsiteUsageLocal('reddit.com', addSeconds: 600, addOpens: 2);
      await wb.recordWebsiteUsageLocal('x.com', addSeconds: 300, addOpens: 1);
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'web:youtube.com',
        method: LimitMethod.useLimit,
        allowedMinutes: 20,
        groupId: 'grp_web_2',
        groupNumber: 2,
        sharedGroupCounter: true,
      ), appName: 'youtube.com');
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'web:reddit.com',
        method: LimitMethod.useLimit,
        allowedMinutes: 20,
        groupId: 'grp_web_2',
        groupNumber: 2,
        sharedGroupCounter: true,
      ), appName: 'reddit.com');

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: WellbeingScreen(wellbeingService: wb),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Apps tab: Group 1 shown, YouTube & WhatsApp hidden outside, Instagram visible
      await tester.tap(find.text('الحدود'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('wellbeing_group_card_1')), findsOneWidget);
      expect(find.text('YouTube'), findsNothing);
      expect(find.text('WhatsApp'), findsNothing);
      expect(find.text('Instagram'), findsOneWidget);

      // Search for grouped app 'WhatsApp' -> shows Group 1 card ONLY, no standalone card
      await tester.enterText(find.byKey(const Key('limits_search_field')), 'WhatsApp');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('wellbeing_group_card_1')), findsOneWidget);
      expect(
        find.descendant(of: find.byType(Card), matching: find.text('WhatsApp')),
        findsNothing,
      );
      expect(find.text('Instagram'), findsNothing);

      // Clear search, open Group 1, remove WhatsApp -> WhatsApp returns to outer list
      await tester.enterText(find.byKey(const Key('limits_search_field')), '');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wellbeing_group_card_1')));
      await tester.pumpAndSettle();
      expect(find.text('WhatsApp'), findsOneWidget);
      await tester.tap(find.byKey(const Key('group_member_remove_com.whatsapp')));
      await tester.pumpAndSettle();
      expect(find.text('WhatsApp'), findsOneWidget);
      expect(find.text('YouTube'), findsNothing);

      // 2. Websites tab: Group 2 shown, youtube.com & reddit.com hidden outside, x.com visible
      await tester.tap(find.byKey(const Key('limits_selector_websites')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('wellbeing_group_card_2')), findsOneWidget);
      expect(find.text('youtube.com'), findsNothing);
      expect(find.text('reddit.com'), findsNothing);
      expect(find.text('x.com'), findsOneWidget);

      // Search/paste grouped website 'youtube.com' -> shows Group 2 card ONLY and hides Block URL button
      await tester.enterText(find.byKey(const Key('limits_search_field')), 'youtube.com');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('wellbeing_group_card_2')), findsOneWidget);
      expect(find.byKey(const Key('website_add_url_btn')), findsNothing);
      expect(
        find.descendant(of: find.byType(Card), matching: find.text('youtube.com')),
        findsNothing,
      );

      // Clear search, open Group 2, remove/delete members individually -> Group 2 auto-clears and items return to outer list
      await tester.enterText(find.byKey(const Key('limits_search_field')), '');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wellbeing_group_card_2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group_member_menu_web:youtube.com')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف القاعدة'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wellbeing_group_card_2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group_member_menu_web:reddit.com')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف القاعدة'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('wellbeing_group_card_2')), findsNothing);
      expect(find.text('youtube.com'), findsOneWidget);
      expect(find.text('reddit.com'), findsOneWidget);
    });

    test('Edge cases: legacy migration scrub on load, website variant normalization, and last-member auto-delete with password cleanup', () async {
      // 1. Pre-populate stale legacy standalone entries alongside a v3 group rule
      SharedPreferences.setMockInitialValues({
        'guest_mizan_app_limits_v2': '{"com.whatsapp":45,"com.gmail":20}',
        'guest_mizan_app_focus_locks_v2': ['com.whatsapp', 'com.gmail'],
        'guest_mizan_app_protection_modes': '{"com.whatsapp":"strictBlock","com.gmail":"mindfulPause"}',
        'guest_mizan_app_pause_seconds_v1': '{"com.whatsapp":10,"com.gmail":5}',
      });
      final prefs = await SharedPreferences.getInstance();
      final wb = _LocalWellbeingService(prefs);

      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'com.whatsapp',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_legacy',
        groupNumber: 1,
        sharedGroupCounter: true,
      ));
      // Simulate pre-existing stale legacy keys written before this update
      await prefs.setString('guest_mizan_app_limits_v2', '{"com.whatsapp":45,"com.gmail":20}');
      await prefs.setStringList('guest_mizan_app_focus_locks_v2', ['com.whatsapp', 'com.gmail']);

      // Running syncAllRulesToNative (called on app load) must scrub grouped item's stale standalone keys
      // while preserving ungrouped app's (com.gmail) legacy keys.
      await wb.syncAllRulesToNative();
      final exported = wb.exportUserSettings();
      expect((exported['appLimits'] as Map).containsKey('com.whatsapp'), isFalse);
      expect((exported['appLimits'] as Map)['com.gmail'], 20);
      expect((exported['focusLocks'] as List).contains('com.whatsapp'), isFalse);
      expect((exported['focusLocks'] as List).contains('com.gmail'), isTrue);

      // 3. Website normalization: variants cannot bypass isInGroup / findGroupedConflicts / saveLimitRule
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'web:example.com',
        method: LimitMethod.useLimit,
        allowedMinutes: 25,
        groupId: 'grp_web_norm',
        groupNumber: 2,
        sharedGroupCounter: true,
      ));
      await wb.setGroupPassword('grp_web_norm', '4321');

      for (final variant in [
        'example.com',
        'www.example.com',
        'm.example.com',
        'https://example.com/',
        'https://www.example.com/path?x=1',
        'web:www.example.com',
        'web:https://m.example.com/',
      ]) {
        expect(wb.isInGroup(variant), isTrue, reason: 'Variant bypassed isInGroup: $variant');
        expect(wb.groupNumberForItem(variant), 2, reason: 'Variant wrong groupNumber: $variant');
        expect(
          wb.findGroupedConflicts([variant]),
          {variant: 2},
          reason: 'Variant bypassed findGroupedConflicts: $variant',
        );
      }

      // Attempting standalone overwrite via a variant must also be rejected
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'web:www.example.com',
        method: LimitMethod.mindfulPause,
        pauseSeconds: 10,
      ));
      expect(wb.loadLimitRules()['web:example.com']!.groupId, 'grp_web_norm');
      expect(wb.loadLimitRules().containsKey('web:www.example.com'), isFalse);

      // 4. Empty group handling: removing the LAST item via removeItemFromGroup auto-deletes group + password
      await wb.removeItemFromGroup('grp_web_norm', 'www.example.com');
      expect(wb.loadLimitRules().containsKey('web:example.com'), isFalse);
      expect(wb.isInGroup('example.com'), isFalse);
      expect(wb.hasGroupPassword('grp_web_norm'), isFalse);

      // 5. Deleting a standalone rule or group permanently clears all v3 + legacy keys across fresh service reload
      await wb.saveLimit('com.test.del', 15);
      await wb.toggleFocusLock('com.test.del', true);
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'com.test.del',
        method: LimitMethod.useLimit,
        allowedMinutes: 15,
      ));
      await wb.deleteLimitRule('com.test.del');

      final wbReloaded = _LocalWellbeingService(prefs);
      expect(wbReloaded.loadLimitRules().containsKey('com.test.del'), isFalse);
      final expAfterDelete = wbReloaded.exportUserSettings();
      expect((expAfterDelete['appLimits'] as Map).containsKey('com.test.del'), isFalse);
      expect((expAfterDelete['focusLocks'] as List).contains('com.test.del'), isFalse);
    });
  });
}

class _LocalWellbeingService extends WellbeingService {
  _LocalWellbeingService(super.prefs);

  @override
  bool get isAndroidNative => false;
}
