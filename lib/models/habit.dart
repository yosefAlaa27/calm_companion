import 'package:flutter/material.dart';
import 'habit_icon_catalog.dart';

enum HabitPeriod {
  morning,
  afternoon,
  evening;

  String get key => name;

  static HabitPeriod fromKey(String key) {
    switch (key) {
      case 'afternoon':
        return HabitPeriod.afternoon;
      case 'evening':
        return HabitPeriod.evening;
      default:
        return HabitPeriod.morning;
    }
  }

  int get priority {
    switch (this) {
      case HabitPeriod.morning:
        return 0;
      case HabitPeriod.afternoon:
        return 1;
      case HabitPeriod.evening:
        return 2;
    }
  }
}

enum FrequencyType {
  daily,
  weeklyDays,
  weeklyTimes,
  everyXDays,
  once; // Acts as one-time task

  static FrequencyType fromKey(String key) {
    if (key == 'monthly') return FrequencyType.daily;
    for (final f in FrequencyType.values) {
      if (f.name == key) return f;
    }
    return FrequencyType.daily;
  }
}

/// Returns a UTC midnight DateTime for date-only arithmetic (immune to DST).
DateTime dateOnlyUtc(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Pure domain function determining whether [habit] is due on [date].
bool isHabitDue(Habit habit, DateTime date, {int startOfWeek = 1}) {
  final target = dateOnlyUtc(date);
  if (habit.startDate != null && target.isBefore(dateOnlyUtc(habit.startDate!))) {
    return false;
  }

  switch (habit.frequencyType) {
    case FrequencyType.once:
      return Habit.formatDateKey(habit.startDate ?? habit.targetDate) ==
          Habit.formatDateKey(date);

    case FrequencyType.daily:
      return true;

    case FrequencyType.weeklyTimes:
      if (habit.isCompletedOn(date)) return true;
      int diff = date.weekday - startOfWeek;
      if (diff < 0) diff += 7;
      final weekStart =
          DateTime(date.year, date.month, date.day).subtract(Duration(days: diff));

      int weeklyCompletions = 0;
      for (int i = 0; i < 7; i++) {
        final day = weekStart.add(Duration(days: i));
        if (habit.isCompletedOn(day)) {
          weeklyCompletions++;
        }
      }
      if (weeklyCompletions >= habit.timesPerWeek) {
        return false;
      }
      return true;

    case FrequencyType.weeklyDays:
      return habit.specificWeekdays.contains(date.weekday);

    case FrequencyType.everyXDays:
      final anchor = habit.startDate ?? habit.targetDate;
      final start = dateOnlyUtc(anchor);
      final target = dateOnlyUtc(date);
      final diffDays = target.difference(start).inDays;
      if (diffDays < 0) return false;
      final interval = habit.repeatInterval.clamp(2, 365);
      return diffDays % interval == 0;
  }
}

/// Calculates the current consecutive streak of due days completed up to [asOf].
/// Non-due days neither increment nor break the streak.
int calculateHabitStreak(
  Habit habit, {
  DateTime? asOf,
  int startOfWeek = 1,
}) {
  final today = dateOnlyUtc(asOf ?? DateTime.now());
  if (habit.frequencyType == FrequencyType.once) {
    return habit.isCompletedOn(today) ? 1 : 0;
  }

  final earliestAnchor = habit.startDate != null
      ? dateOnlyUtc(habit.startDate!)
      : (habit.frequencyType == FrequencyType.everyXDays
          ? dateOnlyUtc(habit.targetDate)
          : dateOnlyUtc(habit.createdAt).subtract(const Duration(days: 365)));

  int streak = 0;
  for (int offset = 0; offset < 3650; offset++) {
    final day = today.subtract(Duration(days: offset));
    if ((habit.startDate != null || habit.frequencyType == FrequencyType.everyXDays) &&
        day.isBefore(earliestAnchor)) {
      break;
    }

    final due = isHabitDue(habit, day, startOfWeek: startOfWeek);
    if (!due) {
      continue;
    }

    if (habit.isCompletedOn(day)) {
      streak++;
    } else {
      // If today is due and not yet completed, allow checking yesterday before breaking.
      if (offset == 0) {
        continue;
      }
      break;
    }
  }
  return streak;
}

class SubStep {
  final String id;
  final String title;
  final List<String> completedDates; // 'yyyy-MM-dd'

  SubStep({
    required this.id,
    required this.title,
    List<String>? completedDates,
  }) : completedDates = completedDates ?? [];

  bool isCompletedOn(DateTime date) {
    final key = Habit.formatDateKey(date);
    return completedDates.contains(key);
  }

  SubStep toggleForDate(DateTime date) {
    final key = Habit.formatDateKey(date);
    final newDates = List<String>.from(completedDates);
    if (newDates.contains(key)) {
      newDates.remove(key);
    } else {
      newDates.add(key);
    }
    return SubStep(id: id, title: title, completedDates: newDates);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'completedDates': completedDates,
      };

  factory SubStep.fromJson(Map<String, dynamic> json) => SubStep(
        id: json['id'] as String? ?? UniqueKey().toString(),
        title: json['title'] as String? ?? '',
        completedDates: (json['completedDates'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
      );
}

class Habit {
  final String id;
  final String title;
  final DateTime targetDate; // For 'once' items or start date
  final List<HabitPeriod> periods; // Morning, Afternoon, Evening
  final FrequencyType frequencyType; // Daily, Weekly Days, Weekly Times, Every X Days, Once
  final int timesPerWeek; // e.g. 3 times
  final int timesPerMonth; // e.g. 10 times (or 0 for specific day)
  final int repeatInterval; // 2..365 for FrequencyType.everyXDays
  final DateTime? startDate; // Anchor date for FrequencyType.everyXDays
  final List<int> specificWeekdays; // 1 (Mon) to 7 (Sun), or 6 (Sat)
  final int colorValue; // Custom color integer
  final int iconCodePoint; // Icon data
  final String emoji; // Legacy emoji (kept for backward compatibility)
  final String iconKey; // Stable outline icon key
  final int? accentColor; // Optional per-habit accent color ARGB (null = theme primary)
  final bool isFullScreenAlarm; // Notification vs Full-Screen Alert
  final int alertHour;
  final int alertMinute;
  final bool hasAlert;
  final bool isMeasurable;
  final int? targetValue;
  final String? unit;
  final Map<String, int> dailyProgress; // 'yyyy-MM-dd' -> count
  final List<String> completedDates; // List of ISO dates ('yyyy-MM-dd')
  final List<SubStep> subSteps; // Expandable sub-steps
  final DateTime createdAt;

  Habit({
    required this.id,
    required this.title,
    DateTime? targetDate,
    List<HabitPeriod>? periods,
    this.frequencyType = FrequencyType.daily,
    this.timesPerWeek = 3,
    this.timesPerMonth = 0,
    this.repeatInterval = 2,
    this.startDate,
    List<int>? specificWeekdays,
    int? colorValue,
    int? iconCodePoint,
    String? emoji,
    String? iconKey,
    this.accentColor,
    this.isFullScreenAlarm = false,
    this.alertHour = 8,
    this.alertMinute = 0,
    this.hasAlert = false,
    this.isMeasurable = false,
    this.targetValue,
    this.unit,
    Map<String, int>? dailyProgress,
    List<String>? completedDates,
    List<SubStep>? subSteps,
    DateTime? createdAt,
  })  : targetDate = targetDate ?? DateTime.now(),
        periods = periods == null || periods.isEmpty
            ? [HabitPeriod.morning]
            : periods,
        specificWeekdays = specificWeekdays ?? [1, 2, 3, 4, 5, 6, 7],
        colorValue = colorValue ?? accentColor ?? 0xFF4C6653,
        iconCodePoint = iconCodePoint ?? Icons.spa_rounded.codePoint,
        emoji = (emoji != null && emoji.trim().isNotEmpty) ? emoji.trim() : '✅',
        iconKey = (iconKey != null && iconKey.trim().isNotEmpty)
            ? iconKey.trim()
            : HabitIconCatalog.iconKeyFromEmoji(emoji),
        dailyProgress = dailyProgress ?? {},
        completedDates = completedDates ?? [],
        subSteps = subSteps ?? [],
        createdAt = createdAt ?? DateTime.now();

  Color get color => Color(colorValue);
  Color effectiveAccentColor(Color fallbackPrimary) =>
      accentColor != null ? Color(accentColor!) : fallbackPrimary;
  // ignore: non_const_argument_for_const_parameter
  IconData get icon => HabitIconCatalog.iconForKey(iconKey);

  bool get isOnce => frequencyType == FrequencyType.once;

  HabitPeriod get earliestPeriod {
    if (periods.isEmpty) return HabitPeriod.morning;
    return periods.reduce((a, b) => a.priority < b.priority ? a : b);
  }

  static String formatDateKey(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  static String get todayKey => formatDateKey(DateTime.now());

  int progressOn(DateTime date) {
    final key = formatDateKey(date);
    return dailyProgress[key] ?? (completedDates.contains(key) ? (targetValue ?? 1) : 0);
  }

  int get currentProgressToday => progressOn(DateTime.now());

  bool isCompletedOn(DateTime date) {
    final key = formatDateKey(date);
    if (isMeasurable && targetValue != null && targetValue! > 0) {
      return (dailyProgress[key] ?? 0) >= targetValue!;
    }
    // If has sub-steps, can also be considered complete if all sub-steps are done
    if (subSteps.isNotEmpty) {
      final allSubDone = subSteps.every((s) => s.isCompletedOn(date));
      if (allSubDone) return true;
    }
    return completedDates.contains(key);
  }

  bool get isCompletedToday => isCompletedOn(DateTime.now());

  bool isScheduledFor(DateTime date, {int startOfWeek = 1}) {
    return isHabitDue(this, date, startOfWeek: startOfWeek);
  }

  Habit toggleForDate(DateTime date) {
    final key = formatDateKey(date);
    final newDates = List<String>.from(completedDates);
    final newProgress = Map<String, int>.from(dailyProgress);
    final wasDone = isCompletedOn(date);

    // Toggle sub-steps to match parent state
    final updatedSubSteps = subSteps.map((s) {
      final sDone = s.isCompletedOn(date);
      if (wasDone && sDone) {
        return s.toggleForDate(date);
      } else if (!wasDone && !sDone) {
        return s.toggleForDate(date);
      }
      return s;
    }).toList();

    if (isMeasurable && targetValue != null && targetValue! > 0) {
      if (wasDone) {
        newProgress[key] = 0;
        newDates.remove(key);
      } else {
        newProgress[key] = targetValue!;
        if (!newDates.contains(key)) newDates.add(key);
      }
    } else {
      if (wasDone) {
        newDates.remove(key);
      } else {
        if (!newDates.contains(key)) newDates.add(key);
      }
    }

    return copyWith(
      completedDates: newDates,
      dailyProgress: newProgress,
      subSteps: updatedSubSteps,
    );
  }

  Habit toggleToday() => toggleForDate(DateTime.now());

  Habit toggleSubStep(String subStepId, DateTime date) {
    final updatedSubSteps = subSteps.map((s) {
      if (s.id == subStepId) {
        return s.toggleForDate(date);
      }
      return s;
    }).toList();

    final allDone = updatedSubSteps.isNotEmpty && updatedSubSteps.every((s) => s.isCompletedOn(date));
    final key = formatDateKey(date);
    final newDates = List<String>.from(completedDates);

    if (allDone && !newDates.contains(key)) {
      newDates.add(key);
    } else if (!allDone && newDates.contains(key)) {
      newDates.remove(key);
    }

    return copyWith(
      subSteps: updatedSubSteps,
      completedDates: newDates,
    );
  }

  Habit setProgressForDate(DateTime date, int value) {
    if (!isMeasurable || targetValue == null) return this;
    final key = formatDateKey(date);
    final updated = value.clamp(0, 1000000);
    final newProgress = Map<String, int>.from(dailyProgress);
    newProgress[key] = updated;

    final newDates = List<String>.from(completedDates);
    if (updated >= targetValue! && !newDates.contains(key)) {
      newDates.add(key);
    } else if (updated < targetValue! && newDates.contains(key)) {
      newDates.remove(key);
    }

    return copyWith(
      dailyProgress: newProgress,
      completedDates: newDates,
    );
  }

  Habit updateProgressForDate(DateTime date, int delta) {
    if (!isMeasurable || targetValue == null) return this;
    final current = progressOn(date);
    final updated = (current + delta).clamp(0, targetValue! * 3);
    return setProgressForDate(date, updated);
  }

  Habit updateProgress(int delta) => updateProgressForDate(DateTime.now(), delta);

  int get totalCompletions {
    if (startDate == null) return completedDates.length;
    final startUtc = dateOnlyUtc(startDate!);
    int count = 0;
    for (final key in completedDates) {
      final parsed = DateTime.tryParse(key);
      if (parsed == null) continue;
      if (dateOnlyUtc(parsed).isBefore(startUtc)) continue;
      if (isScheduledFor(parsed)) {
        count++;
      }
    }
    return count;
  }

  double completionRateForMonth(int year, int month) {
    final now = DateTime.now();
    if (year > now.year || (year == now.year && month > now.month)) {
      return 0.0;
    }
    final daysInMonth = DateTime(year, month + 1, 0).day;
    int scheduledCount = 0;
    int completedCount = 0;

    final maxDay = (year == now.year && month == now.month) ? now.day : daysInMonth;

    for (int day = 1; day <= maxDay; day++) {
      final date = DateTime(year, month, day);
      if (isScheduledFor(date)) {
        scheduledCount++;
        if (isCompletedOn(date)) {
          completedCount++;
        }
      }
    }

    if (scheduledCount == 0) return 0.0;
    return (completedCount / scheduledCount).clamp(0.0, 1.0);
  }

  Habit copyWith({
    String? id,
    String? title,
    DateTime? targetDate,
    List<HabitPeriod>? periods,
    FrequencyType? frequencyType,
    int? timesPerWeek,
    int? timesPerMonth,
    int? repeatInterval,
    DateTime? startDate,
    List<int>? specificWeekdays,
    int? colorValue,
    int? iconCodePoint,
    String? emoji,
    String? iconKey,
    int? accentColor,
    bool clearAccentColor = false,
    bool? isFullScreenAlarm,
    int? alertHour,
    int? alertMinute,
    bool? hasAlert,
    bool? isMeasurable,
    int? targetValue,
    String? unit,
    Map<String, int>? dailyProgress,
    List<String>? completedDates,
    List<SubStep>? subSteps,
    DateTime? createdAt,
  }) {
    return Habit(
      id: id ?? this.id,
      title: title ?? this.title,
      targetDate: targetDate ?? this.targetDate,
      periods: periods ?? this.periods,
      frequencyType: frequencyType ?? this.frequencyType,
      timesPerWeek: timesPerWeek ?? this.timesPerWeek,
      timesPerMonth: timesPerMonth ?? this.timesPerMonth,
      repeatInterval: repeatInterval ?? this.repeatInterval,
      startDate: startDate ?? this.startDate,
      specificWeekdays: specificWeekdays ?? this.specificWeekdays,
      colorValue: colorValue ?? this.colorValue,
      iconCodePoint: iconCodePoint ?? this.iconCodePoint,
      emoji: emoji ?? this.emoji,
      iconKey: iconKey ?? this.iconKey,
      accentColor: clearAccentColor ? null : (accentColor ?? this.accentColor),
      isFullScreenAlarm: isFullScreenAlarm ?? this.isFullScreenAlarm,
      alertHour: alertHour ?? this.alertHour,
      alertMinute: alertMinute ?? this.alertMinute,
      hasAlert: hasAlert ?? this.hasAlert,
      isMeasurable: isMeasurable ?? this.isMeasurable,
      targetValue: targetValue ?? this.targetValue,
      unit: unit ?? this.unit,
      dailyProgress: dailyProgress ?? this.dailyProgress,
      completedDates: completedDates ?? this.completedDates,
      subSteps: subSteps ?? this.subSteps,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'targetDate': targetDate.toIso8601String(),
      'periods': periods.map((p) => p.key).toList(),
      'frequencyType': frequencyType.name,
      'timesPerWeek': timesPerWeek,
      'timesPerMonth': timesPerMonth,
      'repeatInterval': repeatInterval,
      if (startDate != null) 'startDate': startDate!.toIso8601String(),
      'specificWeekdays': specificWeekdays,
      'colorValue': colorValue,
      'iconCodePoint': iconCodePoint,
      'emoji': emoji,
      'iconKey': iconKey,
      if (accentColor != null) 'accentColor': accentColor,
      'isFullScreenAlarm': isFullScreenAlarm,
      'alertHour': alertHour,
      'alertMinute': alertMinute,
      'hasAlert': hasAlert,
      'isMeasurable': isMeasurable,
      'targetValue': targetValue,
      'unit': unit,
      'dailyProgress': dailyProgress,
      'completedDates': completedDates,
      'subSteps': subSteps.map((s) => s.toJson()).toList(),
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory Habit.fromJson(Map<String, dynamic> json) {
    Map<String, int> parsedProgress = {};
    if (json['dailyProgress'] != null && json['dailyProgress'] is Map) {
      (json['dailyProgress'] as Map).forEach((k, v) {
        if (v is num) parsedProgress[k.toString()] = v.toInt();
      });
    }

    List<HabitPeriod> parsedPeriods = [HabitPeriod.morning];
    if (json['periods'] != null && json['periods'] is List) {
      parsedPeriods = (json['periods'] as List)
          .map((k) => HabitPeriod.fromKey(k.toString()))
          .toList();
    }

    final freqKey = json['frequencyType'] as String? ?? 'daily';
    final freq = FrequencyType.fromKey(freqKey);

    List<SubStep> parsedSubSteps = [];
    if (json['subSteps'] != null && json['subSteps'] is List) {
      parsedSubSteps = (json['subSteps'] as List)
          .map((s) => SubStep.fromJson(s as Map<String, dynamic>))
          .toList();
    }

    final targetDate = json['targetDate'] != null
        ? DateTime.tryParse(json['targetDate'] as String) ?? DateTime.now()
        : DateTime.now();
    final createdAt = json['createdAt'] != null
        ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
        : DateTime.now();
    final completedDatesList =
        List<String>.from(json['completedDates'] ?? []);

    DateTime? parsedStartDate = json['startDate'] != null
        ? DateTime.tryParse(json['startDate'] as String)
        : null;
    if (parsedStartDate == null) {
      if (freq == FrequencyType.once) {
        parsedStartDate = targetDate;
      } else {
        DateTime earliest = dateOnlyUtc(createdAt);
        for (final key in completedDatesList) {
          final d = DateTime.tryParse(key);
          if (d != null) {
            final dUtc = dateOnlyUtc(d);
            if (dUtc.isBefore(earliest)) {
              earliest = dUtc;
            }
          }
        }
        parsedStartDate = DateTime(earliest.year, earliest.month, earliest.day);
      }
    }

    return Habit(
      id: json['id'] as String,
      title: json['title'] as String,
      targetDate: targetDate,
      periods: parsedPeriods,
      frequencyType: freq,
      timesPerWeek: json['timesPerWeek'] as int? ?? 3,
      timesPerMonth: json['timesPerMonth'] as int? ?? 0,
      repeatInterval: ((json['repeatInterval'] as num?)?.toInt() ?? 2).clamp(2, 365),
      startDate: parsedStartDate,
      specificWeekdays: (json['specificWeekdays'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          [1, 2, 3, 4, 5, 6, 7],
      colorValue: json['colorValue'] as int? ?? 0xFF4C6653,
      iconCodePoint: json['iconCodePoint'] as int? ?? Icons.spa_rounded.codePoint,
      emoji: ((json['emoji'] as String?)?.trim().isNotEmpty == true)
          ? (json['emoji'] as String).trim()
          : '✅',
      iconKey: ((json['iconKey'] as String?)?.trim().isNotEmpty == true)
          ? (json['iconKey'] as String).trim()
          : HabitIconCatalog.iconKeyFromEmoji(json['emoji'] as String?),
      accentColor: (json['accentColor'] as num?)?.toInt(),
      isFullScreenAlarm: json['isFullScreenAlarm'] as bool? ?? false,
      alertHour: json['alertHour'] as int? ?? 8,
      alertMinute: json['alertMinute'] as int? ?? 0,
      hasAlert: json['hasAlert'] as bool? ?? false,
      isMeasurable: json['isMeasurable'] as bool? ?? false,
      targetValue: json['targetValue'] as int?,
      unit: json['unit'] as String?,
      dailyProgress: parsedProgress,
      completedDates: completedDatesList,
      subSteps: parsedSubSteps,
      createdAt: createdAt,
    );
  }
}
