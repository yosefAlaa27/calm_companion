import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/habit.dart';

const List<String> _habitBodyVariants = [
  'خطوة صغيرة اليوم تصنع فرقًا. هل أنجزتها؟',
  'استمرارك أهم من الكمال. هل أتممتها اليوم؟',
  'دقيقتان فقط تكفي للبدء. جاهز؟',
  'عادة هادئة الآن تمنحك راحة بقية اليوم. هل نبدأ؟',
  'تذكير لطيف بموعدك مع هذه العادة. هل أنجزتها؟',
];

String habitEmojiForIcon(int iconCodePoint) {
  if (iconCodePoint == Icons.water_drop_rounded.codePoint ||
      iconCodePoint == Icons.water_drop.codePoint) {
    return '💧';
  }
  if (iconCodePoint == Icons.menu_book_rounded.codePoint ||
      iconCodePoint == Icons.auto_stories_rounded.codePoint) {
    return '📖';
  }
  if (iconCodePoint == Icons.self_improvement_rounded.codePoint ||
      iconCodePoint == Icons.spa_rounded.codePoint) {
    return '🧘';
  }
  if (iconCodePoint == Icons.mosque_rounded.codePoint) {
    return '🕌';
  }
  if (iconCodePoint == Icons.nights_stay_rounded.codePoint ||
      iconCodePoint == Icons.bedtime_rounded.codePoint) {
    return '🌙';
  }
  if (iconCodePoint == Icons.fitness_center_rounded.codePoint ||
      iconCodePoint == Icons.directions_run_rounded.codePoint) {
    return '🏃';
  }
  if (iconCodePoint == Icons.wb_sunny_rounded.codePoint) {
    return '☀️';
  }
  if (iconCodePoint == Icons.favorite_rounded.codePoint) {
    return '💚';
  }
  return '✨';
}

String habitNotificationTitle(Habit habit) {
  final emoji = habit.emoji.trim().isNotEmpty
      ? habit.emoji.trim()
      : habitEmojiForIcon(habit.iconCodePoint);
  return '$emoji حان وقت «${habit.title}»';
}

String habitNotificationBody({int? seed}) {
  final idx = Random(seed).nextInt(_habitBodyVariants.length);
  return _habitBodyVariants[idx];
}

/// Deterministic 31-bit FNV-1a notification ID derived from habitId + optional dateKey/suffix.
/// Unlike String.hashCode, FNV-1a is stable across app restarts and background isolates.
int deterministicNotificationId(
  String habitId, {
  String? dateKey,
  String? suffix,
}) {
  final input = '$habitId|${dateKey ?? ''}|${suffix ?? ''}';
  int hash = 0x811c9dc5;
  for (int i = 0; i < input.length; i++) {
    hash ^= input.codeUnitAt(i);
    hash = (hash * 0x01000193) & 0x7FFFFFFF;
  }
  return hash == 0 ? 1 : hash;
}

typedef SnoozeSchedulerCallback = Future<void> Function({
  required int id,
  required String title,
  required String body,
  required DateTime scheduledTime,
  required String payload,
  required bool isAlarm,
});

typedef CancelNotificationCallback = Future<void> Function(int id);

class NotificationActionResult {
  final bool handled;
  final bool didComplete;
  final bool didScheduleSnooze;
  final String? habitTitle;
  final DateTime? snoozeUntil;

  const NotificationActionResult({
    required this.handled,
    this.didComplete = false,
    this.didScheduleSnooze = false,
    this.habitTitle,
    this.snoozeUntil,
  });
}

/// Pure, testable handler for interactive notification actions (`habit_done`, `habit_later`).
/// Works identically in both the foreground isolate and the `@pragma('vm:entry-point')`
/// background isolate using only [SharedPreferences] and plain Dart.
Future<NotificationActionResult> applyNotificationAction({
  required SharedPreferences prefs,
  required String? actionId,
  required String? payload,
  DateTime? now,
  int? notificationId,
  SnoozeSchedulerCallback? scheduleSnooze,
  CancelNotificationCallback? cancelNotification,
}) async {
  if (actionId == null || actionId.isEmpty || payload == null || payload.isEmpty) {
    return const NotificationActionResult(handled: false);
  }

  Map<String, dynamic> data;
  try {
    final decoded = jsonDecode(payload);
    if (decoded is! Map<String, dynamic>) {
      return const NotificationActionResult(handled: false);
    }
    data = decoded;
  } catch (_) {
    return const NotificationActionResult(handled: false);
  }

  final habitId = data['habitId'] as String?;
  if (habitId == null || habitId.isEmpty) {
    return const NotificationActionResult(handled: false);
  }

  final currentNow = now ?? DateTime.now();
  DateTime occurrenceDate = DateTime(currentNow.year, currentNow.month, currentNow.day);
  final dateStr = data['date'] as String?;
  if (dateStr != null && dateStr.isNotEmpty) {
    final parsed = DateTime.tryParse(dateStr);
    if (parsed != null) {
      occurrenceDate = DateTime(parsed.year, parsed.month, parsed.day);
    }
  }

  final prefix = prefs.getString('active_prefix') ?? 'guest_';
  final habitsKey = '${prefix}mizan_habits_v4';
  final rawHabits = prefs.getString(habitsKey);
  if (rawHabits == null || rawHabits.isEmpty) {
    return const NotificationActionResult(handled: false);
  }

  List<Habit> habits;
  try {
    final list = jsonDecode(rawHabits) as List<dynamic>;
    habits = list.map((e) => Habit.fromJson(e as Map<String, dynamic>)).toList();
  } catch (_) {
    return const NotificationActionResult(handled: false);
  }

  final index = habits.indexWhere((h) => h.id == habitId);
  if (index < 0) {
    // Habit was deleted — ignore safely.
    return const NotificationActionResult(handled: false);
  }

  final habit = habits[index];

  if (actionId == 'habit_done') {
    if (cancelNotification != null && notificationId != null) {
      await cancelNotification(notificationId);
    }

    // Idempotent: if already completed for occurrenceDate, do not double-count.
    if (habit.isCompletedOn(occurrenceDate)) {
      return NotificationActionResult(
        handled: true,
        didComplete: false,
        habitTitle: habit.title,
      );
    }

    habits[index] = habit.toggleForDate(occurrenceDate);
    await prefs.setString(
      habitsKey,
      jsonEncode(habits.map((h) => h.toJson()).toList()),
    );
    await prefs.setBool('${prefix}pending_cloud_sync', true);

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        const channel = MethodChannel('com.calmdaily.mizan/wellbeing');
        await channel.invokeMethod('updateHomeWidget');
      } catch (_) {}
    }

    return NotificationActionResult(
      handled: true,
      didComplete: true,
      habitTitle: habit.title,
    );
  }

  if (actionId == 'habit_skip') {
    if (cancelNotification != null && notificationId != null) {
      await cancelNotification(notificationId);
    }
    return NotificationActionResult(
      handled: true,
      didComplete: false,
      habitTitle: habit.title,
    );
  }

  if (actionId == 'habit_later') {
    if (cancelNotification != null && notificationId != null) {
      await cancelNotification(notificationId);
    }

    final snoozeMinutes =
        (prefs.getInt('${prefix}mizan_snooze_minutes') ?? 15).clamp(1, 240);
    final snoozeAt = currentNow.add(Duration(minutes: snoozeMinutes));
    final snoozeId = deterministicNotificationId(habit.id, suffix: 'snooze');

    if (scheduleSnooze != null) {
      await scheduleSnooze(
        id: snoozeId,
        title: habitNotificationTitle(habit),
        body: habitNotificationBody(),
        scheduledTime: snoozeAt,
        payload: jsonEncode({
          'habitId': habit.id,
          'date': Habit.formatDateKey(occurrenceDate),
          'isAlarm': habit.isFullScreenAlarm,
        }),
        isAlarm: habit.isFullScreenAlarm,
      );
    }

    return NotificationActionResult(
      handled: true,
      didScheduleSnooze: true,
      habitTitle: habit.title,
      snoozeUntil: snoozeAt,
    );
  }

  return const NotificationActionResult(handled: false);
}
