# Mizan 360 — Notifications Audit (`NOTIFICATIONS_AUDIT.md`)

## Root Cause of the Empty Notification
- **Source**: `WellbeingMonitorService.buildNotification()` (`android/app/src/main/kotlin/com/calmdaily/calm_companion/WellbeingMonitorService.kt`, channel `mizan_wellbeing_bg_silent`, ID `9201`).
- **Cause**: The foreground service `NotificationCompat.Builder` set only `.setSmallIcon(...)`, `.setOngoing(true)`, `.setSilent(true)`, and `.setPriority(PRIORITY_MIN)` with **no `.setContentTitle(...)` and no `.setContentText(...)`**. On Android 12+, the OS still renders foreground-service notifications in the shade, resulting in a blank/empty notification row.
- **Fix**: Added localized non-empty title (`"Mizan 360"` / `"ميزان 360"`), localized body (`"App limits protection is active"` / `"حماية حدود التطبيقات نشطة"`), and tap intent opening `MainActivity`.

---

## Complete Notification Inventory (Dart & Kotlin)

| # | Source | Channel ID | Notif ID | Trigger | Title (AR / EN) | Body (AR / EN) | Actions | Status |
|---|---|---|---|---|---|---|---|---|
| 1 | `WellbeingMonitorService.kt` (`buildNotification`) | `mizan_wellbeing_bg_silent` | `9201` | Foreground service running while any limit rule is active | `ميزان 360` / `Mizan 360` | `حماية حدود التطبيقات نشطة` / `App limits protection is active` | Tap -> open app | **Fixed** (was empty!) |
| 2 | `WellbeingMonitorService.kt` (`showOneMinuteWarning`) | `mizan_wellbeing_warn` | `9204` | `useLimit` reaches <= 60s remaining | `تبقّت دقيقة واحدة` / `1 minute left` | `تبقّت دقيقة واحدة فقط لاستخدام «{app}» قبل بدء الحظر.` / `1 minute left for {app} before the block starts.` | None (auto-cancel) | **Localized AR/EN** |
| 3 | `WellbeingMonitorService.kt` (`postOngoingIndicatorNotification`) | `mizan_wellbeing_session` | `9202` | Active limited app in foreground when overlay permission is missing | `ميزان 360 · {app}` / `Mizan 360 · {app}` | `{mm:ss} · {primaryLabel}` (non-empty fallback) | `إنهاء الجلسة` / `End session` (mindfulPause only) | **Localized AR/EN** |
| 4 | `WellbeingMonitorService.kt` (`launchOverlay` FSI fallback) | `mizan_wellbeing_warn` | `9203` | Fallback only if `startActivity(WellbeingOverlayActivity)` throws | `وقفة تأمل: {app}` or `انتهى وقت {app}` / `Mindful pause: {app}` or `Time limit reached: {app}` | `unlockText` (non-empty fallback) | Full-screen intent | **Localized AR/EN** |
| 5 | `notification_service.dart` (`AndroidNotificationScheduler`) | `mizan_habit_reminders` | FNV-1a per habit/date | Scheduled standard habit reminder (daily/weekly/everyXDays/once/snooze) | `{emoji} حان وقت «{habit}»` / `{emoji} Time for "{habit}"` | Rotating encouraging prompt (AR / EN) | `تمّت ✓` / `Mark as done`, `ذكّرني بعد X دقيقة/دقائق` / `Remind in X min` | **Active** (dynamic snooze, no Skip) |
| 6 | ~~`notification_service.dart` fallback alarm~~ | ~~`mizan_habit_alarms_v3_sound_only`~~ | — | **REMOVED** (full-screen alarms run exclusively through native #7; channel deleted on startup) | — | — | — | **Removed** |
| 7 | `HabitAlarmService.kt` (`buildAlarmNotification`) | `mizan_habit_alarms_v3` | `9400 + (alarmId % 50)` | Native full-screen habit alarm (sound only, no vibration) | Habit reminder title (non-empty fallback) | Habit reminder body (non-empty fallback) | `تمّت ✓` / `Mark as done`, `ذكّرني بعد X دقيقة/دقائق` / `Remind in X min` | **Active** (dynamic snooze, sound-only) |
| 8 | ~~`FocusForegroundService.kt`~~ | ~~`mizan_focus_service`~~ | ~~`9101`~~ | **REMOVED** (focus state persisted without foreground notification; channel deleted on startup) | — | — | — | **Removed** |
| 9 | ~~`FocusLeaveAlarmReceiver.kt`~~ | ~~`mizan_focus_alerts`~~ | ~~`9103`~~ | **REMOVED** (strict-mode failure recorded silently without notification; channel deleted on startup) | — | — | — | **Removed** |
| 10 | `notification_service.dart` (`showTimerCompleteNotification` / `scheduleFocusEndNotification`) | `mizan_focus_notifications` | `9001` | Focus phase completed | `انتهت جلسة التركيز` or `انتهت الاستراحة` / `Focus session complete` or `Break complete` | `ميزان 360 • حان وقت الانتقال للفترة التالية` / `Mizan 360 • Ready for the next phase` | Tap -> open app | **Dedicated channel & Localized AR/EN** |
| 11 | `notification_service.dart` (`showStayInAppWarningNotification`) | `mizan_focus_notifications` | `9002` | User leaves app in strict focus mode (5s grace warning) | `تنبيه التركيز` / `Focus warning` | `ارجع للتطبيق خلال 5 ثوانٍ وإلا ستفشل الجلسة` / `Return to the app within 5 seconds or the session will fail` | Tap -> open app | **Dedicated channel & Localized AR/EN** |
