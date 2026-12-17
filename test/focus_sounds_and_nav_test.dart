import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calm_companion/l10n/app_localizations.dart';
import 'package:calm_companion/models/focus_settings.dart';
import 'package:calm_companion/services/focus_controller.dart';
import 'package:calm_companion/services/sound/focus_ambient_player.dart';
import 'package:calm_companion/services/storage_service.dart';
import 'package:calm_companion/widgets/animated_nav_icons.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Part A - Focus ambient sounds catalog, persistence & lifecycle', () {
    test('All ambient sound assets exist, total size < 3MB, and have AR/EN labels', () {
      final l10nEn = AppLocalizations(const Locale('en'));
      final l10nAr = AppLocalizations(const Locale('ar'));
      int totalBytes = 0;

      expect(FocusAmbientCatalog.all.first.id, FocusAmbientCatalog.noneId);
      expect(FocusAmbientCatalog.all.length, greaterThanOrEqualTo(6));

      for (final opt in FocusAmbientCatalog.all) {
        expect(l10nEn.translate(opt.l10nKey), isNot(opt.l10nKey));
        expect(l10nAr.translate(opt.l10nKey), isNot(opt.l10nKey));
        if (opt.assetPath != null) {
          final file = File('assets/${opt.assetPath}');
          expect(file.existsSync(), isTrue, reason: 'Missing asset ${file.path}');
          totalBytes += file.lengthSync();
        }
      }
      expect(totalBytes, lessThan(3 * 1024 * 1024));
      expect(File('assets/sounds/LICENSES.md').existsSync(), isTrue);
    });

    test('FocusSettings persists ambientSoundId and defaults safely to none', () {
      const defaults = FocusSettings();
      expect(defaults.ambientSoundId, 'none');

      final migrated = FocusSettings.fromJson({'focusMin': 20});
      expect(migrated.ambientSoundId, 'none');

      final custom = defaults.copyWith(ambientSoundId: 'rain');
      final roundTrip = FocusSettings.fromJson(custom.toJson());
      expect(roundTrip.ambientSoundId, 'rain');
    });

    test('FocusController starts ambient loop on start and stops on pause/reset', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      final fc = FocusController(storage);

      await fc.updateSettings(fc.settings.copyWith(ambientSoundId: 'tick_clock'));
      expect(FocusAmbientPlayer.instance.activeLoopId, isNull);

      fc.start();
      expect(FocusAmbientPlayer.instance.activeLoopId, 'tick_clock');

      fc.pause();
      expect(FocusAmbientPlayer.instance.activeLoopId, isNull);

      fc.start();
      expect(FocusAmbientPlayer.instance.activeLoopId, 'tick_clock');

      fc.reset();
      expect(FocusAmbientPlayer.instance.activeLoopId, isNull);

      fc.dispose();
    });
  });

  group('Part C - Bottom nav icons respect disableAnimations', () {
    testWidgets('Today, Focus, and Me nav icons render cleanly with animations disabled', (tester) async {
      final controller = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(milliseconds: 600),
      )..value = 0.5;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Row(
                children: [
                  TodayCalendarNavIcon(
                    animation: controller,
                    color: Colors.purple,
                    currentDay: 17,
                  ),
                  FocusClockNavIcon(
                    animation: controller,
                    color: Colors.purple,
                    isSelected: true,
                  ),
                  MeProfileNavIcon(
                    animation: controller,
                    color: Colors.purple,
                    isSelected: false,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('17'), findsOneWidget);
      controller.dispose();
    });
  });
}
