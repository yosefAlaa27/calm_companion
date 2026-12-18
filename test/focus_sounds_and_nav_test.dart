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

  group('Part B - Offline bundled Focus ambient sounds, persistence & lifecycle', () {
    test('Catalog has 9 bundled local offline sounds (8 CC0 nature + clock_tick) + none, AR/EN labels, and LICENSES.md', () {
      final l10nEn = AppLocalizations(const Locale('en'));
      final l10nAr = AppLocalizations(const Locale('ar'));

      expect(FocusAmbientCatalog.all.map((o) => o.id).toList(), [
        'none',
        'rain',
        'fire',
        'forest',
        'waves',
        'wind',
        'thunder',
        'night',
        'birds',
        'clock_tick',
      ]);

      for (final opt in FocusAmbientCatalog.all) {
        expect(l10nEn.translate(opt.l10nKey), isNot(opt.l10nKey));
        expect(l10nAr.translate(opt.l10nKey), isNot(opt.l10nKey));
        if (opt.id != FocusAmbientCatalog.noneId) {
          final expectedExt = opt.id == 'clock_tick' ? 'wav' : 'mp3';
          expect(opt.assetPath, 'assets/sounds/nature_${opt.id}.$expectedExt');
          expect(opt.audioPlayersPath, 'sounds/nature_${opt.id}.$expectedExt');
          if (opt.id != 'clock_tick') {
            expect(opt.freesoundCc0Url, startsWith('https://freesound.org/'));
          }
          final assetFile = File(opt.assetPath!);
          expect(
            assetFile.existsSync(),
            isTrue,
            reason: 'Bundled offline sound ${opt.assetPath} must exist locally',
          );
          expect(assetFile.lengthSync(), greaterThan(20_000));
          final header = assetFile.readAsBytesSync().take(4).toList();
          if (expectedExt == 'wav') {
            expect(String.fromCharCodes(header), 'RIFF');
          } else {
            // Valid MP3 frame sync (0xFF 0xE0..0xFF) or ID3 tag
            final isMp3Sync = header[0] == 0xFF && (header[1] & 0xE0) == 0xE0;
            final isId3 = header[0] == 0x49 && header[1] == 0x44 && header[2] == 0x33;
            expect(isMp3Sync || isId3, isTrue);
          }
        }
      }
      expect(File('assets/sounds/LICENSES.md').existsSync(), isTrue);
    });

    test('FocusSettings persists ambientSoundId & ambientVolume and migrates legacy sound IDs', () {
      const defaults = FocusSettings();
      expect(defaults.ambientSoundId, 'none');
      expect(defaults.ambientVolume, 0.7);

      expect(FocusSettings.migrateSoundId('fireplace'), 'fire');
      expect(FocusSettings.migrateSoundId('ocean'), 'waves');
      expect(FocusSettings.migrateSoundId('tick_clock'), 'clock_tick');
      expect(FocusSettings.migrateSoundId('clock_tick'), 'clock_tick');
      expect(FocusSettings.migrateSoundId('rain'), 'rain');
      expect(FocusSettings.migrateSoundId('thunder'), 'thunder');
      expect(FocusSettings.migrateSoundId('night'), 'night');
      expect(FocusSettings.migrateSoundId('birds'), 'birds');

      final migrated = FocusSettings.fromJson({
        'focusMin': 20,
        'ambientSoundId': 'fireplace',
      });
      expect(migrated.ambientSoundId, 'fire');
      expect(migrated.ambientVolume, 0.7);

      final custom = defaults.copyWith(ambientSoundId: 'clock_tick', ambientVolume: 0.45);
      final roundTrip = FocusSettings.fromJson(custom.toJson());
      expect(roundTrip.ambientSoundId, 'clock_tick');
      expect(roundTrip.ambientVolume, closeTo(0.45, 0.001));
    });

    test('FocusController syncs ambient sound ID on start and stops on pause/reset', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      final fc = FocusController(storage);

      await fc.updateSettings(fc.settings.copyWith(ambientSoundId: 'rain'));
      expect(FocusAmbientPlayer.instance.activeLoopId, isNull);

      fc.start();
      expect(FocusAmbientPlayer.instance.activeLoopId, 'rain');

      fc.pause();
      expect(FocusAmbientPlayer.instance.activeLoopId, isNull);

      fc.start();
      expect(FocusAmbientPlayer.instance.activeLoopId, 'rain');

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
