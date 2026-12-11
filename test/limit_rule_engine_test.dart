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
}
