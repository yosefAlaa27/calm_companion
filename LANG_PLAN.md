# Localization & Locale Consistency Plan (`LANG_PLAN.md`)

## Completed
- [x] **Focus Tab (`lib/screens/focus_timer_screen.dart`)**:
  - Localized title (`focus_timer_title`), Analytics & Settings button, strict mode short labels (Flexible / Stay in App / Face-Down), phase labels (`Focus Session 1/4`, Short/Long Break), controls (Start Focus, Pause, Next Phase, Reset, Skip), failure screen, and category picker sheet.
- [x] **Focus Analytics & Settings (`lib/screens/focus_analytics_settings_screen.dart`)**:
  - Localized Day/Week/Month segmented toggle, empty states, session headings, timer settings labels (`Focus (min)`, `Short (min)`, `Long (min)`, `Sessions before long break`, `Save`), auto-transition & subtitles, sounds toggle, Focus Categories section & Add/Edit dialog, and Interruptions label.
  - Replaced hardcoded `'ar'` `DateFormat` with active app locale (`17 December 2026` in EN, Arabic month names in AR) with consistent Latin digits matching the calendar grid.
  - Fixed RTL/LTR chevron direction for period & calendar navigation.
- [x] **Seeded Default Focus Categories (`lib/models/focus_category.dart`, `lib/services/storage_service.dart`, `lib/services/focus_controller.dart`)**:
  - Added `defaultKey` (`focus_cat_study`) with automatic safe migration of existing saved `cat_study` (`مذاكرة`/`Study`).
  - User-created and renamed categories clear `defaultKey` and render exactly as typed.
- [x] **Habit Icon Picker (`lib/widgets/habit_icon_picker_dialog.dart`)**:
  - Localized title, search hint, "All" chip, category headers/chips, empty state, and icon tooltips.
- [x] **Habit Form & Detail (`lib/screens/habit_form_screen.dart`, `lib/screens/habit_detail_screen.dart`, `lib/widgets/habit_frequency_widgets.dart`)**:
  - Localized Start-date display using active app locale (`formatLocalizedHabitDate`) and icon count subtitle.
- [x] **RTL Icon Fix (`lib/screens/limit_rule_flow.dart`)**:
  - Mirrored method picker chevron for RTL (`chevron_left_rounded` in AR, `chevron_right_rounded` in EN).
- [x] **Automated Tests (`test/lang_icons_habit_form_test.dart`)**:
  - AR/EN key parity check on `app_localizations.dart`.
  - Guard test failing on hardcoded Arabic literals in localized `lib/screens/` and `lib/widgets/`.
  - Default `FocusCategory` localization/migration & locale-aware date formatting tests.

## Remaining (Tracked for Follow-Up)
- [ ] `lib/screens/wellbeing_screen.dart` (inline `isAr ? ... : ...` strings — ~44 lines)
- [ ] `lib/screens/settings_screen.dart` (inline `isAr ? ... : ...` strings — ~11 lines)
- [ ] `lib/widgets/numeric_progress_dialog.dart` (inline `isAr ? ... : ...` strings — ~12 lines)
- [ ] `lib/screens/habit_full_screen_alert.dart` (4 Arabic literals)
- [ ] `lib/screens/habit_form_screen.dart` (2 remaining inline `isAr ? ... : ...` strings)
- [ ] `lib/screens/home_screen.dart` (1 inline string)
- [ ] `lib/screens/zen_pause_and_block_screens.dart` (unused legacy file — consider removing)
- [ ] Native Android wellbeing/alarm strings (`WellbeingMonitorService.kt`, `WellbeingOverlayActivity.kt`, `HabitAlarmService.kt`)
