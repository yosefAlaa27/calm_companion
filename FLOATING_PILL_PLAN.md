# Floating Pill Architecture & Verification Plan

## Root Causes Found in Full Forensic Trace
1. **Two competing overlay owners + background `startService()` failures**:
   - Both `WellbeingOverlayActivity.startMindfulSessionAndFinish()` and `WellbeingMonitorService.showForegroundIndicator()` directly started `FloatingSessionBubbleService`.
   - `FloatingSessionBubbleService` was a separate non-foreground `Service`; on Android 12+, calling `startService()` from background throws `BackgroundServiceStartNotAllowedException` (silently swallowed) and raced with `stopSelf()`.
2. **Accessibility vs. `UsageEvents` polling race**:
   - Even when `MizanAccessibilityService` was active, the 500 ms `pollRunnable` queried a lagging 10 s `UsageEvents` window that could still report `WellbeingOverlayActivity` (`packageName`) or the launcher, causing `checkForegroundApp` to flip back and forth and hide/show the pill or re-launch the full-screen overlay.
3. **`WellbeingOverlayActivity` forwarded by Accessibility + 60 s lock-in**:
   - `MizanAccessibilityService` forwarded `WellbeingOverlayActivity` (because its class name contains `"Activity"`), setting `lastAccessibilityPkg = packageName` and hiding the pill.
4. **Delayed `hide()` on `onDestroy()` and before full-screen overlays**:
   - `hideForegroundIndicatorOnly()` defaulted to a 450 ms delayed `Runnable`, leaking the overlay view on `onDestroy()` and allowing the pill to overlap `WellbeingOverlayActivity`.
5. **Right-edge `measure()` / `post { snap }` jump**:
   - Computing `x = screenW - measuredW` after `addView` caused a 1-frame horizontal jump when appearing, expanding, or rotating.
6. **Swallowed `addView` / `updateViewLayout` exceptions**:
   - References (`rootContainer`) were stored before `WindowManager.addView()` succeeded, leaving half-attached state if `addView` threw.
7. **Stuck full-screen state if user pressed system Home on `WellbeingOverlayActivity`**:
   - Relying only on `onDestroy()` risked leaving the monitor thinking the full-screen overlay was still visible when `onStop()` ran instead.

## State Machine & Single-Owner Architecture
- **Sole owner**: [FloatingPillController.kt](android/app/src/main/kotlin/com/calmdaily/calm_companion/FloatingPillController.kt), instantiated and destroyed exclusively by `WellbeingMonitorService` on `Looper.getMainLooper()`.
- **States (`PillOverlayState`)**: `HIDDEN`, `DOCKED_COLLAPSED`, `EXPANDED`, `BLOCKED_FULLSCREEN`.
- **View lifecycle**: `WindowManager.addView()` runs at most once per service lifetime. Hidden states set `View.GONE` + `0×0` + `FLAG_NOT_TOUCHABLE` (zero repeated `addView`/`removeView` flicker). Visible states strictly use `WRAP_CONTENT` + `FLAG_NOT_FOCUSABLE | FLAG_NOT_TOUCH_MODAL | FLAG_LAYOUT_NO_LIMITS`.
- **Zero-jump edge docking**: Left dock uses `Gravity.TOP | Gravity.LEFT` with `x = 0`; right dock uses `Gravity.TOP | Gravity.RIGHT` with `x = 0`. Persists `floating_pill_side_right` and `floating_pill_y`.
- **Hysteresis**: Non-immediate hides debounce by `600 ms` (cancelled immediately if the limited app stays foreground). Screen-off, explicit Relock/End, overlay launch, and `onDestroy()` transition immediately.
- **No A11y vs. UsageEvents fighting**: When `MizanAccessibilityService` is enabled in `Settings.Secure`, it is the sole foreground detector; `pollRunnable` ticks timers without querying `UsageEvents`.
- **Legacy service shim**: `FloatingSessionBubbleService.kt` owns zero views and stops immediately if ever invoked.
- **Debug logging**: Single tag `MizanPill` (`MizanPillLogger`), gated by `ENABLE_TEMP_DEBUG_LOGS` / `ApplicationInfo.FLAG_DEBUGGABLE`. Capture with:
  `adb logcat -s MizanPill`

## Remaining Risks (No Local Android SDK Compilation)
- Kotlin files were statically reviewed line-by-line (imports, nullability, main Looper thread safety, API 24–37 flags, no `BuildConfig` reference), **not compiled locally**. Compile in GitHub Actions / Android Studio to verify.
- Some OEMs (Samsung One UI Edge Panels) share the screen edge gesture zone; dragging the pill vertically away from the Edge Panel handle avoids gesture collision.
- Once confirmed stable on device, flip `MizanPillLogger.ENABLE_TEMP_DEBUG_LOGS = false`.
