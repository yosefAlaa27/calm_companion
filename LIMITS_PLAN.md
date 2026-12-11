# Limits Rule Creation Redesign – Living Plan

## Existing Methods Inspected
- `lib/models/app_limit_rule.dart` (`LimitMethod`) & `lib/screens/limit_rule_flow.dart`:
  1. `useLimit` – Use Limit (kept, redesigned with wheel pickers + intervals + motivational text)
  2. `launchCount` – Number of Launches (kept, redesigned with wheel picker + intervals + motivational text)
  3. `waitTimer` – Wait Timer (**removed from method picker**; enum/engine branch retained only for backward-compatible migration of existing saved rules)
  4. `mindfulPause` – Mindful Pause (kept, redesigned with seconds wheel picker default 5s + motivational text)
- **Added Methods**:
  5. `specificIntervals` – Specific Time Intervals ("e.g. 10 am to 6 pm")
  6. `quickBlock` – Quick Block ("e.g. next 10 minutes")

## Phase 1 – Rule Model, UI Redesign, Engine & Kotlin Monitor
- [x] **1. Rule Model & Serialization** (`lib/models/app_limit_rule.dart`)
  - [x] Add `LimitMethod.specificIntervals`, `LimitMethod.quickBlock`
  - [x] Add `TimeIntervalRange` (`startMinute`, `endMinute`, midnight-crossing matching, overlap check)
  - [x] Add `fullDay`, `intervals`, `quickBlockEndMs`, `motivationalText`, `groupId`, `sharedGroupCounter` fields with safe migration defaults in `fromJson`/`toJson`
- [x] **2. Rule Engine** (`lib/services/limit_rule_engine.dart`)
  - [x] Enforce `fullDay` + `intervals` matching in local time (including midnight-crossing ranges)
  - [x] Implement `specificIntervals` (block during active weekday + interval)
  - [x] Implement `quickBlock` (block until `quickBlockEndMs`, auto-expire when `nowMs >= quickBlockEndMs`)
  - [x] Support shared group state key (`groupId` + `sharedGroupCounter`) for Phase 2
- [x] **3. Localization** (`lib/l10n/app_localizations.dart`)
  - [x] Add all AR + EN strings for method picker, section titles, intervals, quick block, wheel units, motivational text defaults (`إن مع العسر يسرا` / EN default), and multi-app groups
- [x] **4. Shared Reusable Building Blocks** (`lib/widgets/limit_rule_widgets.dart`)
  - [x] `RuleSectionCard` (section title above rounded card)
  - [x] `RuleWeekdaySelector` (7 circular toggles M T W T F S S)
  - [x] `RuleIntervalsSection` (Full day switch + `+` tile to add/remove non-overlapping start/end ranges, midnight-crossing supported)
  - [x] `RuleWheelPickerRow` (`ListWheelScrollView` Cupertino-style wheels for hr/min, days/hr/min, launch count, seconds)
  - [x] `RuleMotivationalTextCard` (multiline editable field with localized default + reset button)
- [x] **5. Method Picker & Rule Flow Redesign** (`lib/screens/limit_rule_flow.dart`, `lib/screens/wellbeing_screen.dart`)
  - [x] Remove `waitTimer` from method picker; add `specificIntervals` & `quickBlock` cards
  - [x] Redesign config screen for all 5 methods using the shared building blocks
  - [x] Update `WellbeingScreen` rule summary/icon mapping for new methods
- [x] **6. Kotlin Monitor & Overlay** (`WellbeingMonitorService.kt`, `WellbeingOverlayActivity.kt`)
  - [x] Enforce `specificIntervals`, `quickBlock` (persisted `quickBlockEndMs`), and `fullDay`/`intervals` for `useLimit`/`launchCount`/`mindfulPause`
  - [x] Pass `motivationalText` to `WellbeingOverlayActivity` and render it on block/pause screens
  - [x] Re-read Kotlin edits carefully (no local Android SDK)
- [x] **7. Phase 1 Unit Tests & Verification**
  - [x] Add unit tests in `test/limit_rule_engine_test.dart` for weekday filtering, ranges crossing midnight, overlap rejection, quick-block expiry, launch counting, and old-rule migration
  - [x] Run `flutter analyze` and `flutter test` — passed (+63 tests, 0 issues)

## Phase 2 – Multi-App Groups
- [x] **8. Multi-Select Mode in Wellbeing Limits Tab** (`lib/screens/wellbeing_screen.dart`, `lib/screens/limit_rule_flow.dart`)
  - [x] Small toggle button in Limits tab header to enter multi-select mode
  - [x] Select multiple apps -> tap action bar -> open `LimitRuleFlowScreen` for the group
  - [x] Add "Combined/shared counter" switch (default ON) for `useLimit` and `launchCount`
  - [x] Apply rules to all selected apps (Quick Block & Time Intervals per app; Time/Launch limits share `groupId` counter when switch is ON)
- [x] **9. Kotlin Monitor Shared Group Counter** (`WellbeingMonitorService.kt`)
  - [x] When `sharedGroupCounter == true` and `groupId` is non-empty, key period usage/launch counters by `state_v3_group_<groupId>`
- [x] **10. Phase 2 Tests & Final Verification**
  - [x] Add unit test for shared group counter across multiple apps
  - [x] Run `flutter analyze` and `flutter test`
