import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/habit.dart';
import 'notification_action_handler.dart';

/// Top-level background isolate callback for Android notification action buttons.
@pragma('vm:entry-point')
Future<void> onDidReceiveBackgroundNotificationResponse(
  NotificationResponse response,
) async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  await NotificationService.instance.ensureTimezoneInitialized();
  await applyNotificationAction(
    prefs: prefs,
    actionId: response.actionId,
    payload: response.payload,
    notificationId: response.id,
    cancelNotification: (id) => NotificationService.instance.cancelById(id),
    scheduleSnooze: ({
      required id,
      required title,
      required body,
      required scheduledTime,
      required payload,
      required isAlarm,
    }) =>
        NotificationService.instance.scheduleOneShotReminder(
      id: id,
      title: title,
      body: body,
      scheduledTime: scheduledTime,
      payload: payload,
      isAlarm: isAlarm,
    ),
  );
}

class ScheduledNotificationItem {
  final int id;
  final String? title;
  final String? body;
  final String? payload;

  const ScheduledNotificationItem({
    required this.id,
    this.title,
    this.body,
    this.payload,
  });
}

abstract class NotificationScheduler {
  Future<void> init({
    DidReceiveNotificationResponseCallback? onForegroundResponse,
    DidReceiveBackgroundNotificationResponseCallback? onBackgroundResponse,
  });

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
  });

  Future<void> showImmediate({
    required int id,
    required String title,
    required String body,
    String? payload,
    bool highPriority = true,
    bool isAlarm = false,
    bool isFocus = false,
  });

  Future<void> cancel(int id);

  Future<List<ScheduledNotificationItem>> pendingRequests();

  Future<String?> getLaunchNotificationPayload() async => null;
}

class WebNoOpNotificationScheduler implements NotificationScheduler {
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
  }) async {}

  @override
  Future<void> showImmediate({
    required int id,
    required String title,
    required String body,
    String? payload,
    bool highPriority = true,
    bool isAlarm = false,
    bool isFocus = false,
  }) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<List<ScheduledNotificationItem>> pendingRequests() async => const [];

  @override
  Future<String?> getLaunchNotificationPayload() async => null;
}

class AndroidNotificationScheduler implements NotificationScheduler {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String channelStandardId = 'mizan_habit_reminders';
  static const String channelStandardName = 'Mizan 360 Habit Reminders';
  static const String channelStandardDesc =
      'Calm scheduled reminders for your daily habits';

  /// Removed notification channels deleted automatically on startup so existing
  /// installs don't keep stale channels in Android notification settings.
  static const List<String> deletedChannelIds = [
    'mizan_habit_alarms',
    'mizan_habit_alarms_v3_sound_only',
    'mizan_focus_service',
    'mizan_focus_alerts',
  ];

  static const String channelFocusId = 'mizan_focus_notifications';
  static const String channelFocusName = 'Mizan 360 Focus Timer';
  static const String channelFocusDesc =
      'Focus timer completion and strict-mode warnings';

  static List<AndroidNotificationAction> habitActionsForLocale(
    String langCode, {
    int snoozeMinutes = 15,
  }) {
    final isAr = langCode == 'ar';
    return [
      AndroidNotificationAction(
        'habit_done',
        isAr ? 'تمّت ✓' : 'Mark as done',
        showsUserInterface: false,
        cancelNotification: true,
      ),
      AndroidNotificationAction(
        'habit_later',
        formatSnoozeActionLabel(snoozeMinutes, localeCode: langCode),
        showsUserInterface: false,
        cancelNotification: true,
      ),
    ];
  }

  String _localeCode = 'ar';
  int _snoozeMinutes = 15;

  void setLocaleCode(String code) {
    _localeCode = code == 'en' ? 'en' : 'ar';
  }

  void setSnoozeMinutes(int minutes) {
    _snoozeMinutes = minutes.clamp(1, 240);
  }

  @override
  Future<void> init({
    DidReceiveNotificationResponseCallback? onForegroundResponse,
    DidReceiveBackgroundNotificationResponseCallback? onBackgroundResponse,
  }) async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: onForegroundResponse,
      onDidReceiveBackgroundNotificationResponse: onBackgroundResponse,
    );
    try {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      for (final oldChannelId in deletedChannelIds) {
        await androidPlugin?.deleteNotificationChannel(channelId: oldChannelId);
      }
    } catch (_) {}
  }

  NotificationDetails _details({
    required bool isAlarm,
    required bool withHabitActions,
    bool highPriority = true,
    bool isFocus = false,
  }) {
    final String channelId = isFocus ? channelFocusId : channelStandardId;
    final String channelName = isFocus ? channelFocusName : channelStandardName;
    final String channelDesc = isFocus ? channelFocusDesc : channelStandardDesc;
    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDesc,
      importance: highPriority ? Importance.max : Importance.high,
      priority: highPriority ? Priority.max : Priority.high,
      category: AndroidNotificationCategory.reminder,
      audioAttributesUsage: AudioAttributesUsage.notification,
      visibility: NotificationVisibility.public,
      playSound: true,
      enableVibration: true,
      actions: withHabitActions && !isFocus
          ? habitActionsForLocale(_localeCode, snoozeMinutes: _snoozeMinutes)
          : null,
    );
    return NotificationDetails(android: androidDetails);
  }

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
    final tzDate = tz.TZDateTime(
      tz.local,
      scheduledLocal.year,
      scheduledLocal.month,
      scheduledLocal.day,
      scheduledLocal.hour,
      scheduledLocal.minute,
      scheduledLocal.second,
    );
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tzDate,
      notificationDetails: _details(
        isAlarm: isAlarm,
        withHabitActions: withHabitActions,
        isFocus: isFocus,
      ),
      androidScheduleMode: isAlarm && !isFocus
          ? AndroidScheduleMode.alarmClock
          : AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: matchDateTimeComponents,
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
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _details(
        isAlarm: isAlarm,
        withHabitActions: false,
        highPriority: highPriority,
        isFocus: isFocus,
      ),
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    await _plugin.cancel(id: id);
  }

  @override
  Future<String?> getLaunchNotificationPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp == true) {
      return details?.notificationResponse?.payload;
    }
    return null;
  }

  @override
  Future<List<ScheduledNotificationItem>> pendingRequests() async {
    final pending = await _plugin.pendingNotificationRequests();
    return pending
        .map(
          (p) => ScheduledNotificationItem(
            id: p.id,
            title: p.title,
            body: p.body,
            payload: p.payload,
          ),
        )
        .toList();
  }
}

class NotificationService {
  NotificationService({NotificationScheduler? scheduler})
      : _scheduler = scheduler ?? _defaultScheduler(),
        _useNativeAlarmChannel = scheduler == null;

  static final NotificationService instance = NotificationService();

  static const MethodChannel _alarmsChannel =
      MethodChannel('com.calmdaily.mizan/alarms');

  static const int rollingWindowTarget = 14;
  static const int maxPendingCap = 400;
  static const int focusEndNotificationId = 9001;
  static const int focusStayInAppNotificationId = 9002;

  final NotificationScheduler _scheduler;
  final bool _useNativeAlarmChannel;
  bool _initialized = false;
  bool _tzInitialized = false;

  VoidCallback? onHabitsMutatedByNotification;
  VoidCallback? onOpenTodayRequested;
  void Function(String habitId, String? dateKey)? onOpenFullScreenHabitAlert;

  ({String habitId, String? dateKey})? _pendingFullScreenAlarm;

  ({String habitId, String? dateKey})? consumePendingFullScreenAlarm() {
    final p = _pendingFullScreenAlarm;
    _pendingFullScreenAlarm = null;
    return p;
  }

  static NotificationScheduler _defaultScheduler() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidNotificationScheduler();
    }
    return WebNoOpNotificationScheduler();
  }

  bool get isSupportedAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> ensureTimezoneInitialized() async {
    if (_tzInitialized) return;
    tz.initializeTimeZones();
    if (isSupportedAndroid) {
      try {
        const channel = MethodChannel('com.calmdaily.mizan/wellbeing');
        final tzName = await channel.invokeMethod<String>('getLocalTimezone');
        if (tzName != null && tzName.isNotEmpty) {
          tz.setLocalLocation(tz.getLocation(tzName));
        }
      } catch (e) {
        debugPrint('Timezone lookup fallback: $e');
      }
    }
    _tzInitialized = true;
  }

  Future<void> init() async {
    if (_initialized) return;
    try {
      await ensureTimezoneInitialized();
      await _scheduler.init(
        onForegroundResponse: _handleForegroundResponse,
        onBackgroundResponse: onDidReceiveBackgroundNotificationResponse,
      );
      final launchPayload = await _scheduler.getLaunchNotificationPayload();
      if (launchPayload != null && launchPayload.isNotEmpty) {
        _handlePotentialFullScreenAlarmPayload(launchPayload, fromLaunch: true);
      }
      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService init error: $e');
    }
  }

  Future<void> _handleForegroundResponse(NotificationResponse response) async {
    // Gracefully dismiss legacy removed 'habit_skip' action from pre-update notifications.
    if (response.actionId == 'habit_skip') {
      if (response.id != null) {
        await cancelById(response.id!);
      }
      return;
    }

    if (response.actionId == 'habit_done' ||
        response.actionId == 'habit_later') {
      final prefs = await SharedPreferences.getInstance();
      final res = await applyNotificationAction(
        prefs: prefs,
        actionId: response.actionId,
        payload: response.payload,
        notificationId: response.id,
        cancelNotification: (id) => cancelById(id),
        scheduleSnooze: ({
          required id,
          required title,
          required body,
          required scheduledTime,
          required payload,
          required isAlarm,
        }) =>
            scheduleOneShotReminder(
          id: id,
          title: title,
          body: body,
          scheduledTime: scheduledTime,
          payload: payload,
          isAlarm: isAlarm,
        ),
      );
      if (res.handled) {
        onHabitsMutatedByNotification?.call();
      }
      return;
    }

    if (_handlePotentialFullScreenAlarmPayload(response.payload)) {
      return;
    }

    // Tapping notification body opens Today tab.
    onOpenTodayRequested?.call();
  }

  bool _handlePotentialFullScreenAlarmPayload(
    String? payload, {
    bool fromLaunch = false,
  }) {
    if (payload == null || payload.isEmpty) return false;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic> && decoded['isAlarm'] == true) {
        final habitId = decoded['habitId'] as String?;
        final dateKey = decoded['date'] as String?;
        if (habitId != null && habitId.isNotEmpty) {
          if (onOpenFullScreenHabitAlert != null) {
            onOpenFullScreenHabitAlert!.call(habitId, dateKey);
          } else if (fromLaunch) {
            _pendingFullScreenAlarm = (habitId: habitId, dateKey: dateKey);
          }
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  Future<void> cancelById(int id) async {
    try {
      await _scheduler.cancel(id);
    } catch (e) {
      debugPrint('Notification cancel error: $e');
    }
  }

  Future<void> scheduleOneShotReminder({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    required String payload,
    required bool isAlarm,
  }) async {
    if (!_initialized) await init();
    try {
      await _scheduler.scheduleZoned(
        id: id,
        title: title,
        body: body,
        scheduledLocal: scheduledTime,
        payload: payload,
        isAlarm: isAlarm,
        withHabitActions: true,
      );
    } catch (e) {
      debugPrint('One-shot schedule error: $e');
    }
  }

  DateTime _nextInstanceOfTime(int hour, int minute, {DateTime? from}) {
    final now = from ?? DateTime.now();
    var scheduled = DateTime(now.year, now.month, now.day, hour, minute);
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  DateTime _nextInstanceOfWeekday(int weekday, int hour, int minute,
      {DateTime? from}) {
    var scheduled = _nextInstanceOfTime(hour, minute, from: from);
    while (scheduled.weekday != weekday) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  Future<void> cancelAllHabitReminders({List<Habit> previousHabits = const []}) async {
    if (!_initialized) await init();

    try {
      final pending = await _scheduler.pendingRequests();
      for (final req in pending) {
        final payload = req.payload;
        if (payload == null || payload.isEmpty) continue;
        try {
          final map = jsonDecode(payload);
          if (map is Map<String, dynamic> && map.containsKey('habitId')) {
            await _scheduler.cancel(req.id);
          }
        } catch (_) {}
      }

      for (final habit in previousHabits) {
        await _scheduler.cancel(deterministicNotificationId(habit.id));
        await _scheduler
            .cancel(deterministicNotificationId(habit.id, suffix: 'snooze'));
        for (int weekday = 1; weekday <= 7; weekday++) {
          await _scheduler
              .cancel(deterministicNotificationId(habit.id, suffix: 'w$weekday'));
        }
      }

      if (_useNativeAlarmChannel && isSupportedAndroid) {
        try {
          await _alarmsChannel.invokeMethod('cancelAllHabitAlarms');
        } catch (e) {
          debugPrint('Native cancelAllHabitAlarms error: $e');
        }
      }
    } catch (e) {
      debugPrint('Notification cancelAllHabitReminders error: $e');
    }
  }

  Future<void> rescheduleAllHabitReminders(
    List<Habit> habits, {
    List<Habit> previousHabits = const [],
    DateTime? now,
  }) async {
    await cancelAllHabitReminders(previousHabits: previousHabits);
    for (final habit in habits) {
      if (habit.hasAlert) {
        await scheduleHabitReminder(habit, now: now);
      }
    }
  }

  Future<void> cancelHabitReminder(String habitId) async {
    if (!_initialized) await init();

    try {
      final pending = await _scheduler.pendingRequests();
      for (final req in pending) {
        final payload = req.payload;
        if (payload == null || payload.isEmpty) continue;
        try {
          final map = jsonDecode(payload);
          if (map is Map<String, dynamic> && map['habitId'] == habitId) {
            await _scheduler.cancel(req.id);
          }
        } catch (_) {}
      }

      // Deterministic IDs fallback
      await _scheduler.cancel(deterministicNotificationId(habitId));
      await _scheduler
          .cancel(deterministicNotificationId(habitId, suffix: 'snooze'));
      for (int weekday = 1; weekday <= 7; weekday++) {
        await _scheduler
            .cancel(deterministicNotificationId(habitId, suffix: 'w$weekday'));
      }
      if (_useNativeAlarmChannel && isSupportedAndroid) {
        try {
          await _alarmsChannel.invokeMethod('cancelHabitAlarms', {
            'habitId': habitId,
          });
        } catch (e) {
          debugPrint('Native cancelHabitAlarms error: $e');
        }
      }
    } catch (e) {
      debugPrint('Notification cancelHabitReminder error: $e');
    }
  }

  Future<void> setSnoozeMinutes(int minutes) async {
    final clamped = minutes.clamp(1, 240);
    if (_scheduler is AndroidNotificationScheduler) {
      _scheduler.setSnoozeMinutes(clamped);
    }
    if (_useNativeAlarmChannel && isSupportedAndroid) {
      try {
        await _alarmsChannel.invokeMethod('setSnoozeMinutes', {
          'minutes': clamped,
        });
      } catch (_) {}
    }
  }

  Future<String> _loadActiveLocaleCode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final prefix = prefs.getString('active_prefix') ?? 'guest_';
      final code = prefs.getString('${prefix}mizan_locale') ??
          prefs.getString('mizan_locale') ??
          'ar';
      final snoozeMinutes =
          (prefs.getInt('${prefix}mizan_snooze_minutes') ?? 15).clamp(1, 240);
      if (_scheduler is AndroidNotificationScheduler) {
        _scheduler.setLocaleCode(code);
        _scheduler.setSnoozeMinutes(snoozeMinutes);
      }
      return code == 'en' ? 'en' : 'ar';
    } catch (_) {
      return 'ar';
    }
  }

  Future<void> scheduleHabitReminder(Habit habit, {DateTime? now}) async {
    if (!_initialized) await init();

    await cancelHabitReminder(habit.id);
    if (!habit.hasAlert) return;

    final currentNow = now ?? DateTime.now();
    final localeCode = await _loadActiveLocaleCode();
    final title = habitNotificationTitle(habit, localeCode: localeCode);
    final body = habitNotificationBody(localeCode: localeCode);

    if (habit.isFullScreenAlarm && _useNativeAlarmChannel && isSupportedAndroid) {
      try {
        await _alarmsChannel.invokeMethod('scheduleHabitAlarm', {
          'habitId': habit.id,
          'alarmKey': habit.id,
          'title': title,
          'body': body,
          'iconKey': habit.iconKey,
          'accentColor': habit.accentColor ?? 0xFF7C6AF2,
          'hour': habit.alertHour,
          'minute': habit.alertMinute,
          'frequencyType': habit.frequencyType.name,
          'everyXDays': habit.repeatInterval,
          'targetDateMs': (habit.startDate ?? habit.targetDate).millisecondsSinceEpoch,
          'specificWeekdays': habit.specificWeekdays,
          'oneShot': habit.frequencyType == FrequencyType.once,
        });
      } catch (e) {
        debugPrint('Native scheduleHabitAlarm error: $e');
      }
      // Full-screen alarms run exclusively through native HabitAlarmService (no Flutter fallback #6).
      return;
    }

    try {
      switch (habit.frequencyType) {
        case FrequencyType.daily:
        case FrequencyType.weeklyTimes:
          final next = _nextInstanceOfTime(
            habit.alertHour,
            habit.alertMinute,
            from: currentNow,
          );
          await _scheduler.scheduleZoned(
            id: deterministicNotificationId(habit.id),
            title: title,
            body: body,
            scheduledLocal: next,
            payload: jsonEncode({
              'habitId': habit.id,
              'date': Habit.formatDateKey(next),
              'isAlarm': habit.isFullScreenAlarm,
            }),
            isAlarm: habit.isFullScreenAlarm,
            matchDateTimeComponents: DateTimeComponents.time,
            withHabitActions: true,
          );
          break;

        case FrequencyType.weeklyDays:
          for (final weekday in habit.specificWeekdays) {
            final next = _nextInstanceOfWeekday(
              weekday,
              habit.alertHour,
              habit.alertMinute,
              from: currentNow,
            );
            await _scheduler.scheduleZoned(
              id: deterministicNotificationId(habit.id, suffix: 'w$weekday'),
              title: title,
              body: body,
              scheduledLocal: next,
              payload: jsonEncode({
                'habitId': habit.id,
                'date': Habit.formatDateKey(next),
                'isAlarm': habit.isFullScreenAlarm,
              }),
              isAlarm: habit.isFullScreenAlarm,
              matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
              withHabitActions: true,
            );
          }
          break;

        case FrequencyType.everyXDays:
          await _scheduleEveryXDaysWindow(
            habit,
            now: currentNow,
            existingPendingIds: const {},
          );
          break;

        case FrequencyType.once:
          final target = DateTime(
            habit.targetDate.year,
            habit.targetDate.month,
            habit.targetDate.day,
            habit.alertHour,
            habit.alertMinute,
          );
          if (target.isAfter(currentNow)) {
            await _scheduler.scheduleZoned(
              id: deterministicNotificationId(habit.id),
              title: title,
              body: body,
              scheduledLocal: target,
              payload: jsonEncode({
                'habitId': habit.id,
                'date': Habit.formatDateKey(target),
                'isAlarm': habit.isFullScreenAlarm,
              }),
              isAlarm: habit.isFullScreenAlarm,
              withHabitActions: true,
            );
          }
          break;
      }
    } catch (e) {
      debugPrint('Notification schedule error: $e');
    }
  }

  Future<void> _scheduleEveryXDaysWindow(
    Habit habit, {
    required DateTime now,
    required Set<int> existingPendingIds,
    int currentPendingTotal = 0,
  }) async {
    final anchor = dateOnlyUtc(habit.startDate ?? habit.targetDate);
    final today = dateOnlyUtc(now);
    var cursor = anchor.isAfter(today) ? anchor : today;

    int scheduledCount = 0;
    int totalPending = currentPendingTotal;
    // Search up to 365 * 2 days to collect up to 14 occurrences.
    for (int i = 0; i < 730 && scheduledCount < rollingWindowTarget; i++) {
      final candidateDay = cursor.add(Duration(days: i));
      if (!isHabitDue(habit, candidateDay)) continue;

      final scheduledLocal = DateTime(
        candidateDay.year,
        candidateDay.month,
        candidateDay.day,
        habit.alertHour,
        habit.alertMinute,
      );
      if (!scheduledLocal.isAfter(now)) continue;

      scheduledCount++;
      final dateKey = Habit.formatDateKey(scheduledLocal);
      final id = deterministicNotificationId(habit.id, dateKey: dateKey);
      if (existingPendingIds.contains(id)) continue;
      if (totalPending >= maxPendingCap) break;

      await _scheduler.scheduleZoned(
        id: id,
        title: habitNotificationTitle(habit),
        body: habitNotificationBody(),
        scheduledLocal: scheduledLocal,
        payload: jsonEncode({
          'habitId': habit.id,
          'date': dateKey,
          'isAlarm': habit.isFullScreenAlarm,
        }),
        isAlarm: habit.isFullScreenAlarm,
        withHabitActions: true,
      );
      totalPending++;
    }
  }

  /// Tops up rolling-window notifications for all `everyXDays` habits.
  Future<void> topUpHabitReminders(List<Habit> habits, {DateTime? now}) async {
    if (!_initialized) await init();
    final currentNow = now ?? DateTime.now();

    try {
      final pending = await _scheduler.pendingRequests();
      final pendingIds = pending.map((e) => e.id).toSet();
      int totalPending = pending.length;

      for (final habit in habits) {
        if (!habit.hasAlert || habit.frequencyType != FrequencyType.everyXDays) {
          continue;
        }
        if (habit.isFullScreenAlarm && _useNativeAlarmChannel && isSupportedAndroid) {
          continue;
        }
        await _scheduleEveryXDaysWindow(
          habit,
          now: currentNow,
          existingPendingIds: pendingIds,
          currentPendingTotal: totalPending,
        );
      }
    } catch (e) {
      debugPrint('topUpHabitReminders error: $e');
    }
  }

  /// Runs a full habit-reminder reschedule once after an app update (so pre-update
  /// notifications with old channels or removed actions are replaced), and falls
  /// back to [topUpHabitReminders] on subsequent launches.
  Future<bool> rescheduleOnceAfterUpdate(
    SharedPreferences prefs,
    List<Habit> habits, {
    String migrationKey = 'mizan_notif_reschedule_v3',
    DateTime? now,
  }) async {
    if (prefs.getBool(migrationKey) != true) {
      await rescheduleAllHabitReminders(habits, now: now);
      await prefs.setBool(migrationKey, true);
      return true;
    }
    await topUpHabitReminders(habits, now: now);
    return false;
  }

  Future<void> showTimerCompleteNotification({
    required String title,
    required String body,
  }) async {
    if (!_initialized) await init();
    try {
      await _scheduler.showImmediate(
        id: focusEndNotificationId,
        title: title,
        body: body,
        highPriority: true,
        isFocus: true,
      );
    } catch (e) {
      debugPrint('Timer notification error: $e');
    }
  }

  Future<void> scheduleFocusEndNotification({
    required String title,
    required String body,
    required DateTime scheduledAt,
  }) async {
    if (!_initialized) await init();
    try {
      await _scheduler.cancel(focusEndNotificationId);
      if (scheduledAt.isAfter(DateTime.now())) {
        await _scheduler.scheduleZoned(
          id: focusEndNotificationId,
          title: title,
          body: body,
          scheduledLocal: scheduledAt,
          payload: jsonEncode({'type': 'focus_end'}),
          isAlarm: false,
          isFocus: true,
        );
      }
    } catch (e) {
      debugPrint('Focus end schedule error: $e');
    }
  }

  Future<void> cancelFocusEndNotification() async {
    if (!_initialized) await init();
    await cancelById(focusEndNotificationId);
  }

  Future<void> showStayInAppWarningNotification({
    required String title,
    required String body,
  }) async {
    if (!_initialized) await init();
    try {
      await _scheduler.showImmediate(
        id: focusStayInAppNotificationId,
        title: title,
        body: body,
        highPriority: true,
        isFocus: true,
      );
    } catch (e) {
      debugPrint('Stay-in-app warning notification error: $e');
    }
  }

  Future<void> cancelStayInAppWarningNotification() async {
    if (!_initialized) await init();
    await cancelById(focusStayInAppNotificationId);
  }
}
