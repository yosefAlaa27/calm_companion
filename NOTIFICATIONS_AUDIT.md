# Mizan 360 — Notifications Audit (`NOTIFICATIONS_AUDIT.md`)

## Current Architecture (Minimal, Zero-Vibration, Zero Persistent Notifications)
- App blocking, website blocking, and Strict Block run exclusively through `MizanAccessibilityService.kt` — **no foreground service** and **no persistent notification**.
- Every remaining notification channel has **vibration disabled** (`enableVibration: false`) and the `VIBRATE` permission has been removed from `AndroidManifest.xml`.
- On app startup (`MainActivity` + `NotificationService.init()`) and device reboot (`BootCompletedReceiver`), all removed notification IDs (`9001, 9002, 9101, 9103, 9201, 9202, 9203, 9204`) are cancelled and all 11 removed/legacy channels are deleted via `deleteNotificationChannel`.

---

## Complete Notification Inventory (Dart & Kotlin)

| # | Source | Channel ID | Notif ID | Trigger | Title (AR / EN) | Body (AR / EN) | Actions | Status |
|---|---|---|---|---|---|---|---|---|
| 1 | ~~`WellbeingMonitorService.kt`~~ | ~~`mizan_wellbeing_bg_silent`~~ | ~~`9201`~~ | **REMOVED** (Foreground service retired; blocking runs via Accessibility-only) | — | — | — | **Removed** |
| 2 | ~~`WellbeingMonitorService.kt`~~ | ~~`mizan_wellbeing_warn`~~ | ~~`9204`~~ | **REMOVED** ("1 minute left" warning removed) | — | — | — | **Removed** |
| 3 | ~~`WellbeingMonitorService.kt`~~ | ~~`mizan_wellbeing_session`~~ | ~~`9202`~~ | **REMOVED** (Ongoing indicator notification removed) | — | — | — | **Removed** |
| 4 | ~~`WellbeingMonitorService.kt`~~ | ~~`mizan_wellbeing_warn`~~ | ~~`9203`~~ | **REMOVED** (FSI fallback notification removed) | — | — | — | **Removed** |
| 5 | `notification_service.dart` (`AndroidNotificationScheduler`) | `mizan_habit_reminders_v2` | FNV-1a per habit/date | Scheduled standard habit reminder (daily / weekly / everyXDays / once / snooze) | `حان وقت «{habit}»` / `Time for "{habit}"` | Rotating encouraging prompt (AR / EN) | `تمّت ✓` / `Mark as done`, `ذكّرني بعد X دقيقة/دقائق` / `Remind in X min` (dynamic snooze, no Skip) | **Active** (no vibration) |
| 6 | ~~`notification_service.dart` fallback alarm~~ | ~~`mizan_habit_alarms_v3_sound_only`~~ | — | **REMOVED** (Full-screen alarms run exclusively via native #7) | — | — | — | **Removed** |
| 7 | `HabitAlarmService.kt` (`buildAlarmNotification`) | `mizan_habit_alarms_v3` | `9400 + (alarmId % 50)` | Native full-screen habit alarm (sound only, no vibration, shown only while ringing) | Habit reminder title (non-empty fallback) | Habit reminder body (non-empty fallback) | `تمّت ✓` / `Mark as done`, `ذكّرني بعد X دقيقة/دقائق` / `Remind in X min` (dynamic snooze, no Skip) | **Active** (sound-only, no vibration) |
| 8 | ~~`FocusForegroundService.kt`~~ | ~~`mizan_focus_service`~~ | ~~`9101`~~ | **REMOVED** (Focus state persisted without foreground notification) | — | — | — | **Removed** |
| 9 | ~~`FocusLeaveAlarmReceiver.kt`~~ | ~~`mizan_focus_alerts`~~ | ~~`9103`~~ | **REMOVED** (Strict-mode leave failure recorded silently without notification) | — | — | — | **Removed** |
| 10 | ~~`notification_service.dart`~~ | ~~`mizan_focus_notifications`~~ | ~~`9001`~~ | **REMOVED** (Focus timer completion notification removed) | — | — | — | **Removed** |
| 11 | ~~`notification_service.dart`~~ | ~~`mizan_focus_notifications`~~ | ~~`9002`~~ | **REMOVED** (Strict-mode leave warning notification removed) | — | — | — | **Removed** |

### Deleted / Legacy Channels Cleaned Up on Startup & Boot
1. `mizan_wellbeing_monitor`
2. `mizan_wellbeing_bg_silent`
3. `mizan_wellbeing_warn`
4. `mizan_wellbeing_session`
5. `mizan_focus_service`
6. `mizan_focus_alerts`
7. `mizan_focus_notifications`
8. `mizan_habit_reminders` (migrated to `mizan_habit_reminders_v2` with vibration disabled)
9. `mizan_habit_alarms`
10. `mizan_habit_alarms_v2`
11. `mizan_habit_alarms_v3_sound_only`
