import 'package:flutter_test/flutter_test.dart';
import 'package:calm_companion/services/wellbeing_buckets.dart';

void main() {
  test('buildBuckets aggregates 24 hourly buckets and averages for week/month', () {
    final day = DateTime(2026, 11, 27, 10, 0);
    final events = [
      UsageEventRecord(
        packageName: 'com.example.app',
        timestamp: day, // 10:00 -> bucket 10
        isResumed: true,
      ),
      UsageEventRecord(
        packageName: 'com.example.app',
        timestamp: day.add(const Duration(minutes: 21)), // 10:21 -> 21 mins in bucket 10
        isResumed: false,
      ),
    ];

    final dayBuckets = buildBuckets(events, 'day');
    expect(dayBuckets.length, 24);
    expect(dayBuckets[10], closeTo(21.0, 0.01));

    final weekBuckets = buildBuckets(events, 'week');
    expect(weekBuckets[10], closeTo(3.0, 0.01)); // 21 / 7 = 3

    final monthBuckets = buildBuckets(events, 'month');
    expect(monthBuckets[10], closeTo(0.7, 0.01)); // 21 / 30 = 0.7
  });

  test('buildBuckets splits across clock-hour boundaries and caps each hour at 60m', () {
    // 11:00–12:00 -> one full bar (60m) at hour 11
    final fullHourEvents = [
      UsageEventRecord(
        packageName: 'com.example.a',
        timestamp: DateTime(2026, 11, 27, 11, 0),
        isResumed: true,
      ),
      UsageEventRecord(
        packageName: 'com.example.a',
        timestamp: DateTime(2026, 11, 27, 12, 0),
        isResumed: false,
      ),
    ];
    final fullHour = buildBuckets(fullHourEvents, 'day');
    expect(fullHour[11], closeTo(60.0, 0.01));
    expect(fullHour[12], 0.0);

    // 11:30–12:30 -> two half bars (30m at 11, 30m at 12)
    final splitHourEvents = [
      UsageEventRecord(
        packageName: 'com.example.a',
        timestamp: DateTime(2026, 11, 27, 11, 30),
        isResumed: true,
      ),
      UsageEventRecord(
        packageName: 'com.example.a',
        timestamp: DateTime(2026, 11, 27, 12, 30),
        isResumed: false,
      ),
    ];
    final splitHour = buildBuckets(splitHourEvents, 'day');
    expect(splitHour[11], closeTo(30.0, 0.01));
    expect(splitHour[12], closeTo(30.0, 0.01));

    // Overlapping packages in the same hour never exceed 60m
    final overlapEvents = [
      UsageEventRecord(
        packageName: 'com.example.a',
        timestamp: DateTime(2026, 11, 27, 14, 0),
        isResumed: true,
      ),
      UsageEventRecord(
        packageName: 'com.example.a',
        timestamp: DateTime(2026, 11, 27, 14, 45),
        isResumed: false,
      ),
      UsageEventRecord(
        packageName: 'com.example.b',
        timestamp: DateTime(2026, 11, 27, 14, 15),
        isResumed: true,
      ),
      UsageEventRecord(
        packageName: 'com.example.b',
        timestamp: DateTime(2026, 11, 27, 14, 55),
        isResumed: false,
      ),
    ];
    final capped = buildBuckets(overlapEvents, 'day');
    expect(capped[14], lessThanOrEqualTo(60.0));
  });

  test('buildWeeklyDayBuckets produces 7 daily bars respecting firstWeekday and midnight splits', () {
    // 2026-12-06 is Sunday, 2026-12-07 is Monday
    final sunNight = DateTime(2026, 12, 6, 23, 50);
    final monEnd = DateTime(2026, 12, 7, 0, 20);
    final events = [
      UsageEventRecord(
        packageName: 'com.example.app',
        timestamp: sunNight,
        isResumed: true,
      ),
      UsageEventRecord(
        packageName: 'com.example.app',
        timestamp: monEnd,
        isResumed: false,
      ),
    ];

    final bars = buildWeeklyDayBuckets(events, firstWeekday: DateTime.sunday);
    expect(bars.length, 7);
    expect(bars[0], closeTo(10.0, 0.01)); // Sun 23:50..00:00
    expect(bars[1], closeTo(20.0, 0.01)); // Mon 00:00..00:20
    expect(bars[2], 0.0);
  });
}
