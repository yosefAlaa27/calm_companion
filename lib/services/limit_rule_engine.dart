import '../models/app_limit_rule.dart';

enum RuleEventType {
  appEnteredForeground,
  foregroundTick,
  backgroundTick,
  appLeftForeground,
  appClosedFromRecents,
  mindfulPauseEnter,
  mindfulPauseExit,
  endSessionTapped,
}

class RuleEvent {
  final RuleEventType type;
  final DateTime now;
  final int elapsedSeconds;
  final bool screenOn;

  const RuleEvent({
    required this.type,
    required this.now,
    this.elapsedSeconds = 1,
    this.screenOn = true,
  });
}

enum RuleDecisionType {
  allow,
  warn60s,
  block,
  showMindfulPause,
  updateSessionBubble,
  endSessionAndGoHome,
}

class RuleDecision {
  final RuleDecisionType type;
  final AppRuleState nextState;
  final int? unlocksAtMs;
  final double? remainingSessions;
  final bool refundedHalf;

  const RuleDecision({
    required this.type,
    required this.nextState,
    this.unlocksAtMs,
    this.remainingSessions,
    this.refundedHalf = false,
  });
}

/// Pure, testable rule evaluation engine for Digital Wellbeing Limits.
class LimitRuleEngine {
  static const int launchDebounceMs = 10 * 1000;
  static const Duration sessionAwayTimeout = Duration(minutes: 30);
  static const int sessionAwayTimeoutMs = 30 * 60 * 1000;
  static const int limitWarningLeadSeconds = 60;

  static String dayKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  static String hourKey(DateTime dt) =>
      '${dayKey(dt)}-${dt.hour.toString().padLeft(2, '0')}';

  static int nextDayStartMs(DateTime dt) =>
      DateTime(dt.year, dt.month, dt.day + 1).millisecondsSinceEpoch;

  static int nextHourStartMs(DateTime dt) =>
      DateTime(dt.year, dt.month, dt.day, dt.hour + 1).millisecondsSinceEpoch;

  static String formatSessionCount(double value) {
    if ((value - value.roundToDouble()).abs() < 0.001) {
      return value.round().toString();
    }
    return value.toStringAsFixed(1);
  }

  static RuleDecision evaluate(
    AppLimitRule rule,
    AppRuleState state,
    RuleEvent event,
  ) {
    final now = event.now;
    final nowMs = now.millisecondsSinceEpoch;

    // Paused rule (indefinitely or until pausedUntilMs) => completely unrestricted
    if (rule.isPausedAt(nowMs)) {
      return RuleDecision(type: RuleDecisionType.allow, nextState: state);
    }

    // Quick Block runs immediately until quickBlockEndMs (no weekday/interval gating)
    if (rule.method == LimitMethod.quickBlock) {
      if (rule.quickBlockEndMs > nowMs) {
        return RuleDecision(
          type: RuleDecisionType.block,
          nextState: state,
          unlocksAtMs: rule.quickBlockEndMs,
        );
      }
      return RuleDecision(type: RuleDecisionType.allow, nextState: state);
    }

    // Specific Time Intervals: block whenever active weekday + interval match
    if (rule.method == LimitMethod.specificIntervals) {
      if (rule.fullDay) {
        if (rule.isActiveOnWeekday(now.weekday)) {
          return RuleDecision(
            type: RuleDecisionType.block,
            nextState: state,
            unlocksAtMs: nextDayStartMs(now),
          );
        }
        return RuleDecision(type: RuleDecisionType.allow, nextState: state);
      }
      final activeInterval =
          TimeIntervalRange.findActive(rule.intervals, rule.activeDays, now);
      if (activeInterval != null) {
        return RuleDecision(
          type: RuleDecisionType.block,
          nextState: state,
          unlocksAtMs: activeInterval.nextEndMs(now),
        );
      }
      return RuleDecision(type: RuleDecisionType.allow, nextState: state);
    }

    // Weekday + interval gating for all other methods
    if (rule.fullDay) {
      if (!rule.isActiveOnWeekday(now.weekday)) {
        return RuleDecision(type: RuleDecisionType.allow, nextState: state);
      }
    } else {
      final activeInterval =
          TimeIntervalRange.findActive(rule.intervals, rule.activeDays, now);
      if (activeInterval == null) {
        return RuleDecision(type: RuleDecisionType.allow, nextState: state);
      }
    }

    switch (rule.method) {
      case LimitMethod.useLimit:
        return _evalUseLimit(rule, state, event, now, nowMs);
      case LimitMethod.launchCount:
        return _evalLaunchCount(rule, state, event, now, nowMs);
      case LimitMethod.waitTimer:
        return _evalWaitTimer(rule, state, event, nowMs);
      case LimitMethod.mindfulPause:
        return _evalMindfulPause(rule, state, event, now, nowMs);
      case LimitMethod.specificIntervals:
      case LimitMethod.quickBlock:
        return RuleDecision(type: RuleDecisionType.allow, nextState: state);
    }
  }

  static RuleDecision _evalUseLimit(
    AppLimitRule rule,
    AppRuleState state,
    RuleEvent event,
    DateTime now,
    int nowMs,
  ) {
    final pKey =
        rule.period == LimitPeriod.hour ? hourKey(now) : dayKey(now);
    final unlocksAt = rule.period == LimitPeriod.hour
        ? nextHourStartMs(now)
        : nextDayStartMs(now);
    var s = state.periodKey == pKey
        ? state
        : state.copyWith(
            periodKey: pKey,
            usedSecondsInPeriod: 0,
            launchesInPeriod: 0,
            warn60Sent: false,
          );

    final limitSec = rule.allowedMinutes * 60;
    if (s.usedSecondsInPeriod >= limitSec) {
      return RuleDecision(
        type: RuleDecisionType.block,
        nextState: s,
        unlocksAtMs: unlocksAt,
      );
    }

    if (event.type == RuleEventType.foregroundTick && event.screenOn) {
      final nextUsed = s.usedSecondsInPeriod + event.elapsedSeconds;
      s = s.copyWith(usedSecondsInPeriod: nextUsed);
      if (nextUsed >= limitSec) {
        return RuleDecision(
          type: RuleDecisionType.block,
          nextState: s,
          unlocksAtMs: unlocksAt,
        );
      }
      final remaining = limitSec - nextUsed;
      if (!s.warn60Sent &&
          limitSec > limitWarningLeadSeconds &&
          remaining <= limitWarningLeadSeconds) {
        s = s.copyWith(warn60Sent: true);
        return RuleDecision(type: RuleDecisionType.warn60s, nextState: s);
      }
    }

    return RuleDecision(type: RuleDecisionType.allow, nextState: s);
  }

  static RuleDecision _evalLaunchCount(
    AppLimitRule rule,
    AppRuleState state,
    RuleEvent event,
    DateTime now,
    int nowMs,
  ) {
    final pKey =
        rule.period == LimitPeriod.hour ? hourKey(now) : dayKey(now);
    final unlocksAt = rule.period == LimitPeriod.hour
        ? nextHourStartMs(now)
        : nextDayStartMs(now);
    var s = state.periodKey == pKey
        ? state
        : state.copyWith(
            periodKey: pKey,
            usedSecondsInPeriod: 0,
            launchesInPeriod: 0,
            warn60Sent: false,
          );

    if (event.type == RuleEventType.appLeftForeground) {
      return RuleDecision(
        type: RuleDecisionType.allow,
        nextState: s.copyWith(lastLeftForegroundMs: nowMs),
      );
    }

    if (event.type == RuleEventType.appEnteredForeground) {
      final withinDebounce = s.lastLeftForegroundMs > 0 &&
          (nowMs - s.lastLeftForegroundMs) < launchDebounceMs;
      if (withinDebounce) {
        if (s.launchesInPeriod > rule.allowedLaunches) {
          return RuleDecision(
            type: RuleDecisionType.block,
            nextState: s,
            unlocksAtMs: unlocksAt,
          );
        }
        return RuleDecision(type: RuleDecisionType.allow, nextState: s);
      }

      final nextLaunches = s.launchesInPeriod + 1;
      s = s.copyWith(launchesInPeriod: nextLaunches);
      if (nextLaunches > rule.allowedLaunches) {
        return RuleDecision(
          type: RuleDecisionType.block,
          nextState: s,
          unlocksAtMs: unlocksAt,
        );
      }
    }

    return RuleDecision(type: RuleDecisionType.allow, nextState: s);
  }

  static RuleDecision _evalWaitTimer(
    AppLimitRule rule,
    AppRuleState state,
    RuleEvent event,
    int nowMs,
  ) {
    var s = state;
    // Check if wait window expired -> reset to USE window at 0
    if (s.waitPhase == WaitPhase.waitWindow) {
      if (nowMs >= s.waitUntilMs) {
        s = s.copyWith(
          waitPhase: WaitPhase.useWindow,
          waitUseSeconds: 0,
          waitUntilMs: 0,
        );
      } else {
        return RuleDecision(
          type: RuleDecisionType.block,
          nextState: s,
          unlocksAtMs: s.waitUntilMs,
        );
      }
    }

    if (event.type == RuleEventType.foregroundTick && event.screenOn) {
      final useLimitSec = rule.useMinutes * 60;
      final nextUse = s.waitUseSeconds + event.elapsedSeconds;
      if (nextUse >= useLimitSec) {
        final waitEnd = nowMs + rule.waitMinutes * 60 * 1000;
        s = s.copyWith(
          waitPhase: WaitPhase.waitWindow,
          waitUseSeconds: useLimitSec,
          waitUntilMs: waitEnd,
        );
        return RuleDecision(
          type: RuleDecisionType.block,
          nextState: s,
          unlocksAtMs: waitEnd,
        );
      }
      s = s.copyWith(waitUseSeconds: nextUse);
    }

    return RuleDecision(type: RuleDecisionType.allow, nextState: s);
  }

  static RuleDecision _evalMindfulPause(
    AppLimitRule rule,
    AppRuleState state,
    RuleEvent event,
    DateTime now,
    int nowMs,
  ) {
    final dKey = dayKey(now);
    var s = state.sessionDateKey == dKey
        ? state
        : state.copyWith(
            sessionDateKey: dKey,
            sessionsUsedToday: 0.0,
            activeSessionRemainingSec: 0,
            activeSessionTotalSec: 0,
            activeSessionElapsedSec: 0,
            lastLeftSessionMs: 0,
          );

    final remaining =
        (rule.sessionsPerDay - s.sessionsUsedToday).clamp(0.0, 999.0);

    switch (event.type) {
      case RuleEventType.appEnteredForeground:
        if (s.hasActiveSession) {
          // Check SESSION_AWAY_TIMEOUT (5 minutes) if user left the app earlier
          if (s.lastLeftSessionMs > 0 &&
              (nowMs - s.lastLeftSessionMs) >= sessionAwayTimeoutMs) {
            final closed = _closeActiveSession(rule, s);
            s = closed.nextState;
            final remAfterClose =
                (rule.sessionsPerDay - s.sessionsUsedToday).clamp(0.0, 999.0);
            if (remAfterClose <= 0.0) {
              return RuleDecision(
                type: RuleDecisionType.block,
                nextState: s,
                unlocksAtMs: nextDayStartMs(now),
                remainingSessions: 0.0,
                refundedHalf: closed.refundedHalf,
              );
            }
            return RuleDecision(
              type: RuleDecisionType.showMindfulPause,
              nextState: s,
              remainingSessions: remAfterClose,
              refundedHalf: closed.refundedHalf,
            );
          }
          // Returned within SESSION_AWAY_TIMEOUT -> resume same session
          s = s.copyWith(lastLeftSessionMs: 0);
          return RuleDecision(
            type: RuleDecisionType.updateSessionBubble,
            nextState: s,
            remainingSessions: remaining,
          );
        }
        if (remaining <= 0.0) {
          return RuleDecision(
            type: RuleDecisionType.block,
            nextState: s,
            unlocksAtMs: nextDayStartMs(now),
            remainingSessions: 0.0,
          );
        }
        return RuleDecision(
          type: RuleDecisionType.showMindfulPause,
          nextState: s,
          remainingSessions: remaining,
        );

      case RuleEventType.mindfulPauseExit:
        return RuleDecision(
          type: RuleDecisionType.allow,
          nextState: s,
          remainingSessions: remaining,
        );

      case RuleEventType.mindfulPauseEnter:
        if (remaining <= 0.0) {
          return RuleDecision(
            type: RuleDecisionType.block,
            nextState: s,
            unlocksAtMs: nextDayStartMs(now),
            remainingSessions: 0.0,
          );
        }
        // Fractional remaining (e.g. 0.5) makes this final session last proportionally shorter
        final consume = remaining < 1.0 ? remaining : 1.0;
        final totalSec =
            (rule.sessionMinutes * 60 * consume).round().clamp(1, 86400);
        final nextUsed = s.sessionsUsedToday + consume;
        final nextRem =
            (rule.sessionsPerDay - nextUsed).clamp(0.0, 999.0);
        s = s.copyWith(
          sessionsUsedToday: nextUsed,
          activeSessionRemainingSec: totalSec,
          activeSessionTotalSec: totalSec,
          activeSessionElapsedSec: 0,
          lastLeftSessionMs: 0,
          activeSessionReserved: consume,
        );
        return RuleDecision(
          type: RuleDecisionType.updateSessionBubble,
          nextState: s,
          remainingSessions: nextRem,
        );

      case RuleEventType.foregroundTick:
        if (!s.hasActiveSession || !event.screenOn) {
          return RuleDecision(type: RuleDecisionType.allow, nextState: s);
        }
        final nextRemSec =
            (s.activeSessionRemainingSec - event.elapsedSeconds).clamp(0, 86400);
        final nextElapsed = s.activeSessionElapsedSec + event.elapsedSeconds;
        s = s.copyWith(
          activeSessionRemainingSec: nextRemSec,
          activeSessionElapsedSec: nextElapsed,
        );
        if (nextRemSec <= 0) {
          s = s.copyWith(
            activeSessionRemainingSec: 0,
            activeSessionTotalSec: 0,
            activeSessionElapsedSec: 0,
            lastLeftSessionMs: 0,
            activeSessionReserved: 0.0,
          );
          return RuleDecision(
            type: RuleDecisionType.endSessionAndGoHome,
            nextState: s,
            remainingSessions: remaining,
          );
        }
        return RuleDecision(
          type: RuleDecisionType.updateSessionBubble,
          nextState: s,
          remainingSessions: remaining,
        );

      case RuleEventType.backgroundTick:
        if (s.hasActiveSession &&
            s.lastLeftSessionMs > 0 &&
            (nowMs - s.lastLeftSessionMs) >= sessionAwayTimeoutMs) {
          return _closeActiveSession(rule, s);
        }
        return RuleDecision(type: RuleDecisionType.allow, nextState: s);

      case RuleEventType.appLeftForeground:
        if (s.hasActiveSession) {
          s = s.copyWith(lastLeftSessionMs: nowMs);
        }
        return RuleDecision(type: RuleDecisionType.allow, nextState: s);

      case RuleEventType.appClosedFromRecents:
        return _closeActiveSession(rule, s);

      case RuleEventType.endSessionTapped:
        return _closeActiveSession(rule, s);
    }
  }

  static RuleDecision _closeActiveSession(
    AppLimitRule rule,
    AppRuleState s,
  ) {
    if (!s.hasActiveSession) {
      return RuleDecision(type: RuleDecisionType.allow, nextState: s);
    }
    final reserved =
        s.activeSessionReserved > 0.0 ? s.activeSessionReserved : 1.0;
    final halfNormalSec = (rule.sessionMinutes * 60) / 2.0;
    final endedBeforeHalf = s.activeSessionElapsedSec <= halfNormalSec;
    final actualCost = endedBeforeHalf && reserved >= 1.0 ? 0.5 : reserved;
    final refund = (reserved - actualCost).clamp(0.0, 1.0);
    final nextUsed =
        (s.sessionsUsedToday - refund).clamp(0.0, rule.sessionsPerDay.toDouble());
    final nextState = s.copyWith(
      sessionsUsedToday: nextUsed,
      activeSessionRemainingSec: 0,
      activeSessionTotalSec: 0,
      activeSessionElapsedSec: 0,
      lastLeftSessionMs: 0,
      activeSessionReserved: 0.0,
    );
    final rem = (rule.sessionsPerDay - nextUsed).clamp(0.0, 999.0);
    return RuleDecision(
      type: RuleDecisionType.endSessionAndGoHome,
      nextState: nextState,
      remainingSessions: rem,
      refundedHalf: refund > 0.0,
    );
  }
}
