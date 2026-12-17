# Mizan 360 (`calm_companion`) — Read-Only Code Review

> **Scope & Context**: Read-only review of the Flutter (`lib/`, `test/`) and native Android (`android/app/src/main/kotlin/`) codebase, focusing on recent Floating Pill (`FloatingPillController.kt`, `WellbeingMonitorService.kt`, `WellbeingOverlayActivity.kt`, `MizanAccessibilityService.kt`), Limits Redesign (`app_limit_rule.dart`, `limit_rule_engine.dart`, `limit_rule_flow.dart`, `limit_rule_widgets.dart`), Wellbeing bucketing (`wellbeing_buckets.dart`, `MainActivity.kt`), Habit scheduling/stats, Cloud Sync, Localization, Security, and Test coverage.
> **Temporary Debug Flag Status**: `MizanPillLogger.ENABLE_TEMP_DEBUG_LOGS` in `android/app/src/main/kotlin/com/calmdaily/calm_companion/FloatingPillController.kt:42` is now `false` (fixed).

---

## High Priority

### 1. [FIXED] `excludePackage` does not remove v3 limit rules
- **File**: `lib/services/wellbeing_service.dart` (`excludePackage`, lines 47–57)
- **Issue**: `excludePackage()` only clears legacy v2 keys (`saveLimit(packageName, 0)` and `toggleFocusLock(packageName, false)`) and never calls `deleteLimitRule(packageName)`.
- **Why it matters**: If a user excludes an app that has an active v3 rule (`mizan_limit_rules_v3` / `rule_v3_<pkg>`), the app disappears from the Wellbeing UI lists, yet `WellbeingMonitorService` continues enforcing the rule and showing the floating pill/overlay for an excluded app.
- **Suggested fix**: Call `await deleteLimitRule(packageName);` inside `excludePackage(packageName)`.
- **Effort**: Small

### 2. [FIXED] `mizan_limit_rules_v3` is omitted from Guest Migration and Cloud Sync
- **File**: `lib/services/wellbeing_service.dart` (`migrateGuestToUser`, lines 69–88; `exportUserSettings`, lines 90–96; `importUserSettings`, lines 98–133) and `lib/services/cloud_sync_service.dart` (`applySnapshotToLocal`, lines 397–401)
- **Issue**: `_keyLimitRulesV3` is not included in `migrateGuestToUser`, `exportUserSettings`, or `importUserSettings`. Additionally, `importUserSettings` does not push restored rules to native `WellbeingMonitorService` via `setAppRule`.
- **Why it matters**:
  - Guest users who create v3 limit rules lose them when signing in and migrating data.
  - Signed-in users' v3 limit rules (including `specificIntervals`, `quickBlock`, `mindfulPause`, and multi-app groups) are never backed up to or restored from Firestore.
- **Suggested fix**: Add `_keyLimitRulesV3` to `migrateGuestToUser`, `exportUserSettings`, and `importUserSettings`, and re-sync restored rules to Android via `setAppRule` (and `WellbeingMonitorService.startIfNeeded`) after import.
- **Effort**: Small

### 3. [FIXED] Shared-group `launchCount` bypasses the 10-second launch debounce
- **File**: `android/app/src/main/kotlin/com/calmdaily/calm_companion/WellbeingMonitorService.kt` (`recordLeftForeground`, lines 648–666; `evaluateV3Rule`, lines 822–826 & 898–903)
- **Issue**: When `sharedGroupCounter == true`, `launchCount` reads `lastLeftForegroundMs` from `"state_v3_group_$groupId"`, but `recordLeftForeground()` only writes `lastLeftForegroundMs` to `"state_v3_$pkg"`.
- **Why it matters**: `lastLeftForegroundMs` in the shared group state stays `0L`, so `(lastLeft == 0L || now - lastLeft >= 10_000L)` is always true. Brief app switches or transient interruptions within 10 seconds double-count launches in shared groups.
- **Suggested fix**: In `recordLeftForeground()`, check `rule_v3_$pkg` for `sharedGroupCounter && groupId.isNotEmpty()` and update `lastLeftForegroundMs` on `"state_v3_group_$groupId"` as well (or instead).
- **Effort**: Small

### 4. [FIXED] `getUsageSecondsInPeriod` counts screen-off time if pause event is missed
- **File**: `android/app/src/main/kotlin/com/calmdaily/calm_companion/WellbeingMonitorService.kt` (`getUsageSecondsInPeriod`, lines 502–544)
- **Issue**: `getUsageSecondsInPeriod()` filters `UsageEvents` by `event.packageName != pkg` before checking event types, so it never observes `SCREEN_NON_INTERACTIVE` or `KEYGUARD_SHOWN` (unlike `MainActivity.queryUsageStatsForRange` at lines 605–609).
- **Why it matters**: If the screen locks/turns off while `pkg` is foregrounded without an immediate `ACTIVITY_PAUSED`, `activeStart` remains open until `now`, inflating `usedSecondsInPeriod` and potentially triggering premature `useLimit` blocks.
- **Suggested fix**: Track `SCREEN_NON_INTERACTIVE` / `KEYGUARD_SHOWN` (and other apps' `ACTIVITY_RESUMED`) in `getUsageSecondsInPeriod()` to close `activeStart`.
- **Effort**: Small

### 5. [FIXED] Editing a v3 rule does not reset stale native counter/warning state
- **File**: `android/app/src/main/kotlin/com/calmdaily/calm_companion/MainActivity.kt` (`setAppRule`, lines 129–140)
- **Issue**: `setAppRule` overwrites `rule_v3_$pkg` in `mizan_native_wellbeing` without clearing or reconciling `state_v3_$pkg` (or `state_v3_group_$groupId`), and does not store `name_$pkg`.
- **Why it matters**: If a user increases `allowedMinutes` after `warn60Sent = true` was already triggered, the 1-minute warning won't fire again in that period. Changing a rule's `groupId` or `method` can also inherit stale period counters. Without `name_$pkg`, `WellbeingMonitorService.resolveAppName()` falls back to `PackageManager.getApplicationInfo` on every 500 ms tick.
- **Suggested fix**: When `setAppRule` saves a rule, write `name_$pkg` if `appName` is provided, and reset `warn60Sent` (or clear `state_v3_$pkg` when method/group changes).
- **Effort**: Small

---

## Medium Priority

### 6. [FIXED] `MizanPillLogger.ENABLE_TEMP_DEBUG_LOGS` is still `true`
- **File**: `android/app/src/main/kotlin/com/calmdaily/calm_companion/FloatingPillController.kt` (line 42)
- **Issue**: `const val ENABLE_TEMP_DEBUG_LOGS = true` forces `MizanPill` debug/warning logs to emit in release builds regardless of `ApplicationInfo.FLAG_DEBUGGABLE`.
- **Why it matters**: Emits continuous foreground/state-transition logs to `logcat` on production devices.
- **Suggested fix**: Flip `ENABLE_TEMP_DEBUG_LOGS = false` once on-device pill verification is complete.
- **Effort**: Small

### 7. Native `unlockAtMs` / `unlockText` mismatch for interval-gated & full-day rules
- **File**: `android/app/src/main/kotlin/com/calmdaily/calm_companion/WellbeingMonitorService.kt` (lines 773–774, 862–863, 911–912)
- **Issue**:
  - `specificIntervals` with `fullDay == true` passes `unlockAtMs = 0L` and `"تفتح غدًا"` instead of the next day's midnight timestamp.
  - `useLimit` and `launchCount` with `period == "day"` and `fullDay == false` (interval-gated) pass `"تفتح غدًا"` / `unlockAtMs = 0L` instead of the active interval's `endMs`.
- **Why it matters**: `WellbeingOverlayActivity` only shows the live countdown timer when `unlockAtMs > System.currentTimeMillis()`, and telling the user "opens tomorrow" when their interval ends in 30 minutes is misleading.
- **Suggested fix**: Compute and pass `nextDayStartMs` for `fullDay == true` (or `intervalEndMs` when `fullDay == false`).
- **Effort**: Small

### 8. `launchCount` `newlyEntered` edge cases on overlay exit & service start
- **File**: `android/app/src/main/kotlin/com/calmdaily/calm_companion/WellbeingMonitorService.kt` (`handleOverlayActivityState`, lines 302–313; `checkForegroundApp`, lines 575–579 & 834)
- **Issue**:
  - When `WellbeingMonitorService` starts/restarts while a `launchCount` app is already in foreground (`lastForegroundPkg == null`), `newlyEntered` (`pkg != prevPkg`) evaluates to `true` and counts an extra launch.
  - When `MindfulPause` overlay closes into a session, `handleOverlayActivityState` sets `lastForegroundPkg = targetPkg` before calling `checkForegroundApp(targetPkg)`, forcing `newlyEntered = false`.
- **Why it matters**: Service restarts can over-count `launchCount` by 1.
- **Suggested fix**: Guard `newlyEntered` against `prevPkg != null` (or track `lastCountedPkg` separately from `lastForegroundPkg`).
- **Effort**: Small

### 9. `buildBuckets` averages `'week'` and `'month'` by fixed 7 / 30 days
- **File**: `lib/services/wellbeing_buckets.dart` (`buildBuckets`, lines 43–44)
- **Issue**: `divisor` is hardcoded to `7` for `'week'` and `30` for `'month'` when `dayCountOverride` is null.
- **Why it matters**: When viewing the current week or current month (`offset == 0`) on e.g. day 2 of the week/month, dividing by 7 or 30 significantly under-reports average hourly usage.
- **Suggested fix**: Pass `dayCountOverride` from `WellbeingService.getUsageBuckets()` based on elapsed days in the requested range (1..7 for current week, 1..daysElapsed for current month, actual days in month for past months).
- **Effort**: Small

### 10. Habit statistics & notifications ignore `startOfWeek` / `startDate` in several paths
- **Files**:
  - `lib/models/habit.dart` (`totalCompletions`, line 410; `completionRateForMonth`, line 430)
  - `lib/services/notification_service.dart` (`scheduleHabitReminder`, lines 561–583)
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/HabitAlarmManager.kt` (`computeNextTriggerMs`, lines 330–356)
- **Issue**:
  - `Habit.totalCompletions` and `Habit.completionRateForMonth` call `isScheduledFor(date)` without `startOfWeek` (defaulting to Monday `1` even if the user selected Saturday/Sunday).
  - `NotificationService.scheduleHabitReminder` (`daily` / `weeklyTimes`) and `HabitAlarmManager.computeNextTriggerMs` (`daily` / `weeklyDays`) schedule starting immediately without checking if `habit.startDate` is in the future.
- **Why it matters**: `weeklyTimes` completion percentages and `totalCompletions` can be off when `startOfWeek != 1`, and habits with a future `startDate` can still fire alarms/notifications early.
- **Suggested fix**: Pass `startOfWeek` into `completionRateForMonth`/`totalCompletions`, and clamp initial notification/alarm `from` date to `habit.startDate` when `startDate` is in the future.
- **Effort**: Medium

### 11. Hardcoded Arabic/English strings & forced RTL in native Android and Flutter screens
- **Files**:
  - Native Android: `WellbeingMonitorService.kt` (lines 610, 749, 773, 795, 863, 876, 884–885, 912, 925, 934, 976, 990, 1052, 1061, 1090, 1216, 1229, 1239–1240, 1345, 1377–1387), `WellbeingOverlayActivity.kt` (lines 101, 176–178, 190, 241–243, 255, 285, 317, 347 `"left · m"`, 419, 440, 468, 491, 496–497)
  - Flutter: `wellbeing_screen.dart` (44 lines with inline Arabic), `focus_analytics_settings_screen.dart` (27), `focus_timer_screen.dart` (23), `numeric_progress_dialog.dart` (12), `settings_screen.dart` (11), `cloud_sync_service.dart` (lines 164, 213), `notification_action_handler.dart` (lines 9–15, 54)
  - RTL icon: `lib/screens/limit_rule_flow.dart` (line 408) uses `Icons.chevron_right_rounded` (does not auto-mirror in RTL).
- **Why it matters**: Switching the app language to English leaves all native wellbeing screens, pill labels, and notifications in Arabic (or mixed Arabic/English like `"Relock"`, `"End"`, `"left"`), and `WellbeingOverlayActivity` forces `LAYOUT_DIRECTION_RTL` even for English users.
- **Suggested fix**: Pass the user's `locale` (`ar`/`en`) to native preferences (or resolve via `strings.xml` / localized strings map), use `Icons.chevron_left_rounded` / `Directionality` or `Icons.arrow_forward_ios_rounded` in `limit_rule_flow.dart`, and move inline `isAr ? ... : ...` strings into `app_localizations.dart`.
- **Effort**: Medium–Large

### 12. Security: `android/app/google-services.json` is tracked in git
- **File**: `android/app/google-services.json`
- **Issue**: `google-services.json` is committed to the git repository (checked via `git ls-files`). No `key.properties` or `.jks`/`.keystore` files are tracked.
- **Why it matters**: If the repository is public or shared, Firebase project identifiers and API keys are exposed. (Permissions in `AndroidManifest.xml`—`PACKAGE_USAGE_STATS`, `SYSTEM_ALERT_WINDOW`, `BIND_ACCESSIBILITY_SERVICE`, `SCHEDULE_EXACT_ALARM`, `USE_FULL_SCREEN_INTENT`—are all required by core features, `canRetrieveWindowContent="false"` is properly set on `MizanAccessibilityService`, and `allowBackup="false"` / `usesCleartextTraffic="false"` are enabled.)
- **Suggested fix**: Verify Firestore rules strictly enforce `request.auth != null && request.auth.uid == uid` on `users/{uid}`, and consider gitignoring `google-services.json` for public repos (providing it via CI secrets).
- **Effort**: Small

### 13. Test Gaps in Critical Flows
- **Files**: `test/`
- **Missing tests**:
  1. `WellbeingService` v3 persistence (`loadLimitRules`, `saveLimitRule`, `deleteLimitRule`, `excludePackage` removing v3 rules, `migrateGuestToUser`, `exportUserSettings` / `importUserSettings`).
  2. `buildWeeklyDayBuckets` and `buildBuckets` with `dayCountOverride` in `test/wellbeing_buckets_test.dart`.
  3. `Habit.completionRateForMonth` / `totalCompletions` with `startOfWeek` != 1, and future `startDate` notification scheduling.
  4. Widget tests for `LimitRuleFlowScreen` (5-method picker, interval overlap rejection, multi-app group `sharedGroupCounter`).
- **Why it matters**: High-risk persistence, sync, and UI flows currently have zero automated regression coverage.
- **Suggested fix**: Add unit tests for #1–#3 first, then widget tests for `LimitRuleFlowScreen`.
- **Effort**: Medium

---

## Low Priority

### 14. Unused / Dead Dart Files
- **Files**:
  - `lib/screens/zen_pause_and_block_screens.dart`
  - `lib/screens/login_screen.dart`
  - `lib/widgets/full_screen_alert_dialog.dart`
- **Issue**: None of these files are imported or referenced anywhere in `lib/` or `test/`.
- **Why it matters**: Increases maintenance surface and potential confusion during future edits.
- **Suggested fix**: Confirm they are obsolete and delete them.
- **Effort**: Small

### 15. Deprecated `onBackPressed()` in `WellbeingOverlayActivity`
- **File**: `android/app/src/main/kotlin/com/calmdaily/calm_companion/WellbeingOverlayActivity.kt` (lines 573–576)
- **Issue**: Overrides deprecated `onBackPressed()`.
- **Why it matters**: If predictive back gesture is enabled in future Android SDK targets, `onBackPressed()` may not be invoked.
- **Suggested fix**: Register `OnBackInvokedCallback` on API 33+ alongside `onBackPressed()` fallback.
- **Effort**: Small

### 16. Stale Checklist in `docs/feature_checklist.md`
- **File**: `docs/feature_checklist.md` (lines 45–62)
- **Issue**: Update 2 Phases 1–6 are still marked `[ ]` even though they are implemented.
- **Why it matters**: Misleading documentation for contributors/agents.
- **Suggested fix**: Mark completed items `[x]`.
- **Effort**: Small

---

## Short Ordered Fix List
1. **Fix `excludePackage()`** in `lib/services/wellbeing_service.dart` to call `deleteLimitRule(packageName)` (Small).
2. **Add `mizan_limit_rules_v3` to `migrateGuestToUser`, `exportUserSettings`, and `importUserSettings`** in `lib/services/wellbeing_service.dart` + native `setAppRule` sync on restore (Small).
3. **Fix shared-group `lastLeftForegroundMs`** in `WellbeingMonitorService.recordLeftForeground()` so 10s launch debounce works for multi-app groups (Small).
4. **Fix `getUsageSecondsInPeriod()`** in `WellbeingMonitorService.kt` to close `activeStart` on `SCREEN_NON_INTERACTIVE` / `KEYGUARD_SHOWN` (Small).
5. **Write `name_$pkg` and reset stale warning/state** in `MainActivity.setAppRule` when editing rules (Small).
6. **Pass `dayCountOverride`** to `buildBuckets()` for current-week/current-month averages, and fix `unlockAtMs` for interval-gated / full-day overlays (Small).
7. **Flip `MizanPillLogger.ENABLE_TEMP_DEBUG_LOGS = false`** once on-device verification is finished (Small).
8. **Add unit tests** for `WellbeingService` v3 persistence/migration/exclusion, `buildWeeklyDayBuckets`, and `Habit` `startOfWeek` stats (Medium).
9. **Clean up dead files** (`zen_pause_and_block_screens.dart`, `login_screen.dart`, `full_screen_alert_dialog.dart`) and update `docs/feature_checklist.md` (Small).
10. **Localize native Wellbeing strings & remaining Flutter inline strings**, and fix RTL chevron in `limit_rule_flow.dart` (Medium–Large).
