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

  group('Part C - Deleted groups never resurrect (online, offline, restart, logout/login)', () {
    test('Online delete -> cold start sync (>15m later) keeps group permanently gone', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final backend = _InMemoryCloudBackend();
      final storage = StorageService(prefs);
      final wb = _NoNativeWellbeingService(prefs);
      final sync = CloudSyncService(storage: storage, wellbeing: wb, backend: backend);
      sync.attachAutoPush();

      await storage.setCurrentUserUid('u_test');
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'com.whatsapp',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_1',
        groupNumber: 1,
        sharedGroupCounter: true,
      ));
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'com.youtube',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_1',
        groupNumber: 1,
        sharedGroupCounter: true,
      ));
      await sync.pushCurrentUserSnapshot();
      expect((backend.docs['u_test']!['wellbeing']['limitRulesV3'] as Map).length, 2);

      // Delete group online -> full overwrite removes keys from server + writes tombstone
      await wb.deleteGroupRules('grp_1');
      await sync.pushCurrentUserSnapshot();
      expect(wb.loadLimitRules(), isEmpty);
      expect((backend.docs['u_test']!['wellbeing']['limitRulesV3'] as Map), isEmpty);
      expect(wb.loadDeletedGroupTombstones().containsKey('grp_1'), isTrue);

      // Simulate app closed >15m -> fresh process cold start calls syncOnSignIn
      final storage2 = StorageService(prefs);
      final wb2 = _NoNativeWellbeingService(prefs);
      final sync2 = CloudSyncService(storage: storage2, wellbeing: wb2, backend: backend);
      await sync2.syncOnSignIn('u_test');

      expect(wb2.loadLimitRules(), isEmpty);
    });

    test('Offline delete -> reopen online heals stale server snapshot via tombstones and never resurrects group', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final backend = _InMemoryCloudBackend();
      final storage = StorageService(prefs);
      final wb = _NoNativeWellbeingService(prefs);
      final sync = CloudSyncService(storage: storage, wellbeing: wb, backend: backend);

      await storage.setCurrentUserUid('u_offline');
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'web:youtube.com',
        method: LimitMethod.useLimit,
        allowedMinutes: 20,
        groupId: 'grp_ghost',
        groupNumber: 1,
        sharedGroupCounter: true,
      ));
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'web:reddit.com',
        method: LimitMethod.useLimit,
        allowedMinutes: 20,
        groupId: 'grp_ghost',
        groupNumber: 1,
        sharedGroupCounter: true,
      ));
      await wb.setGroupPassword('grp_ghost', '1234');
      await sync.pushCurrentUserSnapshot();

      // Go offline: server still has grp_ghost, user deletes grp_ghost locally
      backend.offline = true;
      await wb.deleteGroupRules('grp_ghost');
      await sync.pushCurrentUserSnapshot(); // fails silently (offline)
      expect((backend.docs['u_offline']!['wellbeing']['limitRulesV3'] as Map).length, 2);
      expect(wb.loadLimitRules(), isEmpty);

      // Reconnect & simulate cold start (>15m later) -> tombstones MUST suppress server's stale grp_ghost
      // AND push the healed snapshot back to the server!
      backend.offline = false;
      final wb2 = _NoNativeWellbeingService(prefs);
      final sync2 = CloudSyncService(storage: StorageService(prefs), wellbeing: wb2, backend: backend);
      await sync2.syncOnSignIn('u_offline');

      expect(wb2.loadLimitRules(), isEmpty);
      expect(wb2.hasGroupPassword('grp_ghost'), isFalse);
      expect((backend.docs['u_offline']!['wellbeing']['limitRulesV3'] as Map), isEmpty);
    });

    test('Logout clears all local user data and stops blocking while keeping server data; re-login restores only valid groups', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final backend = _InMemoryCloudBackend();
      final storage = StorageService(prefs);
      final wb = _NoNativeWellbeingService(prefs);
      final sync = CloudSyncService(storage: storage, wellbeing: wb, backend: backend);

      await storage.setCurrentUserUid('u_auth');
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'com.whatsapp',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_keep',
        groupNumber: 1,
        sharedGroupCounter: true,
      ));
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'com.instagram',
        method: LimitMethod.useLimit,
        allowedMinutes: 30,
        groupId: 'grp_keep',
        groupNumber: 1,
        sharedGroupCounter: true,
      ));
      await wb.saveLimitRule(const AppLimitRule(
        packageName: 'com.tiktok',
        method: LimitMethod.useLimit,
        allowedMinutes: 15,
        groupId: 'grp_del',
        groupNumber: 2,
        sharedGroupCounter: true,
      ));
      await sync.pushCurrentUserSnapshot();

      // Delete grp_del before logout
      await wb.deleteGroupRules('grp_del');
      await sync.pushCurrentUserSnapshot();

      // Logout -> clears ALL u_auth_* local keys + calls clearAllNativeRules, keeps server snapshot intact
      await sync.handleSignOut();
      expect(wb.clearedNativeCount, 1);
      expect(storage.currentUid, isNull);
      expect(prefs.getKeys().where((k) => k.startsWith('u_u_auth_')), isEmpty);
      expect(backend.docs['u_auth'], isNotNull);

      // Re-login -> restores grp_keep ONLY; grp_del stays permanently deleted
      await sync.syncOnSignIn('u_auth');
      final restored = wb.loadLimitRules();
      expect(restored.keys.toSet(), {'com.whatsapp', 'com.instagram'});
      expect(restored.containsKey('com.tiktok'), isFalse);
    });
  });
}

class _InMemoryCloudBackend implements CloudSyncBackend {
  final Map<String, Map<String, dynamic>> docs = {};
  bool offline = false;

  @override
  Future<void> init() async {}

  @override
  Future<Map<String, dynamic>?> fetchUserSnapshot(String uid) async {
    if (offline) throw Exception('offline');
    final raw = docs[uid];
    if (raw == null) return null;
    return jsonDecode(jsonEncode(raw)) as Map<String, dynamic>;
  }

  @override
  Future<void> saveUserSnapshot(String uid, Map<String, dynamic> data) async {
    if (offline) throw Exception('offline');
    // Matches full document overwrite `.set(data)` (NOT merge: true)
    docs[uid] = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
  }
}

class _NoNativeWellbeingService extends WellbeingService {
  int clearedNativeCount = 0;

  _NoNativeWellbeingService(super.prefs);

  @override
  bool get isAndroidNative => false;

  @override
  Future<void> clearAllNativeRules() async {
    clearedNativeCount++;
  }
}
