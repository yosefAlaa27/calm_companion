import 'package:flutter_test/flutter_test.dart';
import 'package:calm_companion/models/habit.dart';

void main() {
  group('Habit startDate scheduling, statistics, and migration', () {
    test('Habit is never scheduled before startDate for daily, weekly, and once', () {
      final start = DateTime(2026, 12, 10);

      final daily = Habit(
        id: 'd1',
        title: 'Daily',
        frequencyType: FrequencyType.daily,
        startDate: start,
      );
      expect(daily.isScheduledFor(DateTime(2026, 12, 9)), isFalse);
      expect(daily.isScheduledFor(DateTime(2026, 12, 10)), isTrue);
      expect(daily.isScheduledFor(DateTime(2026, 12, 12)), isTrue);

      final weekly = Habit(
        id: 'w1',
        title: 'Weekly',
        frequencyType: FrequencyType.weeklyDays,
        specificWeekdays: [DateTime.wednesday, DateTime.friday],
        startDate: DateTime(2026, 12, 11), // Friday
      );
      expect(weekly.isScheduledFor(DateTime(2026, 12, 9)), isFalse); // Wed before start
      expect(weekly.isScheduledFor(DateTime(2026, 12, 11)), isTrue); // Fri on start
      expect(weekly.isScheduledFor(DateTime(2026, 12, 16)), isTrue); // Wed after start

      final once = Habit(
        id: 'o1',
        title: 'Once',
        frequencyType: FrequencyType.once,
        startDate: DateTime(2026, 12, 15),
        targetDate: DateTime(2026, 12, 15),
      );
      expect(once.isScheduledFor(DateTime(2026, 12, 14)), isFalse);
      expect(once.isScheduledFor(DateTime(2026, 12, 15)), isTrue);
      expect(once.isScheduledFor(DateTime(2026, 12, 16)), isFalse);
    });

    test('Future startDate is not due today and has 0 streak / 0 completions', () {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final futureStart = today.add(const Duration(days: 5));

      final futureHabit = Habit(
        id: 'f1',
        title: 'Future',
        frequencyType: FrequencyType.daily,
        startDate: futureStart,
        completedDates: [Habit.formatDateKey(today)],
      );

      expect(futureHabit.isScheduledFor(today), isFalse);
      expect(futureHabit.isScheduledFor(futureStart), isTrue);
      expect(futureHabit.totalCompletions, 0);
      expect(calculateHabitStreak(futureHabit, asOf: today), 0);
      expect(futureHabit.completionRateForMonth(now.year, now.month), 0.0);
    });

    test('Past startDate counts completions, rate, and streak only from startDate', () {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final start = today.subtract(const Duration(days: 2));
      final beforeStart = today.subtract(const Duration(days: 4));

      final habit = Habit(
        id: 'p1',
        title: 'Past Start',
        frequencyType: FrequencyType.daily,
        startDate: start,
        completedDates: [
          Habit.formatDateKey(beforeStart), // should be ignored
          Habit.formatDateKey(start),
          Habit.formatDateKey(today.subtract(const Duration(days: 1))),
          Habit.formatDateKey(today),
        ],
      );

      expect(habit.totalCompletions, 3);
      expect(calculateHabitStreak(habit, asOf: today), 3);
    });

    test('Migration uses earlier of createdAt and first completion date when startDate is missing', () {
      final jsonWithEarlierCompletion = {
        'id': 'm1',
        'title': 'Migrated',
        'frequencyType': 'daily',
        'createdAt': '2026-12-05T10:00:00.000',
        'completedDates': ['2026-12-01', '2026-12-06'],
      };
      final h1 = Habit.fromJson(jsonWithEarlierCompletion);
      expect(Habit.formatDateKey(h1.startDate!), '2026-12-01');

      final jsonWithEarlierCreated = {
        'id': 'm2',
        'title': 'Migrated 2',
        'frequencyType': 'daily',
        'createdAt': '2026-11-20T10:00:00.000',
        'completedDates': ['2026-12-01'],
      };
      final h2 = Habit.fromJson(jsonWithEarlierCreated);
      expect(Habit.formatDateKey(h2.startDate!), '2026-11-20');
    });
  });
}
