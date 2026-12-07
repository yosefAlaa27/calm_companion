import 'package:flutter_test/flutter_test.dart';
import 'package:calm_companion/services/wellbeing_buckets.dart';

void main() {
  test('buildBuckets aggregates 48 half-hour buckets and averages for week/month', () {
    final day = DateTime(2026, 11, 27, 10, 0);
    final events = [
      UsageEventRecord(
        packageName: 'com.example.app',
        timestamp: day, // 10:00 -> bucket 20
        isResumed: true,
      ),
      UsageEventRecord(
        packageName: 'com.example.app',
        timestamp: day.add(const Duration(minutes: 21)), // 10:21 -> 21 mins in bucket 20
        isResumed: false,
      ),
    ];

    final dayBuckets = buildBuckets(events, 'day');
    expect(dayBuckets.length, 48);
    expect(dayBuckets[20], closeTo(21.0, 0.01));

    final weekBuckets = buildBuckets(events, 'week');
    expect(weekBuckets[20], closeTo(3.0, 0.01)); // 21 / 7 = 3

    final monthBuckets = buildBuckets(events, 'month');
    expect(monthBuckets[20], closeTo(0.7, 0.01)); // 21 / 30 = 0.7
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
