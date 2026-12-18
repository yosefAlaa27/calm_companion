import 'dart:math' as math;
import 'package:calm_companion/models/alarm_mission.dart';
import 'package:calm_companion/models/wake_alarm.dart';
import 'package:calm_companion/services/cloud_sync_service.dart';
import 'package:calm_companion/services/storage_service.dart';
import 'package:calm_companion/services/wake_alarm_service.dart';
import 'package:calm_companion/services/wellbeing_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemorySyncBackend implements CloudSyncBackend {
  final Map<String, Map<String, dynamic>> store = {};

  @override
  Future<void> init() async {}

  @override
  Future<Map<String, dynamic>?> fetchUserSnapshot(String uid) async =>
      store[uid];

  @override
  Future<void> saveUserSnapshot(String uid, Map<String, dynamic> data) async {
    store[uid] = Map<String, dynamic>.from(data);
  }
}

void main() {
  tearDown(() {
    WakeAlarmService.instance.testHandler = null;
  });

  group('WakeAlarm model, 12-hour format & scheduling', () {
    test('JSON round-trip and missing-field migration defaults', () {
      final minimal = WakeAlarm.fromJson({'id': 'a1', 'hour': 6, 'minute': 15});
      expect(minimal.hour, 6);
      expect(minimal.minute, 15);
      expect(minimal.weekdays, isEmpty);
      expect(minimal.isOneShot, isTrue);
      expect(minimal.volumePercent, 80);
      expect(minimal.soundType, WakeSoundType.intense);
      expect(minimal.soundId, AlarmSoundCatalog.defaultSoundId);
      expect(minimal.snoozeEnabled, isTrue);
      expect(minimal.snoozeDurationMinutes, 5);
      expect(minimal.snoozeMaxCount, 3);
      expect(minimal.missions, isEmpty);
      expect(minimal.wakeUpCheckEnabled, isFalse);

      final full = minimal.copyWith(
        weekdays: const [1, 2, 3, 4, 5],
        label: 'Fajr',
        soundType: WakeSoundType.device,
        soundId: 'device',
        soundUri: 'content://media/internal/audio/media/42',
        soundTitle: 'Morning Bell',
        missions: [
          AlarmMission.defaults(AlarmMissionType.math),
          AlarmMission.defaults(AlarmMissionType.typing),
        ],
        wakeUpCheckEnabled: true,
        wakeUpCheckDelayMinutes: 10,
      );
      final roundTrip = WakeAlarm.fromJson(full.toJson());
      expect(roundTrip.label, 'Fajr');
      expect(roundTrip.weekdays, [1, 2, 3, 4, 5]);
      expect(roundTrip.soundType, WakeSoundType.device);
      expect(roundTrip.missions, hasLength(2));
      expect(roundTrip.missions.first.type, AlarmMissionType.math);
      expect(roundTrip.wakeUpCheckEnabled, isTrue);
      expect(roundTrip.wakeUpCheckDelayMinutes, 10);
    });

    test('Strictly 12-hour AM/PM conversion and formatting', () {
      expect(formatAlarmTime(0, 5, isAr: false), '12:05 AM');
      expect(formatAlarmTime(12, 0, isAr: false), '12:00 PM');
      expect(formatAlarmTime(13, 45, isAr: false), '1:45 PM');
      expect(formatAlarmTime(23, 59, isAr: false), '11:59 PM');

      expect(to24Hour(12, false), 0);
      expect(to24Hour(12, true), 12);
      expect(to24Hour(7, true), 19);
      expect(to12Hour(0), (hour12: 12, isPm: false));
      expect(to12Hour(19), (hour12: 7, isPm: true));
    });

    test('nextTriggerDateTime computes today, tomorrow, and weekday wrap', () {
      final friMorning = DateTime(2026, 12, 18, 10, 0);

      final laterToday = WakeAlarm(
        id: 't1',
        hour: 11,
        minute: 30,
        weekdays: const [],
        createdAtMs: 1,
        updatedAtMs: 1,
      );
      expect(
        laterToday.nextTriggerDateTime(from: friMorning),
        DateTime(2026, 12, 18, 11, 30),
      );

      final monFri = WakeAlarm(
        id: 't3',
        hour: 6,
        minute: 0,
        weekdays: const [1, 2, 3, 4, 5],
        createdAtMs: 1,
        updatedAtMs: 1,
      );
      expect(
        monFri.nextTriggerDateTime(from: friMorning),
        DateTime(2026, 12, 21, 6, 0),
      );
    });

    test('findNextEnabledAlarm skips disabled alarms and formats countdown', () {
      final ref = DateTime(2026, 12, 18, 22, 0);
      final disabled = WakeAlarm(
        id: 'off',
        hour: 22,
        minute: 10,
        enabled: false,
        createdAtMs: 1,
        updatedAtMs: 1,
      );
      final early = WakeAlarm(
        id: 'early',
        hour: 5,
        minute: 15,
        enabled: true,
        createdAtMs: 1,
        updatedAtMs: 1,
      );
      final next = findNextEnabledAlarm([disabled, early], now: ref);
      expect(next, isNotNull);
      expect(next!.alarm.id, 'early');
      expect(
        formatAlarmCountdown(next.triggerAt.difference(ref), isAr: false),
        '7 hr 15 min',
      );
      expect(
        formatAlarmCountdown(const Duration(seconds: 25), isAr: false),
        'less than a minute',
      );
    });
  });

  group('Mission engines (Math, Typing, Find Color Tiles)', () {
    test('MathMissionEngine generates strictly 2 addition-only problems across Easy/Normal/Hard', () {
      final rng = math.Random(42);
      final ranges = {
        MathDifficulty.easy: (1, 9),
        MathDifficulty.normal: (10, 99),
        MathDifficulty.hard: (100, 999),
      };
      for (final entry in ranges.entries) {
        for (int trial = 0; trial < 20; trial++) {
          final pair = MathMissionEngine.generatePair(
            difficulty: entry.key,
            rng: rng,
          );
          expect(pair, hasLength(2));
          for (final p in pair) {
            expect(p.a, inInclusiveRange(entry.value.$1, entry.value.$2));
            expect(p.b, inInclusiveRange(entry.value.$1, entry.value.$2));
            expect(p.answer, p.a + p.b);
            expect(p.expression, '${p.a}+${p.b}=');
            expect(p.expression.contains('-'), isFalse);
          }
        }
      }
    });

    test('Removed mission types (step, squat, photo) are dropped during deserialization', () {
      final restored = WakeAlarm.fromJson({
        'id': 'legacy_m',
        'hour': 7,
        'minute': 0,
        'wallpaperPath': '/data/local/bg.jpg',
        'missions': [
          {'type': 'step', 'targetCount': 20},
          {'type': 'squat', 'targetCount': 10},
          {'type': 'photo'},
          {'type': 'math', 'mathDifficulty': 'hard'},
        ],
        'createdAtMs': 1,
        'updatedAtMs': 1,
      });
      expect(restored.missions, hasLength(1));
      expect(restored.missions.first.type, AlarmMissionType.math);
      expect(restored.missions.first.mathDifficulty, MathDifficulty.hard);
      expect(restored.wallpaperPath, '/data/local/bg.jpg');
    });

    test('TypingMissionNormalizer normalizes Arabic and English accurately', () {
      expect(
        TypingMissionNormalizer.matches('rise   and SHINE', 'Rise and shine'),
        isTrue,
      );
      expect(
        TypingMissionNormalizer.matches(
          'اصبحنا واصبح الملك لله',
          'أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ',
        ),
        isTrue,
      );
      expect(
        TypingMissionNormalizer.matches('wrong text', 'Rise and shine'),
        isFalse,
      );
    });

    test('QrBarcodeMatcher enforces exact match only', () {
      expect(QrBarcodeMatcher.matchesExact('MIZAN-123', 'MIZAN-123'), isTrue);
      expect(QrBarcodeMatcher.matchesExact(' MIZAN-123 ', 'MIZAN-123'), isTrue);
      expect(QrBarcodeMatcher.matchesExact('OTHER-999', 'MIZAN-123'), isFalse);
      expect(QrBarcodeMatcher.matchesExact('mizan-123', 'MIZAN-123'), isFalse);
      expect(QrBarcodeMatcher.matchesExact('', 'MIZAN-123'), isFalse);
    });

    test('WakeAlarm skipOnce skips today and resumes next scheduled day', () {
      final friMorning = DateTime(2026, 12, 18, 6, 0);
      final alarm = WakeAlarm(
        id: 's1',
        hour: 8,
        minute: 0,
        weekdays: const [1, 2, 3, 4, 5, 6, 7],
        skipOnceDateKey: '2026-12-18',
        createdAtMs: 1,
        updatedAtMs: 1,
      );
      expect(
        alarm.nextTriggerDateTime(from: friMorning),
        DateTime(2026, 12, 19, 8, 0),
      );
    });

    test('ColorTilesPuzzleGenerator generates valid grid rounds', () {
      final round = ColorTilesPuzzleGenerator.generateRound(
        gridSize: 3,
        rng: math.Random(7),
      );
      expect(round.tileColors, hasLength(9));
      expect(round.targetIndices.length, inInclusiveRange(3, 4));
      for (final idx in round.targetIndices) {
        expect(round.tileColors[idx], round.targetColor);
      }
    });
  });

  group('CloudSyncService & sign-out wake alarm isolation', () {
    test('sign-out cancels all wake alarms and sign-in reschedules active user',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(
        prefs,
        scheduleReminder: (_) async {},
        cancelReminder: (_) async {},
      );
      final wellbeing = WellbeingService(prefs);
      final backend = _InMemorySyncBackend();
      final sync = CloudSyncService(
        storage: storage,
        wellbeing: wellbeing,
        backend: backend,
      );

      final calls = <String>[];
      WakeAlarmService.instance.testHandler = (method, [args]) async {
        calls.add(method);
        return true;
      };

      await storage.setCurrentUserUid('user_a');
      final alarmA = WakeAlarm(
        id: 'alarm_a',
        hour: 6,
        minute: 0,
        label: 'Fajr',
        createdAtMs: 100,
        updatedAtMs: 100,
      );
      await storage.saveWakeAlarm(alarmA);
      await sync.pushCurrentUserSnapshot();

      expect(backend.store['user_a']?['wakeAlarms'], hasLength(1));

      calls.clear();
      await sync.handleSignOut();
      expect(calls, contains('stopWakeAlarmPreview'));
      expect(calls, contains('cancelAllWakeAlarms'));
      expect(calls, isNot(contains('scheduleWakeAlarm')));
      expect(storage.loadWakeAlarms(), isEmpty);

      calls.clear();
      await sync.syncOnSignIn('user_a');
      expect(storage.loadWakeAlarms(), hasLength(1));
      expect(storage.loadWakeAlarms().first.id, 'alarm_a');
      expect(calls, contains('cancelAllWakeAlarms'));
      expect(calls, contains('scheduleWakeAlarm'));
    });
  });
}
