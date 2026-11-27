class UsageEventRecord {
  final String packageName;
  final DateTime timestamp;
  final bool isResumed;

  const UsageEventRecord({
    required this.packageName,
    required this.timestamp,
    required this.isResumed,
  });
}

/// Pure function that buckets Android UsageEvents (ACTIVITY_RESUMED / PAUSED)
/// into 48 half-hour buckets (00:00..23:30) in minutes.
/// For 'week' (dayCount=7) and 'month' (dayCount=30), returns the average per bucket.
List<double> buildBuckets(
  List<UsageEventRecord> events,
  String range, {
  Set<String> excludedPackages = const {},
  int? dayCountOverride,
}) {
  final buckets = List<double>.filled(48, 0.0);
  if (events.isEmpty) return buckets;

  final sorted = events
      .where((e) => !excludedPackages.contains(e.packageName))
      .toList()
    ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

  final Map<String, DateTime> activeStart = {};

  for (final ev in sorted) {
    if (ev.isResumed) {
      activeStart[ev.packageName] = ev.timestamp;
    } else {
      final start = activeStart.remove(ev.packageName);
      if (start != null && ev.timestamp.isAfter(start)) {
        _distributeInterval(buckets, start, ev.timestamp);
      }
    }
  }

  final int divisor = dayCountOverride ??
      (range == 'week' ? 7 : (range == 'month' ? 30 : 1));
  if (divisor > 1) {
    for (int i = 0; i < 48; i++) {
      buckets[i] = buckets[i] / divisor;
    }
  }
  return buckets;
}

void _distributeInterval(List<double> buckets, DateTime start, DateTime end) {
  var cursor = start;
  while (cursor.isBefore(end)) {
    final minuteOfDay = cursor.hour * 60 + cursor.minute;
    final bucketIdx = (minuteOfDay ~/ 30).clamp(0, 47);

    final nextBucketMinute = ((minuteOfDay ~/ 30) + 1) * 30;
    final nextBoundary = DateTime(
      cursor.year,
      cursor.month,
      cursor.day,
    ).add(Duration(minutes: nextBucketMinute));

    final segmentEnd = end.isBefore(nextBoundary) ? end : nextBoundary;
    final mins = segmentEnd.difference(cursor).inSeconds / 60.0;
    if (mins > 0) {
      buckets[bucketIdx] += mins;
    }
    cursor = segmentEnd;
  }
}
