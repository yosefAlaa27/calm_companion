# Mizan 360 — Home UI, Theme, Widget Order, Snooze & Notch Plan (`HOME_UI_PLAN.md`)

## Phase 1: Today Header — Option C Implemented
- [x] Design & render 3 distinct compact header proposals in `design_proposals/` (EN LTR + AR RTL = 6 PNGs)
- [x] User selected **Option C** with smaller Start Focus card (`flex: 3`) and wider Quote card (`flex: 7`) keeping quote font/size
- [x] Implemented Option C compact header in `lib/screens/home_screen.dart` (removed `AppBar` + `0/8` bolt pill; single row with greeting icon, 2-line micro greeting + user name, tappable month selector, and inline progress micro-bar + count)

## Phase 2: Implementation (Items 2–5)

### Item 2 — Theme Recoloring Everywhere
- [x] Replace all hardcoded `MizanColors.primaryLavender` / `primaryLavenderDark` / purple hex outside theme definitions with `Theme.of(context).colorScheme`
- [x] Configure `ThemeData` component themes (`switchTheme`, `checkboxTheme`, `radioTheme`, `sliderTheme`, `progressIndicatorTheme`, `chipTheme`, buttons, `inputDecorationTheme`, container colors) for all palettes (light & dark)
- [x] Ensure non-user-colored UI follows active `ColorScheme`, while user-chosen habit colors remain intact
- [x] Add tests: Settings pumped under 3 non-purple themes + static guard against purple constants outside theme allowlist

### Item 3 — Widget Order = App Order
- [x] Create one shared habit-ordering function (`lib/services/habit_ordering.dart`) used by both Today (`home_screen.dart`) and widget export (`storage_service.dart`)
- [x] Verify Kotlin widget (`MizanWidgetService.kt`) preserves saved list order without period-based re-sorting
- [x] Refresh widget on reorder, sort/display mode change, start-of-week change, add, delete, check-in, and day change
- [x] Add unit tests for shared ordering function (custom order, new habits, deleted habits, widget export)

### Item 4 — Snooze Duration End-to-End
- [x] Settings dropdown offers `5, 10, 15, 20, 25, 30` minutes (preserving any existing saved value)
- [x] Localized snooze label helper with proper Arabic forms (`دقيقة` / `دقيقتان` / `دقائق`) and English placeholder
- [x] Wire snooze minutes to: regular habit notification action label, action handler delay, Dart full-screen alert (`habit_full_screen_alert.dart`), and native Kotlin alarm (`HabitAlarmManager.kt`, `HabitAlarmService.kt`, `HabitAlarmActivity.kt`, `MainActivity.kt`)
- [x] Sync snooze minutes to native SharedPreferences on change and app startup; reschedule pending habit notifications on change
- [x] Add unit tests for AR/EN labels for all values and computed snooze time

### Item 5 — Bottom Bar Notch Consistency
- [x] Identified root cause: `SafeArea(bottom: true)` in `HomeScreen` and `FocusTimerScreen` clipped scrollables in a straight line above `MainNavigationShell`'s `extendBody: true` notched `BottomAppBar`
- [x] Fixed with `SafeArea(bottom: false)` + safe bottom scroll padding so all 4 tabs show identical curved cradle & translucency, LTR & RTL safe, with last habit card never hidden behind bar/+ button

## Verification
- [x] `flutter analyze --no-pub` passes with 0 issues
- [x] `flutter test --no-pub` passes 100%
- [x] No debug/proposal code left in `lib/`; no commit or push
