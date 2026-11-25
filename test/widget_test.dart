import 'package:flutter_test/flutter_test.dart';
import 'package:calm_companion/models/habit.dart';

void main() {
  test('Mizan 360 - Habit Periods, Frequency and Custom Colors', () {
    final habit = Habit(
      id: 'h_period_test',
      title: 'Mindful Morning Meditation',
      periods: [HabitPeriod.morning, HabitPeriod.evening],
      frequencyType: FrequencyType.weeklyDays,
      specificWeekdays: [1, 3, 5],
      colorValue: 0xFF506856,
      isMeasurable: true,
      targetValue: 15,
      unit: 'breaths',
    );

    expect(habit.earliestPeriod, HabitPeriod.morning);
    expect(habit.isCompletedToday, isFalse);

    // Increment progress
    final updated = habit.updateProgress(15);
    expect(updated.currentProgressToday, 15);
    expect(updated.isCompletedToday, isTrue);

    // Serialization test
    final json = updated.toJson();
    final restored = Habit.fromJson(json);

    expect(restored.id, 'h_period_test');
    expect(restored.periods.length, 2);
    expect(restored.periods.contains(HabitPeriod.morning), isTrue);
    expect(restored.periods.contains(HabitPeriod.evening), isTrue);
    expect(restored.colorValue, 0xFF506856);
    expect(restored.isCompletedToday, isTrue);
  });

  test('Mizan 360 - Completed items sorting behavior test', () {
    final h1 = Habit(
      id: '1',
      title: 'Morning Yoga',
      periods: [HabitPeriod.morning],
    );
    final h2 = Habit(
      id: '2',
      title: 'Evening Reflection',
      periods: [HabitPeriod.evening],
    );

    // Complete h1
    final h1Done = h1.toggleToday();
    final list = [h1Done, h2];

    // Sorting rule: uncompleted first by period, completed last
    list.sort((a, b) {
      final aDone = a.isCompletedToday;
      final bDone = b.isCompletedToday;
      if (aDone != bDone) return aDone ? 1 : -1;
      return a.earliestPeriod.priority.compareTo(b.earliestPeriod.priority);
    });

    expect(list.first.id, '2'); // h2 (uncompleted) is first
    expect(list.last.id, '1'); // h1Done (completed) is at the bottom
  });
}
