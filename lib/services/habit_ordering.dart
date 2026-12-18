import '../models/habit.dart';

/// Single source of truth for ordering scheduled habits on a given [date].
/// Used by both the Today screen (`HomeScreen`) and the home-screen widget
/// snapshot export (`StorageService.syncHomeWidget`) so app and widget always
/// display habits in the exact same order.
///
/// Global behavior: completed habits ALWAYS move immediately to the bottom of
/// the displayed list (and to the bottom of any filtered category), while
/// preserving custom or period ordering within incomplete and completed groups.
List<Habit> orderHabitsForDate(
  List<Habit> allHabits, {
  required DateTime date,
  required int startOfWeek,
  required String sortMode,
  String completedDisplayMode = 'bottom',
  required List<String> customOrder,
  HabitPeriod? periodFilter,
}) {
  final scheduled = allHabits.where((h) {
    if (!h.isScheduledFor(date, startOfWeek: startOfWeek)) return false;
    if (periodFilter != null && !h.periods.contains(periodFilter)) return false;
    return true;
  }).toList();

  final orderIndex = <String, int>{};
  for (int i = 0; i < customOrder.length; i++) {
    orderIndex.putIfAbsent(customOrder[i], () => i);
  }
  final useCustom = sortMode == 'custom';

  int compareCore(Habit a, Habit b) {
    if (useCustom) {
      final idxA = orderIndex[a.id];
      final idxB = orderIndex[b.id];
      if (idxA != null && idxB != null) return idxA.compareTo(idxB);
      if (idxA != null) return -1;
      if (idxB != null) return 1;
    }
    final periodComp =
        a.earliestPeriod.priority.compareTo(b.earliestPeriod.priority);
    if (periodComp != 0) return periodComp;
    return a.title.compareTo(b.title);
  }

  final moveCompletedToBottom = completedDisplayMode != 'inline';

  scheduled.sort((a, b) {
    if (moveCompletedToBottom) {
      final aDone = a.isCompletedOn(date);
      final bDone = b.isCompletedOn(date);
      if (aDone != bDone) return aDone ? 1 : -1;
    }
    return compareCore(a, b);
  });

  return scheduled;
}
