# Wellbeing App List Redesign — Living Plan (`WELLBEING_LIST_PLAN.md`)

## Part A: Wellbeing Tab Redesign
- [x] **1. Filter Chips & Persistence** (`lib/services/wellbeing_service.dart`, `lib/screens/wellbeing_screen.dart`):
  - [x] Replace old `All` / `Blocked` dropdown with `"Usage"` and `"Blocked"` `ChoiceChip`s.
  - [x] `"Usage"` lists all installed apps sorted by today's usage highest-to-lowest (`sortAppsByUsage`).
  - [x] `"Blocked"` lists only configured groups and individually blocked apps.
  - [x] Persist selected filter chip in `SharedPreferences` (`mizan_limits_filter_v1`), restored across tab switches and app restarts.
- [x] **2. Blocked List Layout** (`lib/services/wellbeing_list_helper.dart`, `lib/screens/wellbeing_screen.dart`):
  - [x] Groups first (ordered by stable `groupNumber`), then individually blocked apps.
  - [x] Each group renders as ONE compact row named `"Group 1"`, `"Group 2"`... (localized AR/EN), with a group icon (`Icons.layers_rounded`), time limit / launch limit badges, paused state if paused, and rule description at bottom.
  - [x] Tapping a group opens a sheet listing its member apps in the normal compact app-row look (with group Edit / Pause / Enable / Delete actions).
  - [x] Compact row padding & margins (`vertical: 8`, `bottom: 7`, `borderRadius: 20`).
- [x] **3. Long-Press Multi-Select** (`lib/screens/wellbeing_screen.dart`, `lib/screens/limit_rule_flow.dart`):
  - [x] Removed old header multi-select toggle button.
  - [x] Long-pressing any app enters selection mode; tapping selects/deselects more; confirm button opens `LimitRuleFlowScreen` and saves rules as a numbered group (`allocateGroupNumber()`).
  - [x] Cancel button and system Back (`PopScope`) exit selection mode.
- [x] **4. Pause / Resume with Timer-Wheel Picker** (`lib/models/app_limit_rule.dart`, `lib/services/limit_rule_engine.dart`, `lib/services/wellbeing_service.dart`, `lib/screens/wellbeing_screen.dart`, `WellbeingMonitorService.kt`):
  - [x] Added `pausedUntilMs` to `AppLimitRule` (persisted in JSON & native `rule_v3_<pkg>`, survives restarts and reboots).
  - [x] Reused `RuleWheelPickerRow` (hours + minutes) in `_showPausePickerSheet` with two options: timed pause (auto-resumes on expiry) and indefinite pause ("Pause until I turn it back on").
  - [x] Added immediate "Enable" action and paused state + remaining time display on paused rows and groups.
  - [x] Updated `LimitRuleEngine` and `WellbeingMonitorService.kt` to ignore paused rules and auto-resume when `nowMs >= pausedUntilMs`.
- [x] **5. Localization & RTL**:
  - [x] All new strings added to `app_localizations.dart` in AR & EN; mirrored chevrons for RTL.

## Part B: Notifications Audit
- [x] Full audit table written to `NOTIFICATIONS_AUDIT.md`.
- [x] Fixed empty foreground notification in `WellbeingMonitorService.buildNotification()` (ID `9201`).
- [x] Removed `"Skip"` (`habit_skip` / `تخطّي` / `تجاهل`) action from habit notifications, handler, and alarm screens; kept only "Mark as done" and "Remind in 15 min".
- [x] Localized all Wellbeing, Habit, and Focus notifications in AR & EN following the active app locale.

## Verification
- [x] Unit tests added in `test/wellbeing_list_and_notifications_test.dart`.
- [x] `flutter analyze` and `flutter test` pass to completion (0 issues, 89/89 tests passed).
