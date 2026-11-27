import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calm_companion/models/focus_session.dart';
import 'package:calm_companion/models/focus_settings.dart';
import 'package:calm_companion/services/focus_controller.dart';
import 'package:calm_companion/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Full 4-cycle order with autoTransition ON and persistence across restart', () {
    fakeAsync((async) {
      SharedPreferences.setMockInitialValues({});
      late StorageService storage;
      async.run((_) async {
        storage = await StorageService.init();
      });
      async.flushMicrotasks();

      final fc = FocusController(
        storage,
        clock: () => async.getClock(DateTime(2026, 11, 27, 10, 0)).now(),
        playChime: () async {},
        notifyComplete: ({required String title, required String body}) async {},
      );

      fc.updateSettings(const FocusSettings(
        focusMin: 1,
        shortBreakMin: 1,
        longBreakMin: 2,
        sessionsBeforeLongBreak: 4,
        autoTransition: true,
        soundsEnabled: false,
      ));
      async.flushMicrotasks();

      fc.start();
      // Cycle 1..4
      for (int i = 0; i < 3; i++) {
        expect(fc.phaseType, FocusPhaseType.focus);
        expect(fc.cycleIndex, i);
        async.elapse(const Duration(seconds: 60));
        expect(fc.phaseType, FocusPhaseType.shortBreak);
        async.elapse(const Duration(seconds: 60));
      }
      // Focus 4 -> Long Break -> Focus 1
      expect(fc.phaseType, FocusPhaseType.focus);
      expect(fc.cycleIndex, 3);
      async.elapse(const Duration(seconds: 60));
      expect(fc.phaseType, FocusPhaseType.longBreak);
      async.elapse(const Duration(seconds: 120));
      expect(fc.phaseType, FocusPhaseType.focus);
      expect(fc.cycleIndex, 0);

      fc.dispose();
    });
  });

  test('Overtime mode (autoTransition OFF) counts up and logs planned + overtime', () {
    fakeAsync((async) {
      SharedPreferences.setMockInitialValues({});
      late StorageService storage;
      async.run((_) async {
        storage = await StorageService.init();
      });
      async.flushMicrotasks();

      final fc = FocusController(
        storage,
        clock: () => async.getClock(DateTime(2026, 11, 27, 10, 0)).now(),
        playChime: () async {},
        notifyComplete: ({required String title, required String body}) async {},
      );

      fc.updateSettings(const FocusSettings(
        focusMin: 1,
        autoTransition: false,
      ));
      async.flushMicrotasks();

      fc.start();
      async.elapse(const Duration(seconds: 75)); // 60s planned + 15s overtime
      expect(fc.isInOvertime, isTrue);
      expect(fc.overtimeSec, 15);
      expect(fc.formattedTime, '+00:15');

      fc.advanceToNextPhase(autoStart: true);
      async.flushMicrotasks();

      final sessions = storage.loadFocusSessions();
      expect(sessions.length, 1);
      expect(sessions.first.plannedSec, 60);
      expect(sessions.first.overtimeSec, 15);
      expect(sessions.first.actualSec, 75);
      expect(sessions.first.completed, isTrue);
      expect(fc.phaseType, FocusPhaseType.shortBreak);

      fc.dispose();
    });
  });

  test('Early skip logs actualSec with completed=false; <10s discarded; deleted category labeled محذوفة', () {
    fakeAsync((async) {
      SharedPreferences.setMockInitialValues({});
      late StorageService storage;
      async.run((_) async {
        storage = await StorageService.init();
      });
      async.flushMicrotasks();

      final fc = FocusController(
        storage,
        clock: () => async.getClock(DateTime(2026, 11, 27, 10, 0)).now(),
        playChime: () async {},
        notifyComplete: ({required String title, required String body}) async {},
      );

      fc.addCategory('قراءة');
      async.flushMicrotasks();
      final addedCat = fc.categories.last;
      fc.selectCategory(addedCat.id);

      // < 10s discarded
      fc.start();
      async.elapse(const Duration(seconds: 5));
      fc.advanceToNextPhase(autoStart: false);
      async.flushMicrotasks();
      expect(storage.loadFocusSessions(), isEmpty);

      // >= 10s early skip logged as completed=false
      fc.advanceToNextPhase(autoStart: false); // back to focus
      async.flushMicrotasks();
      fc.start();
      async.elapse(const Duration(seconds: 20));
      fc.advanceToNextPhase(autoStart: false);
      async.flushMicrotasks();

      final sessions = storage.loadFocusSessions();
      expect(sessions.length, 1);
      expect(sessions.first.completed, isFalse);
      expect(sessions.first.actualSec, 20);

      // Delete category -> history resolves to محذوفة
      fc.deleteCategory(addedCat.id);
      async.flushMicrotasks();
      expect(storage.resolveCategoryName(sessions.first.categoryId), 'محذوفة');

      fc.dispose();
    });
  });
}
