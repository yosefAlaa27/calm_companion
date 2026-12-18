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

  group('Part B - Focus cloud-hosted CC0 nature sounds, persistence & lifecycle', () {
    test('Catalog has exact 5 CC0 nature sounds + none, zero bundled WAVs, AR/EN labels, and LICENSES.md', () {
      final l10nEn = AppLocalizations(const Locale('en'));
      final l10nAr = AppLocalizations(const Locale('ar'));

      expect(FocusAmbientCatalog.all.map((o) => o.id).toList(), [
        'none',
        'rain',
        'fire',
        'forest',
        'waves',
        'wind',
      ]);

      for (final opt in FocusAmbientCatalog.all) {
        expect(l10nEn.translate(opt.l10nKey), isNot(opt.l10nKey));
        expect(l10nAr.translate(opt.l10nKey), isNot(opt.l10nKey));
        if (opt.id != FocusAmbientCatalog.noneId) {
          expect(opt.remotePath, 'nature_sounds/${opt.id}.mp3');
          expect(opt.freesoundCc0Url, startsWith('https://freesound.org/'));
          final uri = FocusAmbientCatalog.firebaseDownloadUri(
            opt.remotePath!,
            bucketOverride: 'mizan-test.appspot.com',
          );
          expect(uri.toString(), contains('firebasestorage.googleapis.com'));
          expect(uri.toString(), contains('nature_sounds%2F${opt.id}.mp3'));
        }
      }

      // No ambient/nature sounds are bundled inside the APK assets directory
      // (short UI feedback chimes like complete.wav are separate).
      final soundsDir = Directory('assets/sounds');
      final bundledNature = soundsDir
          .listSync()
          .whereType<File>()
          .where((f) {
            final name = f.uri.pathSegments.last.toLowerCase();
            return name.startsWith('focus_') ||
                name.startsWith('rain.') ||
                name.startsWith('fire.') ||
                name.startsWith('forest.') ||
                name.startsWith('waves.') ||
                name.startsWith('wind.');
          })
          .toList();
      expect(bundledNature, isEmpty,
          reason: 'Nature sounds must be cloud-hosted, not bundled in APK');
      expect(File('assets/sounds/LICENSES.md').existsSync(), isTrue);
    });

    test('FocusSettings persists ambientSoundId & ambientVolume and migrates legacy sound IDs', () {
      const defaults = FocusSettings();
      expect(defaults.ambientSoundId, 'none');
      expect(defaults.ambientVolume, 0.7);

      expect(FocusSettings.migrateSoundId('fireplace'), 'fire');
      expect(FocusSettings.migrateSoundId('ocean'), 'waves');
      expect(FocusSettings.migrateSoundId('tick_clock'), 'none');
      expect(FocusSettings.migrateSoundId('rain'), 'rain');

      final migrated = FocusSettings.fromJson({
        'focusMin': 20,
        'ambientSoundId': 'fireplace',
      });
      expect(migrated.ambientSoundId, 'fire');
      expect(migrated.ambientVolume, 0.7);

      final custom = defaults.copyWith(ambientSoundId: 'rain', ambientVolume: 0.45);
      final roundTrip = FocusSettings.fromJson(custom.toJson());
      expect(roundTrip.ambientSoundId, 'rain');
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
