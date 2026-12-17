# Focus Sounds, Localization & Bottom Nav Icons — Living Plan (`FOCUS_PLAN.md`)

## Part A: Focus Sounds
- [x] **Audio Package**: Reused `audioplayers: ^6.8.1` already in `pubspec.yaml` (no new dependencies).
- [x] **CC0 Sound Assets (`assets/sounds/`, `assets/sounds/LICENSES.md`)**:
  - [x] Generated 8 seamless looping 16 kHz mono WAV files (`focus_tick_clock.wav`, `focus_tick_digital.wav`, `focus_rain.wav`, `focus_wind.wav`, `focus_forest.wav`, `focus_white_noise.wav`, `focus_ocean.wav`, `focus_fireplace.wav`), ~937 KB total (< 3 MB), all CC0 1.0 Public Domain via `tools/generate_focus_sounds.py`.
- [x] **Playback & Persistence (`lib/services/sound/focus_ambient_player.dart`, `lib/models/focus_settings.dart`, `lib/services/focus_controller.dart`)**:
  - [x] Persisted `ambientSoundId` (default `'none'`) in `FocusSettings`.
  - [x] Loop starts when timer runs; pauses/stops when paused, reset, failed, or disposed; handles audio focus (`gainTransientMayDuck`) and never crashes on audio errors.
  - [x] Preview play/stop inside bottom sheet (auto-stops preview on dismiss).
- [x] **Focus Tab UI (`lib/screens/focus_timer_screen.dart`)**:
  - [x] Added small music-note icon button in the corner below the Focus Timer title opening the Focus Sounds bottom sheet.

## Part B: Language Consistency & Notifications
- [x] Localized Focus Timer, Focus Analytics & Settings, Default Focus Category (`cat_study`), Focus End notification (`_scheduleFlexibleEndIfNeeded`), Icon Picker, and `numeric_progress_dialog.dart` in AR & EN.
- [x] Verified AR/EN key parity in `app_localizations.dart`, zero empty notifications, and `"Skip"` completely removed from habit notifications (only `"Mark as done"` and `"Remind in 15 min"`).

## Part C: Bottom Navigation Bar Icons (`lib/widgets/animated_nav_icons.dart`, `lib/screens/main_navigation_shell.dart`)
- [x] **Me**: Slowed bottom-to-top rise animation to `680ms` (~1.8x longer) with `Curves.easeOutCubic`.
- [x] **Wellbeing**: Left unchanged.
- [x] **Today**: Enhanced tear-off calendar page (binding rings on top, colored header band, large current day number) with `600ms` top-hinged 3D `rotateX` page-flip animation.
- [x] **Focus**: Alarm-clock vector icon with `400ms` short ring/wiggle animation on tap.
- [x] All three icons respect `MediaQuery.disableAnimationsOf(context)`.

## Verification
- [x] Unit & widget tests added in `test/focus_sounds_and_nav_test.dart`.
- [x] `flutter analyze` and `flutter test` pass to completion (0 issues, 93/93 tests passed).
