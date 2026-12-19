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
}
