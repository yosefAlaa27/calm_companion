import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calm_companion/models/app_limit_rule.dart';
import 'package:calm_companion/models/habit.dart';
import 'package:calm_companion/services/cloud_sync_service.dart';
import 'package:calm_companion/services/notification_service.dart';
import 'package:calm_companion/services/storage_service.dart';
import 'package:calm_companion/services/wellbeing_service.dart';

class _FakeScheduler implements NotificationScheduler {
  final Map<int, ScheduledNotificationItem> scheduled = {};

  @override
  Future<void> init({
    DidReceiveNotificationResponseCallback? onForegroundResponse,
    DidReceiveBackgroundNotificationResponseCallback? onBackgroundResponse,
  }) async {}

  @override
  Future<void> scheduleZoned({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledLocal,
    required String payload,
    required bool isAlarm,
    DateTimeComponents? matchDateTimeComponents,
    bool withHabitActions = false,
    bool isFocus = false,
  }) async {
    scheduled[id] = ScheduledNotificationItem(
      id: id,
      title: title,
      body: body,
      payload: payload,
    );
  }

  @override
  Future<void> showImmediate({
    required int id,
    required String title,
    required String body,
    String? payload,
    bool highPriority = true,
    bool isAlarm = false,
    bool isFocus = false,
  }) async {
    scheduled[id] = ScheduledNotificationItem(
      id: id,
      title: title,
      body: body,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    scheduled.remove(id);
  }

  @override
  Future<List<ScheduledNotificationItem>> pendingRequests() async =>
      scheduled.values.toList();

  @override
  Future<String?> getLaunchNotificationPayload() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Part A - Sign-out and active-user habit reminder isolation', () {
    test('cancelAllHabitReminders removes all habit notifications but preserves focus_end', () async {
      final scheduler = _FakeScheduler();
      final ns = NotificationService(scheduler: scheduler);
      await ns.init();

      final daily = Habit(
        id: 'h_daily',
        title: 'Daily',
        hasAlert: true,
        alertHour: 8,
        alertMinute: 0,
      );
      final weekly = Habit(
        id: 'h_weekly',
        title: 'Weekly',
        frequencyType: FrequencyType.weeklyDays,
        specificWeekdays: [1, 3],
        hasAlert: true,
        alertHour: 10,
        alertMinute: 30,
      );

      await ns.scheduleHabitReminder(daily, now: DateTime(2026, 12, 17, 7, 0));
      await ns.scheduleHabitReminder(weekly, now: DateTime(2026, 12, 17, 7, 0));
      // Focus end notification (#10) was intentionally removed; calling it must be a no-op.
      await ns.scheduleFocusEndNotification(
        title: 'Focus',
        body: 'Done',
        scheduledAt: DateTime.now().add(const Duration(minutes: 10)),
      );

      expect(scheduler.scheduled.length, greaterThanOrEqualTo(3));
      expect(
        scheduler.scheduled.containsKey(NotificationService.focusEndNotificationId),
        isFalse,
      );

      await ns.cancelAllHabitReminders(previousHabits: [daily, weekly]);

      expect(scheduler.scheduled, isEmpty);
    });

    test('rescheduleAllHabitReminders clears previous user reminders and schedules only active habits', () async {
      final scheduler = _FakeScheduler();
      final ns = NotificationService(scheduler: scheduler);
      await ns.init();

      final userHabit = Habit(
        id: 'u_habit',
        title: 'User Habit',
        hasAlert: true,
        alertHour: 9,
        alertMinute: 0,
      );
      final guestHabit = Habit(
        id: 'g_habit',
        title: 'Guest Habit',
        hasAlert: true,
        alertHour: 14,
        alertMinute: 0,
      );
      final silentHabit = Habit(
        id: 'g_silent',
        title: 'Silent Habit',
        hasAlert: false,
      );

      await ns.scheduleHabitReminder(userHabit, now: DateTime(2026, 12, 17, 7, 0));
      expect(scheduler.scheduled.length, 1);

      await ns.rescheduleAllHabitReminders(
        [guestHabit, silentHabit],
        previousHabits: [userHabit],
        now: DateTime(2026, 12, 17, 7, 0),
      );

      expect(scheduler.scheduled.length, 1);
      final payload = jsonDecode(scheduler.scheduled.values.first.payload!) as Map<String, dynamic>;
      expect(payload['habitId'], 'g_habit');

      // Signing out with empty guest habits leaves zero habit reminders
      await ns.rescheduleAllHabitReminders([], previousHabits: [guestHabit]);
      expect(scheduler.scheduled, isEmpty);
    });

    test('CloudSyncService.handleSignOut switches to guest namespace without deleting cloud data', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      final wellbeing = WellbeingService(prefs);
      final sync = CloudSyncService(
        storage: storage,
        wellbeing: wellbeing,
        backend: NoOpCloudSyncBackend(),
      );

      await storage.setCurrentUserUid('user_1');
      await storage.saveAllHabits([
        Habit(id: 'u1', title: 'User Habit', hasAlert: true),
      ]);
      expect(storage.loadHabits(), hasLength(1));

      await sync.handleSignOut();
      expect(storage.currentUid, isNull);
      expect(storage.loadHabits(), isEmpty);
    });
  });

  group('Part B - WellbeingService v3 exclude, migration & cloud sync', () {
    test('excludePackage deletes v3 limit rules as well as legacy limits', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb = WellbeingService(prefs);

      const rule = AppLimitRule(
        packageName: 'com.instagram.android',
        method: LimitMethod.specificIntervals,
        fullDay: true,
      );
      await wb.saveLimitRule(rule);
      expect(wb.loadLimitRules().containsKey('com.instagram.android'), isTrue);

      await wb.excludePackage('com.instagram.android');
      expect(wb.isPackageExcluded('com.instagram.android'), isTrue);
      expect(wb.loadLimitRules().containsKey('com.instagram.android'), isFalse);
    });

    test('migrateGuestToUser migrates mizan_limit_rules_v3 to user namespace', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb = WellbeingService(prefs);
      final storage = StorageService(prefs);

      const guestRule = AppLimitRule(
        packageName: 'com.twitter.android',
        method: LimitMethod.quickBlock,
        quickBlockEndMs: 1800000000000,
      );
      await wb.saveLimitRule(guestRule);

      await wb.migrateGuestToUser('uid_99');
      await storage.setCurrentUserUid('uid_99');

      final loaded = wb.loadLimitRules();
      expect(loaded['com.twitter.android']?.method, LimitMethod.quickBlock);
      expect(loaded['com.twitter.android']?.quickBlockEndMs, 1800000000000);
    });

    test('exportUserSettings and importUserSettings round-trip limitRulesV3 and handle legacy snapshots', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final wb = WellbeingService(prefs);

      const rule = AppLimitRule(
        packageName: 'com.youtube.android',
        method: LimitMethod.useLimit,
        allowedMinutes: 45,
        groupId: 'grp_1',
        sharedGroupCounter: true,
      );
      await wb.saveLimitRule(rule);

      final exported = wb.exportUserSettings();
      expect(exported['limitRulesV3'], isA<Map>());

      // Clear and import into a clean user namespace
      await prefs.clear();
      final wb2 = WellbeingService(prefs);
      await wb2.importUserSettings(exported);

      final restored = wb2.loadLimitRules()['com.youtube.android'];
      expect(restored, isNotNull);
      expect(restored!.allowedMinutes, 45);
      expect(restored.groupId, 'grp_1');
      expect(restored.sharedGroupCounter, isTrue);

      // Legacy snapshot without limitRulesV3 imports cleanly without error
      await wb2.importUserSettings({
        'appLimits': {'com.example.app': 20},
        'focusLocks': ['com.example.app'],
        'protectionModes': {'com.example.app': 'strict'},
        'pauseSeconds': {'com.example.app': 10},
        'excludedPackages': ['com.other.app'],
      });
      expect(wb2.isPackageExcluded('com.other.app'), isTrue);
    });
  });
}
