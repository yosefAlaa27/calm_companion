# Floating Pill Flicker Fix & Full Audit – Living Plan

## Part 1: Floating Pill Flicker Root Cause & Solution

### Root Causes Found in Code
1. **Self-overlay feedback loop (`MizanAccessibilityService.kt` + `WellbeingMonitorService.kt`)**:
   - When `FloatingSessionBubbleService` called `windowManager.addView(pill, params)`, Android emitted `AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED` with `event.packageName == com.calmdaily.calm_companion` (our own package, class `android.widget.LinearLayout`).
   - `MizanAccessibilityService` forwarded this as `ACTION_FOREGROUND_CHANGED` to `WellbeingMonitorService`.
   - `WellbeingMonitorService.checkForegroundApp` saw `pkg == packageName` and immediately called `hideForegroundIndicatorOnly()`, which called `stopService(FloatingSessionBubbleService)` -> `windowManager.removeView(pill)`.
   - On the next 500ms poll tick, `getForegroundPackage(null)` saw the limited app still in foreground and called `startService(ACTION_SHOW)` -> `windowManager.addView(pill)` again, repeating the disappear/reappear flicker loop.
2. **Transient windows (IME keyboards, popups, dialogs) causing immediate teardown**:
   - `MizanAccessibilityService` forwarded keyboard/IME, popup, and toast `TYPE_WINDOW_STATE_CHANGED` events as foreground app switches, immediately hiding/destroying the pill with zero debounce.
3. **Redundant `startService` / `stopService` races every 500ms**:
   - `WellbeingMonitorService` called `FloatingSessionBubbleService.showCompactPill(...)` on every 500ms poll tick even when `(pkg, method, timeText, actionText)` had not changed.
   - `FloatingSessionBubbleService.hide()` called `stopService()`, racing against `startService(ACTION_SHOW)` and repeatedly destroying/recreating the overlay view.

### Solution Implemented
- [x] **Filter self-overlay & transient windows in `MizanAccessibilityService.kt`**: Ignore our own package unless `className` is an Activity, and ignore IME/keyboard/popup/toast windows.
- [x] **Single source of truth, deduplication & hide debounce in `WellbeingMonitorService.kt`**:
  - Deduplicate `showForegroundIndicator` by `(pkg, method, timeText, actionText)` signature so unchanged ticks do not send redundant `startService` intents.
  - Cancel any pending hide when `showForegroundIndicator` runs.
  - Debounce non-immediate hides by `450ms` so transient window changes during app load never flicker the pill; keep immediate hide for explicit Relock/End, block overlay, launcher, or screen-off.
- [x] **Update-in-place & race-free hide in `FloatingSessionBubbleService.kt`**:
  - Track `isRunning` and update existing `TextView`/`ImageView` only when values actually change; never call `updateViewLayout` outside user drag.
  - Send `ACTION_HIDE` instead of `stopService()` from `hide(context)` when running so `onStartCommand` serializes show/hide cleanly on the main thread.

### Manual Device Test Steps (Part 1)
1. Enable a Mindful Pause or Time Limit rule on Chrome (or YouTube).
2. Open the limited app and wait 10 seconds while it finishes loading — verify the pill appears once and stays rock-solid without shaking, disappearing, or reappearing.
3. Tap the search/address bar to open the keyboard — verify the pill stays visible and does not flicker.
4. Drag the pill to a new position — verify it moves smoothly and stays put across timer ticks.
5. Tap the action button (`Relock (+0.5)` / `End`) — verify the pill disappears immediately and returns to home.
6. Press Home or switch to an unlimited app — verify the pill disappears cleanly within ~0.5s.

---

## Part 2: Security & iOS-Readiness Audit Checklist
- [x] Inspect `AndroidManifest.xml`, `build.gradle.kts`, `pubspec.yaml`, and Kotlin/Dart files for security issues
- [x] Check dependency versions (22 packages have newer versions; no critical blockers)
- [x] Audit iOS readiness (platform guards clean, zero `dart:io` assumptions, all plugins iOS-compatible, `Info.plist` TODOs & Screen Time/Alarm/WidgetKit product blockers documented)
- [x] Apply safe security fixes (`android:usesCleartextTraffic="false"` in `AndroidManifest.xml`, `filterTouchesWhenObscured = true` on floating pill action button)
- [x] Run `flutter analyze` and `flutter test`
