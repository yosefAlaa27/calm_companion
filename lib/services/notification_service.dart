import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/habit.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const String _channelStandardId = 'mizan_habit_reminders';
  static const String _channelStandardName = 'Mizan 360 Habit Reminders';
  static const String _channelStandardDesc =
      'Calm scheduled reminders for your daily habits';

  static const String _channelAlarmId = 'mizan_habit_alarms';
  static const String _channelAlarmName = 'Mizan 360 Full-Screen Alarms';
  static const String _channelAlarmDesc =
      'High-priority full-screen alerts for important habits';

  bool get isSupportedAndroid => !kIsWeb && Platform.isAndroid;

  Future<void> init() async {
    if (_initialized || !isSupportedAndroid) return;

    try {
      tz.initializeTimeZones();
      try {
        const channel = MethodChannel('com.calmdaily.mizan/wellbeing');
        final tzName = await channel.invokeMethod<String>('getLocalTimezone');
        if (tzName != null && tzName.isNotEmpty) {
          tz.setLocalLocation(tz.getLocation(tzName));
        }
      } catch (e) {
        debugPrint('Timezone lookup fallback: $e');
      }

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);

      await _plugin.initialize(settings: initSettings);

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        await androidPlugin.requestNotificationsPermission();
        await androidPlugin.requestExactAlarmsPermission();
      }

      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService init error: $e');
    }
  }

  int _baseIdForHabit(String habitId) {
    // Keep ID positive and within 31-bit int range with room for +0..+7 weekday offsets
    return (habitId.hashCode & 0x0FFFFFFF) * 10;
  }

  NotificationDetails _buildDetails(Habit habit) {
    final isAlarm = habit.isFullScreenAlarm;
    final androidDetails = AndroidNotificationDetails(
      isAlarm ? _channelAlarmId : _channelStandardId,
      isAlarm ? _channelAlarmName : _channelStandardName,
      channelDescription: isAlarm ? _channelAlarmDesc : _channelStandardDesc,
      importance: isAlarm ? Importance.max : Importance.high,
      priority: isAlarm ? Priority.max : Priority.high,
      fullScreenIntent: isAlarm,
      category: isAlarm
          ? AndroidNotificationCategory.alarm
          : AndroidNotificationCategory.reminder,
      visibility: NotificationVisibility.public,
      playSound: true,
      enableVibration: true,
    );
    return NotificationDetails(android: androidDetails);
  }

  tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  tz.TZDateTime _nextInstanceOfWeekday(int weekday, int hour, int minute) {
    var scheduled = _nextInstanceOfTime(hour, minute);
    while (scheduled.weekday != weekday) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  Future<void> cancelHabitReminder(String habitId) async {
    if (!isSupportedAndroid) return;
    if (!_initialized) await init();

    final baseId = _baseIdForHabit(habitId);
    try {
      await _plugin.cancel(id: baseId);
      for (int weekday = 1; weekday <= 7; weekday++) {
        await _plugin.cancel(id: baseId + weekday);
      }
    } catch (e) {
      debugPrint('Notification cancel error: $e');
    }
  }

  Future<void> scheduleHabitReminder(Habit habit) async {
    if (!isSupportedAndroid) return;
    if (!_initialized) await init();

    await cancelHabitReminder(habit.id);
    if (!habit.hasAlert) return;

    final baseId = _baseIdForHabit(habit.id);
    final details = _buildDetails(habit);
    final title = habit.title;
    final body = habit.isFullScreenAlarm
        ? 'Mizan 360 • حان وقت هذه العادة المهمة'
        : 'Mizan 360 • تذكير لطيف بعادتك';

    try {
      switch (habit.frequencyType) {
        case FrequencyType.daily:
        case FrequencyType.weeklyTimes:
          await _plugin.zonedSchedule(
            id: baseId,
            title: title,
            body: body,
            scheduledDate: _nextInstanceOfTime(habit.alertHour, habit.alertMinute),
            notificationDetails: details,
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            matchDateTimeComponents: DateTimeComponents.time,
          );
          break;

        case FrequencyType.weeklyDays:
          for (final weekday in habit.specificWeekdays) {
            await _plugin.zonedSchedule(
              id: baseId + weekday,
              title: title,
              body: body,
              scheduledDate: _nextInstanceOfWeekday(
                weekday,
                habit.alertHour,
                habit.alertMinute,
              ),
              notificationDetails: details,
              androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
              matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
            );
          }
          break;

        case FrequencyType.once:
          final target = tz.TZDateTime(
            tz.local,
            habit.targetDate.year,
            habit.targetDate.month,
            habit.targetDate.day,
            habit.alertHour,
            habit.alertMinute,
          );
          if (target.isAfter(tz.TZDateTime.now(tz.local))) {
            await _plugin.zonedSchedule(
              id: baseId,
              title: title,
              body: body,
              scheduledDate: target,
              notificationDetails: details,
              androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            );
          }
          break;
      }
    } catch (e) {
      debugPrint('Notification schedule error: $e');
    }
  }

  Future<void> showTimerCompleteNotification({
    required String title,
    required String body,
  }) async {
    if (!isSupportedAndroid) return;
    if (!_initialized) await init();

    const androidDetails = AndroidNotificationDetails(
      _channelStandardId,
      _channelStandardName,
      channelDescription: _channelStandardDesc,
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );
    try {
      await _plugin.show(
        id: 9001,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(android: androidDetails),
      );
    } catch (e) {
      debugPrint('Timer notification error: $e');
    }
  }
}
