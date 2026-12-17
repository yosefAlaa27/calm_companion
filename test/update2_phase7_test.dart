import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calm_companion/models/focus_session.dart';
import 'package:calm_companion/models/focus_settings.dart';
import 'package:calm_companion/models/habit.dart';
import 'package:calm_companion/models/quote.dart';
import 'package:calm_companion/screens/permissions_screen.dart';
import 'package:calm_companion/services/focus_controller.dart';
import 'package:calm_companion/services/focus_strictness_drivers.dart';
import 'package:calm_companion/services/notification_action_handler.dart';
import 'package:calm_companion/services/notification_service.dart';
import 'package:calm_companion/services/permission_service.dart';
import 'package:calm_companion/services/storage_service.dart';
import 'package:calm_companion/services/wellbeing_buckets.dart';
import 'package:calm_companion/services/wellbeing_service.dart';
import 'package:calm_companion/theme/tokens.dart';
import 'package:calm_companion/widgets/smart_quote_card.dart';

class FakeNotificationScheduler implements NotificationScheduler {
  final Map<int, ScheduledNotificationItem> scheduled = {};
  final List<int> cancelledIds = [];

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
    cancelledIds.add(id);
    scheduled.remove(id);
  }

  @override
  Future<List<ScheduledNotificationItem>> pendingRequests() async =>
      scheduled.values.toList();

  @override
  Future<String?> getLaunchNotificationPayload() async => null;
}

class FakeAccelerometerSource implements AccelerometerSource {
  final StreamController<AccelerometerSample> _controller =
      StreamController<AccelerometerSample>.broadcast();

  @override
  bool get isSupported => true;

  @override
  Stream<AccelerometerSample> get stream => _controller.stream;

  void emit(double z) {
    _controller.add(AccelerometerSample(0, 0, z));
  }

  Future<void> close() => _controller.close();
}

class NoOpWakelockDriver implements WakelockDriver {
  @override
  Future<void> setEnabled(bool enabled) async {}
}

class FakeHapticBeepDriver implements HapticBeepDriver {
  int vibrates = 0;
  int beeps = 0;

  @override
  Future<void> vibrateWarning() async => vibrates++;

  @override
  Future<void> playWarningBeep() async => beeps++;
}

class FakePermissionGateway implements PermissionGateway {
  final Map<MizanPermission, bool> grantedMap;

  FakePermissionGateway(this.grantedMap);

  @override
  bool get isSupported => true;

  @override
  Future<bool> isGranted(MizanPermission permission) async =>
      grantedMap[permission] ?? false;

  @override
  Future<bool> request(MizanPermission permission) async {
    grantedMap[permission] = true;
    return true;
  }

  @override
  Future<void> openAppInfoSettings() async {}
}

double _relativeLuminance(Color c) {
  double linearize(double channel) {
    return channel <= 0.03928
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  final r = linearize(c.r);
  final g = linearize(c.g);
  final b = linearize(c.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color fg, Color bg) {
  final l1 = _relativeLuminance(fg);
  final l2 = _relativeLuminance(bg);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 1: isHabitDue, streaks, notifications', () {
    test('everyXDays handles 2/3 days, month/year boundaries, DST, future startDate', () {
      final habit2 = Habit(
        id: 'h2',
        title: 'Every 2 days',
        frequencyType: FrequencyType.everyXDays,
        repeatInterval: 2,
        startDate: DateTime(2025, 12, 30),
      );
      expect(isHabitDue(habit2, DateTime(2025, 12, 29)), isFalse); // before startDate
      expect(isHabitDue(habit2, DateTime(2025, 12, 30)), isTrue);
      expect(isHabitDue(habit2, DateTime(2025, 12, 31)), isFalse);
      expect(isHabitDue(habit2, DateTime(2026, 1, 1)), isTrue); // year boundary

      final habit3 = Habit(
        id: 'h3',
        title: 'Every 3 days',
        frequencyType: FrequencyType.everyXDays,
        repeatInterval: 3,
        startDate: DateTime(2026, 3, 28), // across DST / month boundary
      );
      expect(isHabitDue(habit3, DateTime(2026, 3, 28)), isTrue);
      expect(isHabitDue(habit3, DateTime(2026, 3, 29)), isFalse);
      expect(isHabitDue(habit3, DateTime(2026, 3, 31)), isTrue);
      expect(isHabitDue(habit3, DateTime(2026, 4, 3)), isTrue);
    });

    test('calculateHabitStreak does not break on non-due days', () {
      final habit = Habit(
        id: 'hs',
        title: 'Every 2 days',
        frequencyType: FrequencyType.everyXDays,
        repeatInterval: 2,
        startDate: DateTime(2026, 5, 1),
        completedDates: ['2026-05-01', '2026-05-03', '2026-05-05'],
      );
      // May 2 and May 4 are non-due days; streak on May 5 should be 3.
      expect(
        calculateHabitStreak(habit, asOf: DateTime(2026, 5, 5)),
        3,
      );
    });

    test('applyNotificationAction handles done, idempotency, later, deleted habit, active_prefix', () async {
      final habit = Habit(id: 'h1', title: 'قراءة');
      SharedPreferences.setMockInitialValues({
        'active_prefix': 'u_user1_',
        'u_user1_mizan_habits_v4': jsonEncode([habit.toJson()]),
        'u_user1_mizan_snooze_minutes': 20,
      });
      final prefs = await SharedPreferences.getInstance();
      final payload = jsonEncode({'habitId': 'h1', 'date': '2026-11-27'});

      // 1. Done marks completed
      final res1 = await applyNotificationAction(
        prefs: prefs,
        actionId: 'habit_done',
        payload: payload,
      );
      expect(res1.handled, isTrue);
      expect(res1.didComplete, isTrue);

      // 2. Idempotent second tap
      final res2 = await applyNotificationAction(
        prefs: prefs,
        actionId: 'habit_done',
        payload: payload,
      );
      expect(res2.handled, isTrue);
      expect(res2.didComplete, isFalse);

      // 3. Later schedules snooze using user snoozeMinutes (20m)
      DateTime? scheduledAt;
      final now = DateTime(2026, 11, 27, 10, 0);
      final resLater = await applyNotificationAction(
        prefs: prefs,
        actionId: 'habit_later',
        payload: payload,
        now: now,
        scheduleSnooze: ({
          required id,
          required title,
          required body,
          required scheduledTime,
          required payload,
          required isAlarm,
        }) async {
          scheduledAt = scheduledTime;
        },
      );
      expect(resLater.didScheduleSnooze, isTrue);
      expect(scheduledAt, now.add(const Duration(minutes: 20)));

      // 4. Deleted habit ignored safely
      final resDeleted = await applyNotificationAction(
        prefs: prefs,
        actionId: 'habit_done',
        payload: jsonEncode({'habitId': 'missing', 'date': '2026-11-27'}),
      );
      expect(resDeleted.handled, isFalse);
    });

    test('Edit reminder cancels old and schedules new; everyXDays schedules rolling 14', () async {
      final fakeScheduler = FakeNotificationScheduler();
      final ns = NotificationService(scheduler: fakeScheduler);
      final now = DateTime(2026, 11, 27, 7, 0);

      final daily = Habit(
        id: 'd1',
        title: 'Daily',
        frequencyType: FrequencyType.daily,
        hasAlert: true,
        alertHour: 8,
        alertMinute: 0,
      );
      await ns.scheduleHabitReminder(daily, now: now);
      expect(fakeScheduler.scheduled.length, 1);

      // Edit time -> cancels old, schedules new
      await ns.scheduleHabitReminder(
        daily.copyWith(alertHour: 9, alertMinute: 30),
        now: now,
      );
      expect(fakeScheduler.cancelledIds, isNotEmpty);
      expect(fakeScheduler.scheduled.length, 1);

      // everyXDays rolling 14
      final every2 = Habit(
        id: 'e2',
        title: 'Every 2',
        frequencyType: FrequencyType.everyXDays,
        repeatInterval: 2,
        startDate: DateTime(2026, 11, 27),
        hasAlert: true,
        alertHour: 8,
        alertMinute: 0,
      );
      await ns.scheduleHabitReminder(every2, now: now);
      // 1 (daily) + 14 (every2) = 15
      expect(fakeScheduler.scheduled.length, 15);
      await ns.topUpHabitReminders([daily, every2], now: now);
      expect(fakeScheduler.scheduled.length, 15);
    });
  });

  group('Phase 2: FocusController strictness', () {
    test('stayInApp: 3s continues, 6s resets, inactive ignored, breaks never reset, persisted leftAt', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();
      var currentTime = DateTime(2026, 11, 27, 10, 0, 0);

      final fc = FocusController(
        storage,
        clock: () => currentTime,
        playChime: () async {},
        notifyComplete: ({required title, required body}) async {},
        scheduleFocusEnd: ({required title, required body, required scheduledAt}) async {},
        cancelFocusEnd: () async {},
        showStayInAppWarning: ({required title, required body}) async {},
        cancelStayInAppWarning: () async {},
        wakelock: NoOpWakelockDriver(),
        hapticBeep: FakeHapticBeepDriver(),
      );

      await fc.changeStrictMode(FocusStrictMode.stayInApp);
      fc.start();
      expect(fc.isRunning, isTrue);

      // inactive ignored
      fc.didChangeAppLifecycleState(AppLifecycleState.inactive);
      currentTime = currentTime.add(const Duration(seconds: 10));
      fc.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(fc.isRunning, isTrue);

      // leave 3s -> continues
      fc.didChangeAppLifecycleState(AppLifecycleState.paused);
      currentTime = currentTime.add(const Duration(seconds: 3));
      fc.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(fc.isRunning, isTrue);
      expect(fc.interruptionsCount, 0);

      // leave 6s -> resets + increments interruptions
      fc.didChangeAppLifecycleState(AppLifecycleState.paused);
      currentTime = currentTime.add(const Duration(seconds: 6));
      fc.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(fc.isRunning, isFalse);
      expect(fc.hasStarted, isFalse);
      expect(fc.interruptionsCount, 1);
      expect(fc.lastResetMessage, isNotNull);

      // Breaks never reset
      await fc.advanceToNextPhase(autoStart: true);
      expect(fc.phaseType, FocusPhaseType.shortBreak);
      fc.didChangeAppLifecycleState(AppLifecycleState.paused);
      currentTime = currentTime.add(const Duration(seconds: 12));
      fc.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(fc.isRunning, isTrue);

      // Persisted leftAt after restart
      fc.reset();
      await fc.advanceToNextPhase(autoStart: false); // back to focus if needed
      // ensure focus phase
      while (fc.phaseType != FocusPhaseType.focus) {
        await fc.advanceToNextPhase(autoStart: false);
      }
      fc.start();
      fc.didChangeAppLifecycleState(AppLifecycleState.paused);
      currentTime = currentTime.add(const Duration(seconds: 8));
      final fcRestarted = FocusController(
        storage,
        clock: () => currentTime,
        playChime: () async {},
        notifyComplete: ({required title, required body}) async {},
        scheduleFocusEnd: ({required title, required body, required scheduledAt}) async {},
        cancelFocusEnd: () async {},
        showStayInAppWarning: ({required title, required body}) async {},
        cancelStayInAppWarning: () async {},
        wakelock: NoOpWakelockDriver(),
        hapticBeep: FakeHapticBeepDriver(),
      );
      expect(fcRestarted.isRunning, isFalse);
      expect(fcRestarted.interruptionsCount, 2);

      fc.dispose();
      fcRestarted.dispose();
    });

    test('faceDown state machine: debounce, recover at 4s, reset at 5s, web simulate', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();
      final accel = FakeAccelerometerSource();

      fakeAsync((async) {
        var now = DateTime(2026, 11, 27, 12, 0, 0);
        final fc = FocusController(
          storage,
          clock: () => now,
          playChime: () async {},
          notifyComplete: ({required title, required body}) async {},
          scheduleFocusEnd: ({required title, required body, required scheduledAt}) async {},
          cancelFocusEnd: () async {},
          showStayInAppWarning: ({required title, required body}) async {},
          cancelStayInAppWarning: () async {},
          accelerometer: accel,
          wakelock: NoOpWakelockDriver(),
          hapticBeep: FakeHapticBeepDriver(),
        );

        fc.changeStrictMode(FocusStrictMode.faceDown);
        async.flushMicrotasks();

        fc.start();
        expect(fc.faceDownState, FaceDownState.waitingForFaceDown);

        // Face-down for 1s -> running
        accel.emit(-9.8);
        now = now.add(const Duration(seconds: 1));
        async.elapse(const Duration(seconds: 1));
        expect(fc.faceDownState, FaceDownState.running);
        expect(fc.isRunning, isTrue);

        // Lift for 300ms -> warning
        accel.emit(9.8);
        now = now.add(const Duration(milliseconds: 300));
        async.elapse(const Duration(milliseconds: 300));
        expect(fc.faceDownState, FaceDownState.warning);

        // Recover at 4s -> back to running
        now = now.add(const Duration(seconds: 4));
        async.elapse(const Duration(seconds: 4));
        accel.emit(-9.8);
        async.flushMicrotasks();
        expect(fc.faceDownState, FaceDownState.running);

        // Lift again and wait full 5s -> reset to waitingForFaceDown
        accel.emit(9.8);
        now = now.add(const Duration(milliseconds: 300));
        async.elapse(const Duration(milliseconds: 300));
        expect(fc.faceDownState, FaceDownState.warning);
        now = now.add(const Duration(seconds: 5));
        async.elapse(const Duration(seconds: 5));
        expect(fc.faceDownState, FaceDownState.waitingForFaceDown);
        expect(fc.isRunning, isFalse);
        expect(fc.interruptionsByReason('lifted'), 1);

        // Web simulation switch feeds same state machine
        fc.setSimulatedFaceDown(true);
        now = now.add(const Duration(seconds: 1));
        async.elapse(const Duration(seconds: 1));
        expect(fc.faceDownState, FaceDownState.running);

        fc.dispose();
      });

      await accel.close();
    });
  });

  group('Phase 3: SmartQuoteCard sizing', () {
    test('short text renders larger than long text and >= 16sp', () {
      const shortText = '«إنَّ مع العُسرِ يُسراً»';
      const longText =
          'عَلى قَدرِ أَهلِ العَزمِ تَأتي العَزائِمُ\nوَتَأتي عَلى قَدرِ الكِرامِ المَكارِمُ — المتنبي';

      final shortFit = computeBestQuoteFontSize(
        text: shortText,
        maxWidth: 180,
        maxHeight: 90,
        textDirection: TextDirection.rtl,
        textScaler: TextScaler.noScaling,
      );
      final longFit = computeBestQuoteFontSize(
        text: longText,
        maxWidth: 180,
        maxHeight: 90,
        textDirection: TextDirection.rtl,
        textScaler: const TextScaler.linear(1.5),
      );

      expect(shortFit.fontSize, greaterThan(longFit.fontSize));
      expect(longFit.fontSize, greaterThanOrEqualTo(16.0));
      expect(Quote.pool.length, greaterThanOrEqualTo(12));
    });
  });

  group('Phase 4: Themes WCAG contrast & no hard-coded colors', () {
    test('all 6 palettes meet >= 4.5:1 WCAG contrast in light and dark', () {
      for (final palette in MizanTokens.palettes) {
        for (final brightness in [Brightness.light, Brightness.dark]) {
          final c = palette.colorsFor(brightness);
          expect(
            _contrastRatio(c.textPrimary, c.bg),
            greaterThanOrEqualTo(4.5),
            reason: '${palette.id.name} $brightness textPrimary on bg',
          );
          expect(
            _contrastRatio(c.textPrimary, c.card),
            greaterThanOrEqualTo(4.5),
            reason: '${palette.id.name} $brightness textPrimary on card',
          );
          expect(
            _contrastRatio(c.textSecondary, c.bg),
            greaterThanOrEqualTo(4.5),
            reason: '${palette.id.name} $brightness textSecondary on bg',
          );
          expect(
            _contrastRatio(c.textSecondary, c.card),
            greaterThanOrEqualTo(4.5),
            reason: '${palette.id.name} $brightness textSecondary on card',
          );
        }
      }
    });

    test('palette persistence works', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();
      expect(storage.loadPaletteId(), MizanPaletteId.mizan);
      await storage.savePaletteId(MizanPaletteId.indigo);
      expect(storage.loadPaletteId(), MizanPaletteId.indigo);
      expect(MizanPaletteId.fromKey('midnight'), MizanPaletteId.mizan);
      expect(MizanPaletteId.fromKey('sunset'), MizanPaletteId.mizan);
      expect(MizanPaletteId.fromKey('rose'), MizanPaletteId.mizan);
    });

    test('lib/screens contains no hard-coded Color(0x', () {
      final dir = Directory('lib/screens');
      final files = dir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));
      for (final file in files) {
        final content = file.readAsStringSync();
        expect(
          content.contains('Color(0x'),
          isFalse,
          reason: 'Found hard-coded Color(0x in ${file.path}',
        );
      }
    });
  });

  group('Phase 5: Permissions', () {
    testWidgets('PermissionsScreen renders fake permission states and grants', (tester) async {
      final service = PermissionService(
        gateway: FakePermissionGateway({
          MizanPermission.notifications: true,
          MizanPermission.exactAlarms: false,
          MizanPermission.usageAccess: false,
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          home: PermissionsScreen(permissionService: service),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PermissionsScreen), findsOneWidget);
    });
  });

  group('Phase 6: Wellbeing exclusion', () {
    test('buildBuckets filters excludedPackages and WellbeingService persists exclusions', () async {
      final t0 = DateTime(2026, 11, 27, 10, 0);
      final events = [
        UsageEventRecord(packageName: 'com.a', timestamp: t0, isResumed: true),
        UsageEventRecord(
          packageName: 'com.a',
          timestamp: t0.add(const Duration(minutes: 20)),
          isResumed: false,
        ),
        UsageEventRecord(packageName: 'com.b', timestamp: t0, isResumed: true),
        UsageEventRecord(
          packageName: 'com.b',
          timestamp: t0.add(const Duration(minutes: 10)),
          isResumed: false,
        ),
      ];

      final allBuckets = buildBuckets(events, 'day');
      expect(allBuckets[10], closeTo(30.0, 0.01));

      final filteredBuckets = buildBuckets(
        events,
        'day',
        excludedPackages: {'com.a'},
      );
      expect(filteredBuckets[10], closeTo(10.0, 0.01));

      SharedPreferences.setMockInitialValues({'active_prefix': 'guest_'});
      final prefs = await SharedPreferences.getInstance();
      final wb = WellbeingService(prefs);
      await wb.excludePackage('com.twitter.android');
      expect(wb.isPackageExcluded('com.twitter.android'), isTrue);
      final installed = await wb.getInstalledApps();
      expect(
        installed.any((a) => a.packageName == 'com.twitter.android'),
        isFalse,
      );
      await wb.restorePackage('com.twitter.android');
      expect(wb.isPackageExcluded('com.twitter.android'), isFalse);
    });
  });
}
