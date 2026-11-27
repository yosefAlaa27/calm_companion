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
}
