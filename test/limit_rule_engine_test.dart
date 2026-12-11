import 'package:calm_companion/models/app_limit_rule.dart';
import 'package:calm_companion/services/limit_rule_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final monday = DateTime(2026, 12, 7, 15, 10, 0); // Monday

  group('Strict Lock: USE_LIMIT', () {
    test('warns 60s before limit, blocks at limit, resets on next clock hour', () {
      const rule = AppLimitRule(
        packageName: 'com.example.app',
        method: LimitMethod.useLimit,
        allowedMinutes: 3, // 180s
        period: LimitPeriod.hour,
      );
      var state = const AppRuleState();

      // Tick 120s -> triggers 60s warning (remaining == 60s)
      final d1 = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.foregroundTick, now: monday, elapsedSeconds: 120),
      );
      expect(d1.type, RuleDecisionType.warn60s);
      state = d1.nextState;

      // Tick 60s -> reaches 180s -> blocks until 16:00:00
      final d2 = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(
          type: RuleEventType.foregroundTick,
          now: monday.add(const Duration(seconds: 60)),
          elapsedSeconds: 60,
        ),
      );
      expect(d2.type, RuleDecisionType.block);
      expect(
        d2.unlocksAtMs,
        DateTime(2026, 12, 7, 16, 0, 0).millisecondsSinceEpoch,
      );
      state = d2.nextState;

      // Next clock hour (16:00:01) resets counter & allows
      final d3 = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: DateTime(2026, 12, 7, 16, 0, 1),
        ),
      );
      expect(d3.type, RuleDecisionType.allow);
      expect(d3.nextState.usedSecondsInPeriod, 0);
    });

    test('unselected weekday is completely unrestricted', () {
      const rule = AppLimitRule(
        packageName: 'com.example.app',
        method: LimitMethod.useLimit,
        allowedMinutes: 1,
        activeDays: {2, 3}, // Tue, Wed only (not Monday=1)
      );
      final d = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(usedSecondsInPeriod: 9999),
        RuleEvent(type: RuleEventType.appEnteredForeground, now: monday),
      );
      expect(d.type, RuleDecisionType.allow);
    });
  });

  group('Strict Lock: LAUNCH_COUNT', () {
    test('allows N launches, blocks N+1, ignores re-foreground within 10s', () {
      const rule = AppLimitRule(
        packageName: 'com.example.app',
        method: LimitMethod.launchCount,
        allowedLaunches: 2,
        period: LimitPeriod.day,
      );
      var state = const AppRuleState();

      // Launch 1
      var d = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.appEnteredForeground, now: monday),
      );
      expect(d.type, RuleDecisionType.allow);
      expect(d.nextState.launchesInPeriod, 1);
      state = d.nextState;

      // Leave and re-enter within 5s (< 10s debounce) -> still launch 1
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(
          type: RuleEventType.appLeftForeground,
          now: monday.add(const Duration(seconds: 2)),
        ),
      ).nextState;
      d = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: monday.add(const Duration(seconds: 7)),
        ),
      );
      expect(d.type, RuleDecisionType.allow);
      expect(d.nextState.launchesInPeriod, 1);
      state = d.nextState;

      // Leave and re-enter after 12s -> Launch 2 (allowed)
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(
          type: RuleEventType.appLeftForeground,
          now: monday.add(const Duration(seconds: 10)),
        ),
      ).nextState;
      d = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: monday.add(const Duration(seconds: 22)),
        ),
      );
      expect(d.type, RuleDecisionType.allow);
      expect(d.nextState.launchesInPeriod, 2);
      state = d.nextState;

      // Leave and re-enter after 15s -> Launch 3 (blocked!)
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(
          type: RuleEventType.appLeftForeground,
          now: monday.add(const Duration(seconds: 25)),
        ),
      ).nextState;
      d = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: monday.add(const Duration(seconds: 40)),
        ),
      );
      expect(d.type, RuleDecisionType.block);
    });
  });

  group('Strict Lock: WAIT_TIMER', () {
    test('accumulates USE foreground time, locks for WAIT wall-clock time, then resets', () {
      const rule = AppLimitRule(
        packageName: 'com.example.app',
        method: LimitMethod.waitTimer,
        useMinutes: 10,
        waitMinutes: 5,
      );
      var state = const AppRuleState();

      // 10 min foreground use -> enters WAIT for 5 min
      final d1 = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(
          type: RuleEventType.foregroundTick,
          now: monday,
          elapsedSeconds: 600,
        ),
      );
      expect(d1.type, RuleDecisionType.block);
      expect(d1.nextState.waitPhase, WaitPhase.waitWindow);
      state = d1.nextState;

      // 2 min later -> still blocked
      final d2 = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: monday.add(const Duration(minutes: 2)),
        ),
      );
      expect(d2.type, RuleDecisionType.block);

      // 5 min later -> back to USE with counter at 0
      final d3 = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: monday.add(const Duration(minutes: 5)),
        ),
      );
      expect(d3.type, RuleDecisionType.allow);
      expect(d3.nextState.waitPhase, WaitPhase.useWindow);
      expect(d3.nextState.waitUseSeconds, 0);
    });
  });

  group('Mindful Pause & Half-Session Rules', () {
    test('early exit before half refunds 0.5; exit after half consumes 1.0; 0.5 remaining gets half duration', () {
      const rule = AppLimitRule(
        packageName: 'com.example.app',
        method: LimitMethod.mindfulPause,
        pauseSeconds: 5,
        sessionMinutes: 10, // 600s, half = 300s
        sessionsPerDay: 2,
      );
      var state = const AppRuleState();

      // Open -> show mindful pause (2.0 remaining)
      final open1 = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.appEnteredForeground, now: monday),
      );
      expect(open1.type, RuleDecisionType.showMindfulPause);
      expect(open1.remainingSessions, 2.0);
      state = open1.nextState;

      // Tap Enter -> consumes 1.0 (1.0 remaining), session = 600s
      final enter1 = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.mindfulPauseEnter, now: monday),
      );
      expect(enter1.type, RuleDecisionType.updateSessionBubble);
      expect(enter1.remainingSessions, 1.0);
      expect(enter1.nextState.activeSessionRemainingSec, 600);
      state = enter1.nextState;

      // Tick 120s (< 300s half) then tap End session -> refunds 0.5 (1.5 remaining)
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(
          type: RuleEventType.foregroundTick,
          now: monday.add(const Duration(minutes: 2)),
          elapsedSeconds: 120,
        ),
      ).nextState;
      final endEarly = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(
          type: RuleEventType.endSessionTapped,
          now: monday.add(const Duration(minutes: 2)),
        ),
      );
      expect(endEarly.type, RuleDecisionType.endSessionAndGoHome);
      expect(endEarly.refundedHalf, isTrue);
      expect(endEarly.remainingSessions, 1.5);
      state = endEarly.nextState;

      // Session 2: Enter -> 0.5 remaining, tick 400s (>= 300s half), end -> NO refund (0.5 left)
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.mindfulPauseEnter, now: monday),
      ).nextState;
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.foregroundTick, now: monday, elapsedSeconds: 400),
      ).nextState;
      final endLate = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.endSessionTapped, now: monday),
      );
      expect(endLate.refundedHalf, isFalse);
      expect(endLate.remainingSessions, 0.5);
      state = endLate.nextState;

      // Session 3 with 0.5 remaining -> lasts half of sessionMinutes (300s)
      final enterHalf = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.mindfulPauseEnter, now: monday),
      );
      expect(enterHalf.nextState.activeSessionRemainingSec, 300);
      expect(enterHalf.remainingSessions, 0.0);
      state = enterHalf.nextState;

      // Tick 160s (>= half of 300s), then End -> 0 remaining -> next open blocks until tomorrow
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.foregroundTick, now: monday, elapsedSeconds: 160),
      ).nextState;
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.endSessionTapped, now: monday),
      ).nextState;
      final blocked = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.appEnteredForeground, now: monday),
      );
      expect(blocked.type, RuleDecisionType.block);
      expect(blocked.remainingSessions, 0.0);
    });

    test('leave without return before half -> after SESSION_AWAY_TIMEOUT (30 min) counts 0.5 and re-opens mindful pause', () {
      const rule = AppLimitRule(
        packageName: 'com.example.app',
        method: LimitMethod.mindfulPause,
        pauseSeconds: 5,
        sessionMinutes: 10, // half = 300s
        sessionsPerDay: 3,
      );
      var state = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(type: RuleEventType.mindfulPauseEnter, now: monday),
      ).nextState;

      // Foreground for 120s (< 300s half), then leave without pressing End
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.foregroundTick, now: monday.add(const Duration(minutes: 2)), elapsedSeconds: 120),
      ).nextState;
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.appLeftForeground, now: monday.add(const Duration(minutes: 2))),
      ).nextState;

      // 35 minutes later (> 30 min SESSION_AWAY_TIMEOUT), re-open app -> previous session closed as 0.5, 2.5 left, shows pause
      final reopen = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.appEnteredForeground, now: monday.add(const Duration(minutes: 37))),
      );
      expect(reopen.type, RuleDecisionType.showMindfulPause);
      expect(reopen.refundedHalf, isTrue);
      expect(reopen.remainingSessions, 2.5);
      expect(reopen.nextState.activeSessionRemainingSec, 0);
    });

    test('leave without return after half -> after SESSION_AWAY_TIMEOUT (30 min) counts full 1.0 and re-opens mindful pause', () {
      const rule = AppLimitRule(
        packageName: 'com.example.app',
        method: LimitMethod.mindfulPause,
        pauseSeconds: 5,
        sessionMinutes: 10, // half = 300s
        sessionsPerDay: 3,
      );
      var state = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(type: RuleEventType.mindfulPauseEnter, now: monday),
      ).nextState;

      // Foreground for 360s (>= 300s half), then leave
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.foregroundTick, now: monday.add(const Duration(minutes: 6)), elapsedSeconds: 360),
      ).nextState;
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.appLeftForeground, now: monday.add(const Duration(minutes: 6))),
      ).nextState;

      // 30 minutes later -> previous session closed as full 1.0, 2.0 left, shows pause
      final reopen = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.appEnteredForeground, now: monday.add(const Duration(minutes: 36))),
      );
      expect(reopen.type, RuleDecisionType.showMindfulPause);
      expect(reopen.refundedHalf, isFalse);
      expect(reopen.remainingSessions, 2.0);
      expect(reopen.nextState.activeSessionRemainingSec, 0);
    });

    test('return within SESSION_AWAY_TIMEOUT (30 min) resumes active session seamlessly', () {
      const rule = AppLimitRule(
        packageName: 'com.example.app',
        method: LimitMethod.mindfulPause,
        pauseSeconds: 5,
        sessionMinutes: 10,
        sessionsPerDay: 3,
      );
      var state = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(type: RuleEventType.mindfulPauseEnter, now: monday),
      ).nextState;

      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.foregroundTick, now: monday.add(const Duration(minutes: 2)), elapsedSeconds: 120),
      ).nextState;
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.appLeftForeground, now: monday.add(const Duration(minutes: 2))),
      ).nextState;

      // Return 20 minutes later (< 30 min timeout) -> resumes same session with 480s left
      final resume = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.appEnteredForeground, now: monday.add(const Duration(minutes: 22))),
      );
      expect(resume.type, RuleDecisionType.updateSessionBubble);
      expect(resume.nextState.activeSessionRemainingSec, 480);
      expect(resume.remainingSessions, 2.0);
    });

    test('closing from recents ends session with half/full rule immediately', () {
      const rule = AppLimitRule(
        packageName: 'com.example.app',
        method: LimitMethod.mindfulPause,
        pauseSeconds: 5,
        sessionMinutes: 10,
        sessionsPerDay: 2,
      );
      var state = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(type: RuleEventType.mindfulPauseEnter, now: monday),
      ).nextState;
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.foregroundTick, now: monday.add(const Duration(minutes: 1)), elapsedSeconds: 60),
      ).nextState;

      final closed = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.appClosedFromRecents, now: monday.add(const Duration(minutes: 1))),
      );
      expect(closed.type, RuleDecisionType.endSessionAndGoHome);
      expect(closed.refundedHalf, isTrue);
      expect(closed.remainingSessions, 1.5);
    });

    test('5-minute default session: <= 2.5 min refunds +0.5, > 2.5 min does not refund', () {
      const rule = AppLimitRule(
        packageName: 'com.example.chrome',
        method: LimitMethod.mindfulPause,
        pauseSeconds: 2,
        sessionMinutes: 5, // half = 150s (2.5m)
        sessionsPerDay: 6,
      );
      var state = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(type: RuleEventType.mindfulPauseEnter, now: monday),
      ).nextState;
      expect(state.activeSessionRemainingSec, 300);

      // Tick exactly 150s (2.5m) -> Relock (+0.5) -> 5.5/6 remaining
      state = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.foregroundTick, now: monday.add(const Duration(seconds: 150)), elapsedSeconds: 150),
      ).nextState;
      final endHalf = LimitRuleEngine.evaluate(
        rule,
        state,
        RuleEvent(type: RuleEventType.endSessionTapped, now: monday.add(const Duration(seconds: 150))),
      );
      expect(endHalf.refundedHalf, isTrue);
      expect(endHalf.remainingSessions, 5.5);

      // Next session: tick 151s (> 2.5m) -> End (no refund) -> 4.5/6 remaining
      var state2 = LimitRuleEngine.evaluate(
        rule,
        endHalf.nextState,
        RuleEvent(type: RuleEventType.mindfulPauseEnter, now: monday.add(const Duration(minutes: 4))),
      ).nextState;
      state2 = LimitRuleEngine.evaluate(
        rule,
        state2,
        RuleEvent(type: RuleEventType.foregroundTick, now: monday.add(const Duration(minutes: 6, seconds: 31)), elapsedSeconds: 151),
      ).nextState;
      final endFull = LimitRuleEngine.evaluate(
        rule,
        state2,
        RuleEvent(type: RuleEventType.endSessionTapped, now: monday.add(const Duration(minutes: 6, seconds: 31))),
      );
      expect(endFull.refundedHalf, isFalse);
      expect(endFull.remainingSessions, 4.5);
    });
  });

  group('Phase 1 Redesign: Intervals, Midnight Crossing, Quick Block & Migration', () {
    test('TimeIntervalRange overlap detection including midnight crossing', () {
      const morning = TimeIntervalRange(startMinute: 9 * 60, endMinute: 12 * 60);
      const overlap = TimeIntervalRange(startMinute: 11 * 60, endMinute: 14 * 60);
      const afternoon = TimeIntervalRange(startMinute: 12 * 60, endMinute: 18 * 60);
      const night = TimeIntervalRange(startMinute: 22 * 60, endMinute: 6 * 60);
      const earlyMorning = TimeIntervalRange(startMinute: 5 * 60, endMinute: 7 * 60);

      expect(morning.overlaps(overlap), isTrue);
      expect(morning.overlaps(afternoon), isFalse);
      expect(night.overlaps(earlyMorning), isTrue);
      expect(night.overlaps(morning), isFalse);
    });

    test('Specific Time Intervals enforces weekday and midnight-crossing ranges', () {
      // Active only on Monday (1), 22:00 to 06:00
      const rule = AppLimitRule(
        packageName: 'com.example.social',
        method: LimitMethod.specificIntervals,
        activeDays: {DateTime.monday},
        fullDay: false,
        intervals: [TimeIntervalRange(startMinute: 22 * 60, endMinute: 6 * 60)],
      );

      // Monday 23:00 -> blocked
      final monNight = DateTime(2026, 12, 7, 23, 0); // Monday
      final d1 = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(type: RuleEventType.appEnteredForeground, now: monNight),
      );
      expect(d1.type, RuleDecisionType.block);

      // Tuesday 02:00 (continuation of Monday's overnight block) -> blocked
      final tueEarly = DateTime(2026, 12, 8, 2, 0); // Tuesday
      final d2 = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(type: RuleEventType.appEnteredForeground, now: tueEarly),
      );
      expect(d2.type, RuleDecisionType.block);

      // Tuesday 06:00 -> allowed (interval ended)
      final tueSix = DateTime(2026, 12, 8, 6, 0);
      final d3 = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(type: RuleEventType.appEnteredForeground, now: tueSix),
      );
      expect(d3.type, RuleDecisionType.allow);

      // Tuesday 23:00 -> allowed (Tuesday is not in activeDays)
      final tueNight = DateTime(2026, 12, 8, 23, 0);
      final d4 = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(type: RuleEventType.appEnteredForeground, now: tueNight),
      );
      expect(d4.type, RuleDecisionType.allow);
    });

    test('Quick Block blocks immediately and expires automatically at quickBlockEndMs', () {
      final start = DateTime(2026, 12, 7, 14, 0);
      final end = start.add(const Duration(minutes: 10));
      final rule = AppLimitRule(
        packageName: 'com.example.game',
        method: LimitMethod.quickBlock,
        quickBlockEndMs: end.millisecondsSinceEpoch,
      );

      final beforeExpiry = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: start.add(const Duration(minutes: 5)),
        ),
      );
      expect(beforeExpiry.type, RuleDecisionType.block);
      expect(beforeExpiry.unlocksAtMs, end.millisecondsSinceEpoch);

      final atExpiry = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(type: RuleEventType.appEnteredForeground, now: end),
      );
      expect(atExpiry.type, RuleDecisionType.allow);
    });

    test('Launch count is ignored outside configured interval and enforced inside', () {
      const rule = AppLimitRule(
        packageName: 'com.example.app',
        method: LimitMethod.launchCount,
        allowedLaunches: 1,
        period: LimitPeriod.day,
        activeDays: {DateTime.monday},
        fullDay: false,
        intervals: [TimeIntervalRange(startMinute: 10 * 60, endMinute: 18 * 60)],
      );

      // 09:00 outside interval -> allowed without incrementing launches
      final d0 = LimitRuleEngine.evaluate(
        rule,
        const AppRuleState(),
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: DateTime(2026, 12, 7, 9, 0),
        ),
      );
      expect(d0.type, RuleDecisionType.allow);
      expect(d0.nextState.launchesInPeriod, 0);

      // 11:00 inside interval -> launch 1 allowed, launch 2 blocked
      final d1 = LimitRuleEngine.evaluate(
        rule,
        d0.nextState,
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: DateTime(2026, 12, 7, 11, 0),
        ),
      );
      expect(d1.type, RuleDecisionType.allow);
      expect(d1.nextState.launchesInPeriod, 1);

      final d2 = LimitRuleEngine.evaluate(
        rule,
        d1.nextState,
        RuleEvent(
          type: RuleEventType.appEnteredForeground,
          now: DateTime(2026, 12, 7, 11, 5),
        ),
      );
      expect(d2.type, RuleDecisionType.block);
    });

    test('Legacy saved JSON rule migrates safely with fullDay=true', () {
      final legacyJson = {
        'packageName': 'com.legacy.app',
        'method': 'useLimit',
        'allowedMinutes': 45,
        'period': 'day',
        'activeDays': [1, 2, 3, 4, 5],
        'enabled': true,
      };
      final migrated = AppLimitRule.fromJson(legacyJson);
      expect(migrated.packageName, 'com.legacy.app');
      expect(migrated.method, LimitMethod.useLimit);
      expect(migrated.allowedMinutes, 45);
      expect(migrated.fullDay, isTrue);
      expect(migrated.intervals, isEmpty);
      expect(migrated.quickBlockEndMs, 0);
      expect(migrated.sharedGroupCounter, isFalse);
    });

    test('Phase 2: Multi-app shared group counter combines usage across apps', () {
      const app1Rule = AppLimitRule(
        packageName: 'com.social.one',
        method: LimitMethod.useLimit,
        allowedMinutes: 10,
        period: LimitPeriod.day,
        groupId: 'grp_social',
        sharedGroupCounter: true,
      );
      const app2Rule = AppLimitRule(
        packageName: 'com.social.two',
        method: LimitMethod.useLimit,
        allowedMinutes: 10,
        period: LimitPeriod.day,
        groupId: 'grp_social',
        sharedGroupCounter: true,
      );

      final t0 = DateTime(2026, 12, 7, 12, 0);
      // 6 minutes spent in app 1
      final afterApp1 = LimitRuleEngine.evaluate(
        app1Rule,
        const AppRuleState(),
        RuleEvent(type: RuleEventType.foregroundTick, now: t0, elapsedSeconds: 360),
      );
      expect(afterApp1.type, RuleDecisionType.allow);

      // 4 more minutes in app 2 using shared group state -> hits 10m combined limit and blocks
      final afterApp2 = LimitRuleEngine.evaluate(
        app2Rule,
        afterApp1.nextState,
        RuleEvent(
          type: RuleEventType.foregroundTick,
          now: t0.add(const Duration(minutes: 6)),
          elapsedSeconds: 240,
        ),
      );
      expect(afterApp2.type, RuleDecisionType.block);
      expect(afterApp2.nextState.usedSecondsInPeriod, 600);
    });
  });
}
