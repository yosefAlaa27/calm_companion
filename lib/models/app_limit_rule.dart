enum LimitMethod {
  useLimit,
  launchCount,
  waitTimer,
  mindfulPause,
  specificIntervals,
  quickBlock;

  static LimitMethod fromKey(String? key) {
    for (final m in LimitMethod.values) {
      if (m.name == key) return m;
    }
    return LimitMethod.useLimit;
  }
}

/// A daily time window in local clock minutes [0..1439].
/// When [endMinute] < [startMinute], the interval crosses midnight.
class TimeIntervalRange {
  final int startMinute;
  final int endMinute;

  const TimeIntervalRange({
    required this.startMinute,
    required this.endMinute,
  });

  bool get crossesMidnight => endMinute < startMinute;

  bool get isValid =>
      startMinute >= 0 &&
      startMinute < 1440 &&
      endMinute >= 0 &&
      endMinute < 1440 &&
      startMinute != endMinute;

  List<(int, int)> _segments() {
    if (!crossesMidnight) {
      return [(startMinute, endMinute)];
    }
    return [(startMinute, 1440), (0, endMinute)];
  }

  bool overlaps(TimeIntervalRange other) {
    for (final a in _segments()) {
      for (final b in other._segments()) {
        if (a.$1 < b.$2 && b.$1 < a.$2) {
          return true;
        }
      }
    }
    return false;
  }

  /// Checks whether [now] falls inside this interval given [activeDays] (1=Mon..7=Sun).
  bool matches(DateTime now, Set<int> activeDays) {
    if (!isValid) return false;
    final mins = now.hour * 60 + now.minute;
    if (!crossesMidnight) {
      return activeDays.contains(now.weekday) &&
          mins >= startMinute &&
          mins < endMinute;
    }
    // Crosses midnight: evening portion belongs to today's weekday,
    // early-morning portion belongs to yesterday's weekday.
    if (mins >= startMinute) {
      return activeDays.contains(now.weekday);
    }
    if (mins < endMinute) {
      final prevWeekday = now.weekday == 1 ? 7 : now.weekday - 1;
      return activeDays.contains(prevWeekday);
    }
    return false;
  }

  int nextEndMs(DateTime now) {
    final mins = now.hour * 60 + now.minute;
    final endHour = endMinute ~/ 60;
    final endMin = endMinute % 60;
    if (crossesMidnight && mins >= startMinute) {
      return DateTime(now.year, now.month, now.day + 1, endHour, endMin)
          .millisecondsSinceEpoch;
    }
    return DateTime(now.year, now.month, now.day, endHour, endMin)
        .millisecondsSinceEpoch;
  }

  String formatLabel({required bool isAr}) {
    String fmt(int totalMins) {
      final h24 = (totalMins ~/ 60) % 24;
      final m = totalMins % 60;
      final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
      final p = h24 < 12 ? (isAr ? 'ص' : 'AM') : (isAr ? 'م' : 'PM');
      return '${h12.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} $p';
    }

    return '${fmt(startMinute)} – ${fmt(endMinute)}';
  }

  Map<String, dynamic> toJson() => {
        'startMinute': startMinute,
        'endMinute': endMinute,
      };

  factory TimeIntervalRange.fromJson(Map<String, dynamic> json) =>
      TimeIntervalRange(
        startMinute: (json['startMinute'] as num?)?.toInt() ?? 0,
        endMinute: (json['endMinute'] as num?)?.toInt() ?? 0,
      );

  static TimeIntervalRange? findActive(
    List<TimeIntervalRange> intervals,
    Set<int> activeDays,
    DateTime now,
  ) {
    for (final range in intervals) {
      if (range.matches(now, activeDays)) {
        return range;
      }
    }
    return null;
  }
}

enum LimitPeriod {
  hour,
  day;

  static LimitPeriod fromKey(String? key) =>
      key == 'hour' ? LimitPeriod.hour : LimitPeriod.day;
}

enum WaitPhase {
  useWindow,
  waitWindow;

  static WaitPhase fromKey(String? key) =>
      key == 'waitWindow' ? WaitPhase.waitWindow : WaitPhase.useWindow;
}

/// One limit rule per app package.
class AppLimitRule {
  final String packageName;
  final LimitMethod method;
  final int allowedMinutes;
  final int allowedLaunches;
  final LimitPeriod period;
  final int useMinutes;
  final int waitMinutes;
  final int pauseSeconds;
  final int sessionMinutes;
  final int sessionsPerDay;
  final Set<int> activeDays; // 1 (Mon) .. 7 (Sun)
  final bool enabled;
  final bool fullDay;
  final List<TimeIntervalRange> intervals;
  final int quickBlockEndMs;
  final String? motivationalText;
  final String? groupId;
  final int groupNumber;
  final bool sharedGroupCounter;
  final int pausedUntilMs;
  final int updatedAtMs;

  const AppLimitRule({
    required this.packageName,
    required this.method,
    this.allowedMinutes = 30,
    this.allowedLaunches = 5,
    this.period = LimitPeriod.day,
    this.useMinutes = 30,
    this.waitMinutes = 30,
    this.pauseSeconds = 5,
    this.sessionMinutes = 5,
    this.sessionsPerDay = 10,
    this.activeDays = const {1, 2, 3, 4, 5, 6, 7},
    this.enabled = true,
    this.fullDay = true,
    this.intervals = const [],
    this.quickBlockEndMs = 0,
    this.motivationalText,
    this.groupId,
    this.groupNumber = 0,
    this.sharedGroupCounter = false,
    this.pausedUntilMs = 0,
    this.updatedAtMs = 0,
  });

  bool isActiveOnWeekday(int weekday) => activeDays.contains(weekday);

  bool get isPausedIndefinitely => !enabled;

  bool isTimedPausedAt(int nowMs) => enabled && pausedUntilMs > nowMs;

  bool isPausedAt(int nowMs) => !enabled || (pausedUntilMs > 0 && nowMs < pausedUntilMs);

  int remainingPauseMs(int nowMs) =>
      isTimedPausedAt(nowMs) ? (pausedUntilMs - nowMs) : 0;

  bool get isQuickBlockExpired =>
      method == LimitMethod.quickBlock &&
      quickBlockEndMs > 0 &&
      DateTime.now().millisecondsSinceEpoch >= quickBlockEndMs;

  String summaryText({required bool isAr}) {
    switch (method) {
      case LimitMethod.useLimit:
        final p = period == LimitPeriod.hour
            ? (isAr ? 'ساعياً' : 'hourly')
            : (isAr ? 'يومياً' : 'daily');
        final h = allowedMinutes ~/ 60;
        final m = allowedMinutes % 60;
        if (isAr) {
          final dur = h > 0 && m > 0
              ? '$h س $m د'
              : (h > 0 ? '$h س' : '$m د');
          return '$dur $p';
        }
        final dur = h > 0 && m > 0
            ? '${h}h ${m}m'
            : (h > 0 ? '${h}h' : '${m}m');
        return '$dur $p';
      case LimitMethod.launchCount:
        final p = period == LimitPeriod.hour
            ? (isAr ? 'ساعياً' : 'hourly')
            : (isAr ? 'يومياً' : 'daily');
        return isAr
            ? '$allowedLaunches فتحات $p'
            : '$allowedLaunches launches $p';
      case LimitMethod.waitTimer:
        return isAr
            ? 'انتظار $waitMinutes د بعد استخدام $useMinutes د'
            : '$waitMinutes min wait after $useMinutes min use';
      case LimitMethod.mindfulPause:
        return isAr
            ? 'وقفة تأمل · $pauseSeconds ث · $sessionsPerDay جلسات/يوم'
            : 'Mindful pause · $pauseSeconds s · $sessionsPerDay sessions/day';
      case LimitMethod.specificIntervals:
        if (fullDay || intervals.isEmpty) {
          return isAr ? 'حظر طوال اليوم' : 'Blocked full day';
        }
        if (intervals.length == 1) {
          return intervals.first.formatLabel(isAr: isAr);
        }
        return isAr
            ? '${intervals.length} فترات زمنية'
            : '${intervals.length} time intervals';
      case LimitMethod.quickBlock:
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final leftMin = ((quickBlockEndMs - nowMs) / 60000).ceil();
        if (leftMin <= 0) {
          return isAr ? 'حظر سريع · منتهي' : 'Quick block · expired';
        }
        final h = leftMin ~/ 60;
        final m = leftMin % 60;
        if (isAr) {
          final dur = h > 0 ? '$h س $m د' : '$m د';
          return 'حظر سريع · متبقي $dur';
        }
        final dur = h > 0 ? '${h}h ${m}m' : '${m}m';
        return 'Quick block · $dur left';
    }
  }

  AppLimitRule copyWith({
    String? packageName,
    LimitMethod? method,
    int? allowedMinutes,
    int? allowedLaunches,
    LimitPeriod? period,
    int? useMinutes,
    int? waitMinutes,
    int? pauseSeconds,
    int? sessionMinutes,
    int? sessionsPerDay,
    Set<int>? activeDays,
    bool? enabled,
    bool? fullDay,
    List<TimeIntervalRange>? intervals,
    int? quickBlockEndMs,
    String? motivationalText,
    String? groupId,
    int? groupNumber,
    bool? sharedGroupCounter,
    int? pausedUntilMs,
    int? updatedAtMs,
  }) {
    return AppLimitRule(
      packageName: packageName ?? this.packageName,
      method: method ?? this.method,
      allowedMinutes: allowedMinutes ?? this.allowedMinutes,
      allowedLaunches: allowedLaunches ?? this.allowedLaunches,
      period: period ?? this.period,
      useMinutes: useMinutes ?? this.useMinutes,
      waitMinutes: waitMinutes ?? this.waitMinutes,
      pauseSeconds: pauseSeconds ?? this.pauseSeconds,
      sessionMinutes: sessionMinutes ?? this.sessionMinutes,
      sessionsPerDay: sessionsPerDay ?? this.sessionsPerDay,
      activeDays: activeDays ?? this.activeDays,
      enabled: enabled ?? this.enabled,
      fullDay: fullDay ?? this.fullDay,
      intervals: intervals ?? this.intervals,
      quickBlockEndMs: quickBlockEndMs ?? this.quickBlockEndMs,
      motivationalText: motivationalText ?? this.motivationalText,
      groupId: groupId ?? this.groupId,
      groupNumber: groupNumber ?? this.groupNumber,
      sharedGroupCounter: sharedGroupCounter ?? this.sharedGroupCounter,
      pausedUntilMs: pausedUntilMs ?? this.pausedUntilMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'packageName': packageName,
        'method': method.name,
        'allowedMinutes': allowedMinutes,
        'allowedLaunches': allowedLaunches,
        'period': period.name,
        'useMinutes': useMinutes,
        'waitMinutes': waitMinutes,
        'pauseSeconds': pauseSeconds,
        'sessionMinutes': sessionMinutes,
        'sessionsPerDay': sessionsPerDay,
        'activeDays': activeDays.toList()..sort(),
        'enabled': enabled,
        'fullDay': fullDay,
        'intervals': intervals.map((e) => e.toJson()).toList(),
        'quickBlockEndMs': quickBlockEndMs,
        if (motivationalText != null) 'motivationalText': motivationalText,
        if (groupId != null) 'groupId': groupId,
        if (groupNumber > 0) 'groupNumber': groupNumber,
        'sharedGroupCounter': sharedGroupCounter,
        'pausedUntilMs': pausedUntilMs,
        if (updatedAtMs > 0) 'updatedAtMs': updatedAtMs,
      };

  factory AppLimitRule.fromJson(Map<String, dynamic> json) {
    final daysRaw = json['activeDays'];
    final days = daysRaw is List
        ? daysRaw.map((e) => (e as num).toInt()).toSet()
        : const <int>{1, 2, 3, 4, 5, 6, 7};
    final intervalsRaw = json['intervals'];
    final parsedIntervals = intervalsRaw is List
        ? intervalsRaw
            .whereType<Map>()
            .map((e) => TimeIntervalRange.fromJson(Map<String, dynamic>.from(e)))
            .where((r) => r.isValid)
            .toList()
        : const <TimeIntervalRange>[];
    return AppLimitRule(
      packageName: json['packageName'] as String? ?? '',
      method: LimitMethod.fromKey(json['method'] as String?),
      allowedMinutes: (json['allowedMinutes'] as num?)?.toInt() ?? 30,
      allowedLaunches: (json['allowedLaunches'] as num?)?.toInt() ?? 5,
      period: LimitPeriod.fromKey(json['period'] as String?),
      useMinutes: (json['useMinutes'] as num?)?.toInt() ?? 30,
      waitMinutes: (json['waitMinutes'] as num?)?.toInt() ?? 30,
      pauseSeconds: (json['pauseSeconds'] as num?)?.toInt() ?? 5,
      sessionMinutes: (json['sessionMinutes'] as num?)?.toInt() ?? 5,
      sessionsPerDay: (json['sessionsPerDay'] as num?)?.toInt() ?? 10,
      activeDays: days.isEmpty ? const {1, 2, 3, 4, 5, 6, 7} : days,
      enabled: json['enabled'] as bool? ?? true,
      fullDay: json['fullDay'] as bool? ?? true,
      intervals: parsedIntervals,
      quickBlockEndMs: (json['quickBlockEndMs'] as num?)?.toInt() ?? 0,
      motivationalText: json['motivationalText'] as String?,
      groupId: json['groupId'] as String?,
      groupNumber: (json['groupNumber'] as num?)?.toInt() ?? 0,
      sharedGroupCounter: json['sharedGroupCounter'] as bool? ?? false,
      pausedUntilMs: (json['pausedUntilMs'] as num?)?.toInt() ?? 0,
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class AppRuleState {
  final String periodKey;
  final int usedSecondsInPeriod;
  final int launchesInPeriod;
  final int lastLeftForegroundMs;
  final bool warn60Sent;
  final WaitPhase waitPhase;
  final int waitUseSeconds;
  final int waitUntilMs;
  final String sessionDateKey;
  final double sessionsUsedToday;
  final int activeSessionRemainingSec;
  final int activeSessionTotalSec;
  final int activeSessionElapsedSec;
  final int lastLeftSessionMs;
  final double activeSessionReserved;

  const AppRuleState({
    this.periodKey = '',
    this.usedSecondsInPeriod = 0,
    this.launchesInPeriod = 0,
    this.lastLeftForegroundMs = 0,
    this.warn60Sent = false,
    this.waitPhase = WaitPhase.useWindow,
    this.waitUseSeconds = 0,
    this.waitUntilMs = 0,
    this.sessionDateKey = '',
    this.sessionsUsedToday = 0.0,
    this.activeSessionRemainingSec = 0,
    this.activeSessionTotalSec = 0,
    this.activeSessionElapsedSec = 0,
    this.lastLeftSessionMs = 0,
    this.activeSessionReserved = 0.0,
  });

  bool get hasActiveSession => activeSessionRemainingSec > 0;

  AppRuleState copyWith({
    String? periodKey,
    int? usedSecondsInPeriod,
    int? launchesInPeriod,
    int? lastLeftForegroundMs,
    bool? warn60Sent,
    WaitPhase? waitPhase,
    int? waitUseSeconds,
    int? waitUntilMs,
    String? sessionDateKey,
    double? sessionsUsedToday,
    int? activeSessionRemainingSec,
    int? activeSessionTotalSec,
    int? activeSessionElapsedSec,
    int? lastLeftSessionMs,
    double? activeSessionReserved,
  }) {
    return AppRuleState(
      periodKey: periodKey ?? this.periodKey,
      usedSecondsInPeriod: usedSecondsInPeriod ?? this.usedSecondsInPeriod,
      launchesInPeriod: launchesInPeriod ?? this.launchesInPeriod,
      lastLeftForegroundMs: lastLeftForegroundMs ?? this.lastLeftForegroundMs,
      warn60Sent: warn60Sent ?? this.warn60Sent,
      waitPhase: waitPhase ?? this.waitPhase,
      waitUseSeconds: waitUseSeconds ?? this.waitUseSeconds,
      waitUntilMs: waitUntilMs ?? this.waitUntilMs,
      sessionDateKey: sessionDateKey ?? this.sessionDateKey,
      sessionsUsedToday: sessionsUsedToday ?? this.sessionsUsedToday,
      activeSessionRemainingSec:
          activeSessionRemainingSec ?? this.activeSessionRemainingSec,
      activeSessionTotalSec:
          activeSessionTotalSec ?? this.activeSessionTotalSec,
      activeSessionElapsedSec:
          activeSessionElapsedSec ?? this.activeSessionElapsedSec,
      lastLeftSessionMs: lastLeftSessionMs ?? this.lastLeftSessionMs,
      activeSessionReserved:
          activeSessionReserved ?? this.activeSessionReserved,
    );
  }
}
