enum LimitMethod {
  useLimit,
  launchCount,
  waitTimer,
  mindfulPause;

  static LimitMethod fromKey(String? key) {
    for (final m in LimitMethod.values) {
      if (m.name == key) return m;
    }
    return LimitMethod.useLimit;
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

  const AppLimitRule({
    required this.packageName,
    required this.method,
    this.allowedMinutes = 30,
    this.allowedLaunches = 5,
    this.period = LimitPeriod.day,
    this.useMinutes = 30,
    this.waitMinutes = 30,
    this.pauseSeconds = 5,
    this.sessionMinutes = 10,
    this.sessionsPerDay = 10,
    this.activeDays = const {1, 2, 3, 4, 5, 6, 7},
    this.enabled = true,
  });

  bool isActiveOnWeekday(int weekday) => activeDays.contains(weekday);

  String summaryText({required bool isAr}) {
    switch (method) {
      case LimitMethod.useLimit:
        final p = period == LimitPeriod.hour
            ? (isAr ? 'ساعياً' : 'hourly')
            : (isAr ? 'يومياً' : 'daily');
        return isAr ? '$allowedMinutes د $p' : '$allowedMinutes min $p';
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
      };

  factory AppLimitRule.fromJson(Map<String, dynamic> json) {
    final daysRaw = json['activeDays'];
    final days = daysRaw is List
        ? daysRaw.map((e) => (e as num).toInt()).toSet()
        : const <int>{1, 2, 3, 4, 5, 6, 7};
    return AppLimitRule(
      packageName: json['packageName'] as String? ?? '',
      method: LimitMethod.fromKey(json['method'] as String?),
      allowedMinutes: (json['allowedMinutes'] as num?)?.toInt() ?? 30,
      allowedLaunches: (json['allowedLaunches'] as num?)?.toInt() ?? 5,
      period: LimitPeriod.fromKey(json['period'] as String?),
      useMinutes: (json['useMinutes'] as num?)?.toInt() ?? 30,
      waitMinutes: (json['waitMinutes'] as num?)?.toInt() ?? 30,
      pauseSeconds: (json['pauseSeconds'] as num?)?.toInt() ?? 5,
      sessionMinutes: (json['sessionMinutes'] as num?)?.toInt() ?? 10,
      sessionsPerDay: (json['sessionsPerDay'] as num?)?.toInt() ?? 10,
      activeDays: days.isEmpty ? const {1, 2, 3, 4, 5, 6, 7} : days,
      enabled: json['enabled'] as bool? ?? true,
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
