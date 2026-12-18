# Standalone Wake-Up Alarms — Architecture & Implementation Plan (`ALARM_PLAN.md`)

> **Status:** Stage 1 implemented & verified locally (`flutter analyze` 0 issues, `flutter test` +118 passed) — ready for on-device testing & Stage 2.
> **Self-contained reference:** Future sessions can implement one stage at a time by reading this document alone.
> **Build constraint:** Kotlin cannot be compiled locally on this machine (APK compilation runs in GitHub Actions via `.github/workflows/build-apk.yml`). Every Kotlin edit **must** be carefully re-read line-by-line for syntax, imports, API-level guards, and nullability before finishing a stage.

---

## 1. Full Product Specification

### 1.1 Goal & Non-Negotiable Rules
- Build standalone wake-up alarms inside **Mizan 360** with intentionally intense, hard-to-ignore sounds and wake-up missions (inspired by Alarmy, 100% original implementation — no copied audio, branding, or wording).
- **No vibration anywhere:** zero `Vibrator` calls, `enableVibration(false)` and `vibrationPattern = null` on all notification channels, no vibration feedback on wrong mission answers or wake-up checks.
- **Standalone entities:** alarms have their own model (`WakeAlarm`), stored per user (`u_<uid>_` / `guest_` namespace in `StorageService`), synced via `CloudSyncService` (`users/{uid}` snapshot) with safe migration/merge. Linking to a habit is optional.
- **Localization & RTL:** every Flutter and native Kotlin string localized in **AR + EN**, full RTL/LTR safety (native views set `layoutDirection` dynamically from app locale), and all dates, times, and countdowns formatted according to the app locale.
- **Multi-user isolation:**
  - Sign-out cancels all scheduled wake alarms, pending wake-up checks, and active ringing/preview sessions (matching `cancelAllHabitAlarms`).
  - Sign-in reschedules only the active user's enabled wake alarms.
  - `BootCompletedReceiver` validates every stored wake alarm against the active user's persisted `FlutterSharedPreferences` data before rescheduling.

### 1.2 Screens & UX Flow
1. **No new bottom navigation tab.** The **Focus** tab (`MainNavigationShell` index `1`) adds a two-segment switch at the top: **`Timer | Alarms`** (`المؤقت | المنبّهات`), with the last selected segment remembered per user. All existing Focus Timer behavior remains completely unchanged.
2. **Alarms List (Focus → Alarms):**
   - Live status header showing countdown to the soonest enabled alarm (e.g., `"Next alarm in 7h 20m"` / `"المنبّه القادم بعد ٧ س ٢٠ د"`).
   - One card per alarm displaying: large formatted time, label, repeat summary (e.g., `"Mon–Fri"`, `"Every day"`, `"Once"`, or short weekday list), mission icons, and an on/off `Switch`.
   - Dedicated Add Alarm button (plus empty state when no alarms exist).
   - Delete with Undo (`SnackBar` with `"Undo"` action that restores the alarm and reschedules it).
   - Compact reliability warning banner when exact-alarm, full-screen-intent, notification, or battery-unrestricted permission is missing, linking to the reliability & Samsung One UI guidance screen.
3. **Alarm Editor (full-screen), strictly in this section order:**
   1. **Time wheel** (scrollable hour/minute wheel picker; locale-aware 12h/24h formatting).
   2. **Repeat** — `Daily` toggle + seven equal-size weekday circles, reusing `RuleWeekdaySelector` from `lib/widgets/limit_rule_widgets.dart` (generalized to respect `storageService.loadStartOfWeek()` and optional empty selection for one-shot alarms).
   3. **Label** (short text field).
   4. **Sound** (category picker: Intense [default] / Gentle / Device alarm tone, plus live preview button using the native alarm player).
   5. **Volume** (slider 10%–100%, default `80%`, plus a short hearing-safety note).
   6. **Wake-up style** (`Gentle` / `Intense` / `Extra loud`, with configurable ramp duration for Gentle [default `30s`] and Extra loud [default `60s`]).
   7. **Missions** (Stage 2: 1–3 missions per alarm — Math, Typing, Shake; ordered list with per-mission config).
   8. **Wake-up check** (Stage 3: toggle + delay minutes [default `5`] + response timeout [default `60s`]).
   9. **Snooze** (on/off, duration in minutes, max snooze count).
   10. **Strict mode** (toggle: hides snooze and blocks stopping without finishing all missions).
   11. **Optional links** (Stage 3: Habit link with optional `"Wake up"` habit template; Morning protection — block Limits apps for `N` minutes using existing Wellbeing block logic).
   12. **`"Test alarm in 1 minute"` button** (schedules a 60-second one-shot test using the editor's current configuration).
   13. **Delete** button (visible when editing an existing alarm).
4. **Ring Screen (full-screen over lock screen):**
   - Large current time and alarm label.
   - Mission card with clear progress indicator (e.g., `"Problem 2/5"`, `"23/40 shakes"`, `"Phrase 1/1"`).
   - **No dismiss button** until all configured missions are completed (except Stage 1 simple dismiss, or after the mandatory Failsafe max ring time expires).
   - **Snooze button** shown **only** when `snoozeEnabled == true`, `snoozeCountUsed < snoozeMaxCount`, and `strictMode == false`.
5. **Today Screen "Next alarm" Card (Stage 3):**
   - Optional compact card on `HomeScreen` showing the next upcoming enabled wake-up alarm (time, label, countdown) that taps through to Focus → Alarms.

### 1.3 Sound System & Audio Generation
- **Purpose:** loud, piercing, hard-to-ignore wake-up tones so the user actually wakes up.
- **Categories per alarm:**
  - **A) Intense library (default category) — generated by our script:**
    1. `alarm_classic_beep`: four `80 ms` beeps at `2000 Hz` separated by `80 ms` silence, then `400 ms` silence.
    2. `alarm_escalating`: beep triplets at `1500 / 2000 / 2500 Hz`, each repetition slightly faster across the loop.
    3. `alarm_siren`: sine sweep `600 → 1400 Hz` and back every `1.2 s`, enriched with 2nd and 3rd harmonics.
    4. `alarm_buzzer`: harsh square wave at `220 Hz` plus strong odd harmonics (pushing primary speaker energy into `660–3500 Hz`), `0.5 s` on / `0.2 s` off.
    5. `alarm_bell`: mechanical alarm-clock bell via FM synthesis with metallic partials near `1200 / 1850 / 2600 Hz`, fast decay, struck rapidly and alternating.
    6. `alarm_rapid_pulse`: `3000 Hz` tone gated at `12 Hz`.
    7. `alarm_two_tone`: alternating `880 Hz` / `1175 Hz`, `0.3 s` each, with slight soft-clip distortion.
  - **B) Gentle library:**
    - `soft_chimes` (generated): ascending sine notes with exponential decay.
    - **Focus nature sounds reuse:** `assets/sounds/LICENSES.md` and `lib/services/sound/focus_ambient_player.dart` show the 5 Focus nature sounds (`rain`, `fire`, `forest`, `waves`, `wind`) are CC0 MP3s hosted on Firebase Storage and cached on demand under `<appSupportDir>/nature_sounds/{id}.mp3` (which maps to Android `context.filesDir/nature_sounds/{id}.mp3`). When chosen for an alarm, the editor calls `FocusAmbientPlayer.instance.ensureDownloaded(id)` so the MP3 is guaranteed cached on disk; native playback opens that cached file directly and falls back to `R.raw.soft_chimes` if the file is missing.
  - **C) Device alarm tones:**
    - Picked via Android `RingtoneManager.ACTION_RINGTONE_PICKER` (`RingtoneManager.TYPE_ALARM`) invoked through a `MethodChannel` on `MainActivity`.
    - Stores `content://` URI + cached display title. If the URI is missing or unreadable at ring/preview time, fall back to `RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)` and then `R.raw.alarm_classic_beep`.
- **Generator script (`tools/gen_alarm_sounds.dart`, run via `dart run tools/gen_alarm_sounds.dart`):**
  - Committed to the repo (zero external packages; uses only `dart:io`, `dart:math`, `dart:typed_data`; note `ffmpeg` is not installed locally, so optional `.ogg` conversion runs only if `ffmpeg` is found on `PATH`).
  - Format: **16-bit signed PCM mono WAV, `22050 Hz`**, seamless loops of **2–4 s** with **5 ms** cosine/linear fades at loop edges, normalized to **`-1 dBFS`** (peak ≈ `0.891`) with `tanh` soft clipping. Fundamentals kept within **800–4000 Hz** for phone speaker clarity (except `alarm_buzzer`'s `220 Hz` carrier whose odd harmonics dominate `660–3500 Hz`).
  - Output path: `android/app/src/main/res/raw/<lowercase_with_underscores>.wav`.
  - Size budget: `22050 Hz × 2 B = 44.1 KB/s`; 8 loops averaging `~3.0 s` ≈ **`~1.05 MB` total** (well below the ~2 MB cap even as uncompressed WAV).
  - Licensing: document our own original generation script and ownership/license in `assets/sounds/LICENSES.md`.
- **Native Playback & Preview:**
  - Played natively in Android via `MediaPlayer` (not Flutter), configured with `AudioAttributes.USAGE_ALARM` + `AudioAttributes.CONTENT_TYPE_SONIFICATION`, `isLooping = true`, transient exclusive audio focus (`AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE`), on `AudioManager.STREAM_ALARM`.
  - Editor preview calls the exact same native audio engine (`WakeAlarmAudioEngine`) over `MethodChannel` so preview matches real ringing identically.
- **Volume Model & Wake-Up Styles:**
  - Volume slider (`10%–100%`, default `80%`) sets `STREAM_ALARM` at ring/preview time and **restores the user's previous `STREAM_ALARM` volume** when stopped/dismissed (persisted in native `SharedPreferences` so recovery survives service restarts). Never exceeds `AudioManager.getStreamMaxVolume(STREAM_ALARM)`.
  - **`Gentle`:** ramps smoothly from `~10%` up to the chosen volume over a configurable duration (default `30 s`).
  - **`Intense`:** plays immediately at the chosen volume (constant).
  - **`Extra loud`:** starts at the chosen volume and ramps up to `100%` of device max `STREAM_ALARM` over a configurable duration (default `60 s`) while ringing.
  - Display a short hearing-safety note under the Volume / Wake-up style controls in the editor.

### 1.4 Wake-Up Missions (1 to 3 per alarm; all must be completed to stop)
1. **Math:**
   - Difficulty:
     - `Easy`: single- and two-digit addition/subtraction (non-negative results).
     - `Medium`: two-digit addition/subtraction and small multiplication (`2–12 × 2–12`).
     - `Hard`: mixed three-term expressions with multiplication + add/subtract (explicit operator order).
   - Count: `1–10` problems (default `3`).
   - Built-in custom numeric keypad (no IME pop-up issues over lock screen).
   - Wrong answer shows clear visual feedback (red highlight + shake animation + message, **no vibration**) and immediately generates a fresh problem.
2. **Typing:**
   - User types a target phrase exactly.
   - Built-in curated library of Arabic adhkar/quotes and English motivational quotes, plus user-defined custom phrases.
   - Comparison normalization:
     - **Arabic:** strip tashkeel/diacritics (`\u064B–\u065F`, `\u0670`, tatweel `\u0640`), normalize Alef variants (`أ إ آ ٱ` → `ا`), normalize Ya / Alef Maqsura (`ى` → `ي`), collapse and trim extra spaces.
     - **English:** case-insensitive, collapse and trim extra spaces.
   - **Disable paste and IME suggestions:** disable clipboard paste/context-menu actions (`onTextContextMenuItem`, `customSelectionActionModeCallback`, `isLongClickable = false`), disable autofill (`IMPORTANT_FOR_AUTOFILL_NO`), and set `TYPE_CLASS_TEXT | TYPE_TEXT_FLAG_NO_SUGGESTIONS | TYPE_TEXT_FLAG_MULTI_LINE` (deliberately avoiding `TYPE_TEXT_VARIATION_VISIBLE_PASSWORD` which breaks Arabic IMEs on Samsung/Gboard).
3. **Shake:**
   - Target count `10–100` shakes (default `30`), configurable sensitivity (`Low` / `Medium` / `High` acceleration thresholds above gravity + ~`200 ms` debounce).
   - Uses native `SensorManager` (`TYPE_ACCELEROMETER`) with a prominent live counter and progress bar/ring.
4. **Anti-Bypass Mission Persistence:**
   - Every mission step update is written immediately to native `SharedPreferences` (`active_ring_session_v1`).
   - Locking the screen, pressing Back (including Android 13+ `OnBackInvokedCallback`), swiping the app from Recents (`onTaskRemoved`), or process death cannot bypass missions: `WakeAlarmService` stays foregrounded (`START_STICKY` + watchdog re-check) and re-launches `WakeAlarmActivity` at the exact saved mission index/progress until all missions finish or failsafe triggers.

### 1.5 Wake-Up Check
- Optional per alarm.
- After all missions are completed and the alarm is dismissed, schedule an exact one-shot check alarm `X` minutes later (default `5`, configurable `1–30` min).
- When fired: display a high-priority full-screen / notification prompt **`"Are you awake?"`** (`"هل أنت مستيقظ؟"`) with a response countdown (default `60 s`, configurable `30–180 s`) and no vibration.
- If the user taps `"Yes, I'm awake"` in time: clear pending check and finish.
- If the timeout expires without confirmation: immediately re-trigger the full wake-up alarm ring and restart all missions from problem/step 1.

### 1.6 Snooze & Strict Mode
- **Snooze:** configurable `enabled` (bool), `durationMinutes` (e.g., `5 / 10 / 15`, default `5`), `maxCount` (e.g., `1–10`, default `3`). Tracks `snoozeCountUsed` across snooze cycles of the same alarm instance.
- **Strict mode:** when enabled, snooze is hidden/disallowed and there is no stop/dismiss action until all missions are completed (except the mandatory safety failsafe).

### 1.7 Optional Links (Per Alarm)
1. **Habit link:** choose an existing habit (or one-tap create from a `"Wake up"` / `"الاستيقاظ مبكراً"` habit template). When all missions are completed, mark that habit complete for today via native pending actions (`HabitAlarmManager.recordHabitDoneFromAlarm`) so the home widget updates immediately and Flutter syncs it on resume.
2. **Morning protection:** after alarm dismissal, block the apps configured in Limits for `N` minutes (default `30`, configurable `5–180` min) using the existing Wellbeing Strict Block mechanism (`WellbeingMonitorService.KEY_STRICT_END_MS` & `KEY_STRICT_TARGETS` enforced by `MizanAccessibilityService`), persisted natively so blocking begins immediately even if Flutter is killed.

### 1.8 Reliability (Mandatory)
- **Android 12–15 Exact Alarms:**
  - Keep `SCHEDULE_EXACT_ALARM` (already in `AndroidManifest.xml`). Do **not** declare `USE_EXACT_ALARM` because Google Play policy restricts it to dedicated clock/calendar apps and rejects non-clock apps that include it.
  - Check `AlarmManager.canScheduleExactAlarms()` at runtime on API 31+ (remember: Android 14+ denies it by default on fresh installs). Prompt the user via `Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM` when denied.
  - Use `AlarmManager.setAlarmClock(AlarmClockInfo, firePi)` when granted (wakes reliably from Doze and exempts the receiver from Android 14/15 background FGS start restrictions). Fall back gracefully to `setAndAllowWhileIdle()` if revoked, while surfacing a warning banner in the Alarms tab.
- **Foreground Service & Full-Screen Intent over Lock Screen:**
  - `WakeAlarmService` uses `foregroundServiceType="mediaPlayback"` (matching `HabitAlarmService`), posts an ongoing `CATEGORY_ALARM` / `PRIORITY_MAX` / `VISIBILITY_PUBLIC` notification with `setFullScreenIntent(fullScreenPi, true)` on channel `mizan_wake_alarms_v1` (`IMPORTANCE_HIGH`, `setBypassDnd(true)`, `enableVibration(false)`, `setSound(null, null)`).
  - Check `NotificationManager.canUseFullScreenIntent()` on Android 14+ (API 34+) and guide the user via `ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT` (already wired in `MainActivity.kt`).
- **Doze & Do Not Disturb:** `setAlarmClock()` bypasses Doze; `USAGE_ALARM` + `STREAM_ALARM` + `CATEGORY_ALARM` + `setBypassDnd(true)` passes DND "Alarms only".
- **Samsung One UI Battery Guidance Screen:** dedicated in-app reliability screen showing live status of Exact Alarms, Notifications, Full-Screen Intent, and Battery Optimization (`isIgnoringBatteryOptimizations`), with explicit Samsung One UI steps (`App info → Battery → Unrestricted` + `Never sleeping apps`) and deep-link buttons.
- **`"Test alarm in 1 minute"` button:** schedules a 60-second test alarm with the current editor configuration so users can lock their phone and verify audio, lock-screen UI, and missions end-to-end.
- **Failsafe:** configurable `maxRingMinutes` (default `10 min`, options `5 / 10 / 15 / 30 min`). Once wall-clock `now >= startedAtMs + maxRingMinutes * 60_000`, the ring screen unlocks a clear simple `"Dismiss (Failsafe)"` button so the phone can never be stuck ringing indefinitely.

---

## 2. Key Architecture Decisions (With Reasons)

### Decision 1: Ring Screen & Mission UI — Native Kotlin `WakeAlarmActivity` (Chosen) vs. Flutter Route
| Criterion | **Option A: Native Kotlin `WakeAlarmActivity` (CHOSEN)** | Option B: Flutter Route via `MainActivity` / `FlutterActivity` |
|---|---|---|
| **Works with app killed / cold boot** | Instant launch (<150 ms), zero Flutter engine boot delay, proven by `HabitAlarmActivity.kt`. | 1.5–3 s cold start with splash/blank frame while loud audio already plays. |
| **Lock-screen & IME reliability (Android 12–15)** | Direct `setShowWhenLocked` / `setTurnScreenOn`, reliable soft keyboard for Typing mission, no `MainActivity` `singleTop` stack conflict. | Known lock-screen focus, keyguard IME, and `PhoneFrame` / auth navigation race conditions. |
| **Anti-bypass persistence & sensors** | Direct native `SensorManager` (shake), `WakeAlarmService` binding, and `SharedPreferences` writes on every step. | Swiping Flutter task kills Dart isolate immediately; requires fragile channel synchronization. |
| **Testability & no local Kotlin compiler** | Requires extra discipline (small modular Kotlin files, strict manual audit, CI build verification). | Widget-testable locally via `flutter test`. |

- **Decision:** Use **Native Kotlin (`WakeAlarmActivity.kt` + `WakeAlarmService.kt`)** for the ring screen, missions, and wake-up check UI, following the exact proven architecture of `HabitAlarmActivity.kt` and `HabitAlarmService.kt`. Keep **100% of list/editor/sound-picker/mission-config/reliability/sync/Today UI in Flutter**.
- **Risk mitigation for no local Kotlin compiler:**
  1. Split native code into small, single-responsibility Kotlin files using only standard Android SDK APIs (`android.*`, `androidx.core.app.*`, `org.json.*`) — no XML inflation or Compose dependencies.
  2. Mirror pure algorithms (next-trigger math, math-problem generation, Arabic/English text normalization) in Dart unit tests so logic is proven locally before porting cleanly to Kotlin.
  3. Re-read every Kotlin file top-to-bottom for imports, nullability, `@Keep`, and `Build.VERSION.SDK_INT` guards before completing any stage.

### Decision 2: Audio Engine — Native `MediaPlayer` + Hybrid Stream/Gain Volume Ramp
- **Why `MediaPlayer` over `SoundPool` / `AudioTrack`:** `SoundPool` has a ~1 MB uncompressed buffer ceiling and cannot play `RingtoneManager` `content://` URIs or cached `.mp3` nature sounds; `AudioTrack` only accepts raw PCM. `MediaPlayer` plays `res/raw/*.wav`, local cached `.mp3` files (`filesDir/nature_sounds/*.mp3`), and `RingtoneManager` `content://` URIs uniformly with `AudioAttributes(USAGE_ALARM, CONTENT_TYPE_SONIFICATION)` and `isLooping = true`.
- **Smooth volume ramping without stair-stepping:** Android `STREAM_ALARM` often has only 7–15 discrete hardware volume steps. `WakeAlarmAudioEngine` sets `STREAM_ALARM` to the target hardware ceiling and smoothly modulates `MediaPlayer.setVolume(left, right)` on a `Handler` tick (`every 250 ms`) for `Gentle` (`0.10 → 1.0`) and `Extra loud` (stepping `STREAM_ALARM` upward from chosen index to `maxVol` while interpolating player gain).
- **No duplicate channel sound:** Channel `mizan_wake_alarms_v1` uses `setSound(null, null)` and `enableVibration(false)` so `WakeAlarmAudioEngine` is the single source of audio (unlike legacy `HabitAlarmService` which sets a channel sound too).
- **Previous volume restoration:** Before altering `STREAM_ALARM`, `WakeAlarmAudioEngine` records `saved_prev_alarm_vol` in `mizan_native_wake_alarms` (only if not already saved for the active session), and restores it on stop/dismiss/destroy.

### Decision 3: Dedicated Native Channel & Disjoint IDs (Zero Interference With Habit Alarms)
- Keep `HabitAlarmManager` / `HabitAlarmService` untouched (except sharing `HabitAlarmManager.recordHabitDoneFromAlarm` for Habit links in Stage 3).
- Introduce a dedicated `MethodChannel("com.calmdaily.mizan/wake_alarms")` (or cleanly namespaced methods on `MainActivity`) and dedicated native store `mizan_native_wake_alarms`.
- **Disjoint IDs:**
  - Habit alarms: `AlarmManager` request codes `30_000..69_999`, notification IDs `9400..9449`, channel `mizan_habit_alarms_v3`.
  - Wake alarms: `AlarmManager` request codes `80_000..119_999` (base alarm, `+10_000` snooze, `+20_000` wake-up check, `+30_000` test), notification IDs `9500..9549`, channels `mizan_wake_alarms_v1` and `mizan_wakeup_check_v1`.

### Decision 4: Focus Tab Host (`FocusHubScreen`) & Reusing `RuleWeekdaySelector`
- Replace `FocusTimerScreen` in `MainNavigationShell` index `1` with `FocusHubScreen` hosting a segmented toggle (`Timer | Alarms`) and keeping `FocusTimerScreen` mounted inside an `IndexedStack` so active Pomodoro/Focus timers are never interrupted when switching to Alarms.
- Extend `RuleWeekdaySelector` in `lib/widgets/limit_rule_widgets.dart` with optional parameters (`startOfWeek` defaulting to `DateTime.monday`, `allowEmpty` defaulting to `false`, `showCardWrapper` defaulting to `true`) so existing Limits callers behave identically while the Alarm Editor gets week-start-aware circles + Daily toggle.

### Decision 5: Sound Generator Language (`tools/gen_alarm_sounds.dart`)
- Use pure Dart (`dart run tools/gen_alarm_sounds.dart`) so any contributor with Flutter installed can regenerate all 8 WAV assets deterministically without Python environment differences, while optionally invoking `ffmpeg` if detected on `PATH`.

---

## 3. Canonical Data Model (`WakeAlarm`)

Stored in `StorageService` under `${prefix}mizan_wake_alarms_v1` (JSON list), mirrored to Firestore `users/{uid}` under key `wakeAlarms` in `CloudSyncService`, and synced per enabled alarm to native `mizan_native_wake_alarms`.

```json
{
  "schemaVersion": 1,
  "id": "uuid-or-timestamp-id",
  "hour": 6,
  "minute": 30,
  "weekdays": [1, 2, 3, 4, 5],
  "enabled": true,
  "label": "Fajr / Morning",
  "soundType": "intense",
  "soundId": "alarm_classic_beep",
  "soundTitle": "Classic Beep",
  "soundUri": null,
  "volumePercent": 80,
  "wakeStyle": "intense",
  "gentleRampSeconds": 30,
  "extraLoudRampSeconds": 60,
  "snoozeEnabled": true,
  "snoozeDurationMinutes": 5,
  "snoozeMaxCount": 3,
  "strictMode": false,
  "maxRingMinutes": 10,
  "missions": [
    { "type": "math", "difficulty": "medium", "count": 3 },
    { "type": "typing", "phraseSource": "preset_ar", "customPhrases": [], "count": 1 },
    { "type": "shake", "targetCount": 30, "sensitivity": "medium" }
  ],
  "wakeUpCheckEnabled": false,
  "wakeUpCheckDelayMinutes": 5,
  "wakeUpCheckTimeoutSeconds": 60,
  "linkedHabitId": null,
  "morningProtectionEnabled": false,
  "morningProtectionMinutes": 30,
  "createdAtMs": 1734500000000,
  "updatedAtMs": 1734500000000
}
```

- **Field notes:**
  - `weekdays`: ISO weekdays `1=Mon .. 7=Sun`. Empty list `[]` = one-shot alarm (auto-disables after triggering unless edited); `[1,2,3,4,5,6,7]` = Daily.
  - `soundType`: `"intense" | "gentle" | "nature" | "device"`.
  - `wakeStyle`: `"gentle" | "intense" | "extraLoud"`.
  - `missions`: empty `[]` in Stage 1; `1..3` `AlarmMission` items in Stage 2+.
  - **Safe migration:** `WakeAlarm.fromJson` applies defaults for every field missing in older snapshots (`schemaVersion`, `missions`, `wakeUpCheck*`, `linkedHabitId`, `morningProtection*`, `maxRingMinutes`) so Stage 1 data upgrades cleanly into Stages 2 and 3.
  - **Cloud Sync merge (`_mergeRemoteWithLocal`):** merge `wakeAlarms` by `id` preferring the newer `updatedAtMs` (or remote-first with local guest preservation on first migration, matching Habits).

---

## 4. Staged Implementation Checklist

### Stage 1 — Core Alarms, Audio Library, Native Player & Reliability Foundation
**Goal:** End-to-end working standalone wake-up alarms with list, full editor, all 8 generated sounds + Focus nature reuse + device ringtone picker, native `STREAM_ALARM` player & preview with volume styles, full-screen lock-screen ring with simple dismiss/snooze, reliability checks, Samsung One UI guide, `"Test alarm in 1 minute"`, cloud sync, and sign-out/boot isolation.

#### Checklist
- [x] **1.1 Audio generator & raw assets**
  - Create `tools/gen_alarm_sounds.dart` and run `dart run tools/gen_alarm_sounds.dart` to generate all 8 `16-bit mono 22050 Hz WAV` files (`alarm_classic_beep`, `alarm_escalating`, `alarm_siren`, `alarm_buzzer`, `alarm_bell`, `alarm_rapid_pulse`, `alarm_two_tone`, `soft_chimes`) in `android/app/src/main/res/raw/`. Verify total size `< 2 MB` (~`0.96 MB`) and seamless 5 ms edge fades.
  - Document generation & ownership license in `assets/sounds/LICENSES.md`.
- [x] **1.2 Data model, storage, sync & scheduling helpers (Flutter)**
  - Create `lib/models/wake_alarm.dart` (`WakeAlarm`, `WakeSoundType`, `WakeUpStyle`, `AlarmSoundCatalog`, `computeNextAlarmTrigger`, days-summary formatter).
  - Add per-user `loadWakeAlarms` / `saveWakeAlarm` / `saveAllWakeAlarms` / `deleteWakeAlarm` + remembered Focus sub-tab (`mizan_focus_subtab_v1`) + guest migration (`migrateGuestDataToUser` & `hasGuestData`) in `lib/services/storage_service.dart`.
  - Create `lib/services/wake_alarm_service.dart` (MethodChannel wrapper for schedule/cancel/reschedule/cancelAll/testInOneMinute/preview/stopPreview/pickDeviceRingtone/exactAlarmPermission/deviceManufacturer, with safe web/test no-op fallback).
  - Wire `wakeAlarms` into `CloudSyncService` (`buildLocalSnapshot`, `applySnapshotToLocal`, `_mergeRemoteWithLocal`, `syncOnSignIn` reschedule, `handleSignOut` cancelAll + reschedule guest).
- [x] **1.3 Native Android alarm pipeline (Kotlin)**
  - Create `WakeAlarmAudioEngine.kt`: `MediaPlayer` (`USAGE_ALARM`, `CONTENT_TYPE_SONIFICATION`, `STREAM_ALARM`), audio focus, `res/raw` + `filesDir/nature_sounds/*.mp3` + `content://` URI with fallback chain, save/restore `STREAM_ALARM` volume, `Gentle` / `Intense` / `Extra loud` smooth ramp timer, shared by both `WakeAlarmService` and editor preview.
  - Create `WakeAlarmManager.kt`: `AlarmManager.setAlarmClock` with runtime `canScheduleExactAlarms()` check + `setAndAllowWhileIdle` fallback, one-shot/repeating next-trigger calculation, snooze scheduling, test-in-60s scheduling, `cancelAllWakeAlarms`, `rescheduleAll` validating against `FlutterSharedPreferences` `flutter.${prefix}mizan_wake_alarms_v1`.
  - Create `WakeAlarmReceiver.kt`: wake lock + reschedule repeating alarm + start foreground `WakeAlarmService`.
  - Create `WakeAlarmService.kt`: FGS (`mediaPlayback`), channel `mizan_wake_alarms_v1` (`IMPORTANCE_HIGH`, `setBypassDnd(true)`, `enableVibration(false)`, `setSound(null, null)`), full-screen intent notification (`CATEGORY_ALARM`), launch `WakeAlarmActivity`, handle `ACTION_DISMISS` / `ACTION_SNOOZE`, disable one-shot alarm flag after firing.
  - Create `WakeAlarmActivity.kt`: lock-screen flags (`setShowWhenLocked`, `setTurnScreenOn`, `FLAG_KEEP_SCREEN_ON`), locale-aware RTL/LTR layout, large time + label, simple Dismiss button (Stage 1), conditional Snooze button (`snoozeEnabled && snoozeCountUsed < snoozeMaxCount && !strictMode`), block back press.
  - Update `BootCompletedReceiver.kt` (call `WakeAlarmManager.rescheduleAll(context)`), `MainActivity.kt` (register `com.calmdaily.mizan/wake_alarms` channel + `RingtoneManager` `ACTION_RINGTONE_PICKER` activity result + `canScheduleExactAlarms` / `requestExactAlarmPermission` / `isSamsungDevice`), and `AndroidManifest.xml` (declare `WakeAlarmReceiver`, `WakeAlarmService`, `WakeAlarmActivity`).
  - **Audit every Kotlin file line-by-line** for syntax, imports, nullability, `@Keep`, and SDK version guards.
- [x] **1.4 Flutter UI: Focus Hub, Alarms List, Editor & Reliability Screen**
  - Generalize `RuleWeekdaySelector` in `lib/widgets/limit_rule_widgets.dart` to accept `startOfWeek`, `allowEmpty`, and `showCardWrapper` (backward-compatible).
  - Create `lib/screens/focus_hub_screen.dart` with top two-segment switch `"Timer | Alarms"` and swap it into `MainNavigationShell` index `1` (`FocusTimerScreen` timer behavior untouched).
  - Create `lib/screens/alarms_list_screen.dart`: `"Next alarm in …"` countdown line, alarm cards (large time, label, days summary, mission icons placeholder, on/off switch), Add button, empty state, delete with Undo `SnackBar`, reliability banner.
  - Create `lib/screens/alarm_editor_screen.dart` in exact spec order: time wheel → Repeat (Daily toggle + `RuleWeekdaySelector` respecting `startOfWeek`) → label → sound picker (Intense / Gentle + Focus nature download-on-select / Device ringtone + native preview button) → volume slider (default 80%) + hearing-safety note → wake-up style (Gentle / Intense / Extra loud + ramp seconds) → [Missions placeholder/section ready for Stage 2] → [Wake-up check placeholder ready for Stage 3] → snooze (on/off, duration, max count) → strict mode → [Optional links ready for Stage 3] → `"Test alarm in 1 minute"` → Delete.
  - Create `lib/screens/alarm_reliability_screen.dart`: live checks for Exact Alarm, Notifications, Full-Screen Intent, Battery Optimization + step-by-step Samsung One UI `"Unrestricted"` & `"Never sleeping apps"` guide.
  - Add all Stage 1 AR + EN strings to `lib/l10n/app_localizations.dart`.

#### Files to Change (Stage 1)
- **Create:**
  - `tools/gen_alarm_sounds.dart`
  - `android/app/src/main/res/raw/alarm_{classic_beep,escalating,siren,buzzer,bell,rapid_pulse,two_tone}.wav` & `soft_chimes.wav`
  - `lib/models/wake_alarm.dart`
  - `lib/services/wake_alarm_service.dart`
  - `lib/screens/focus_hub_screen.dart`
  - `lib/screens/alarms_list_screen.dart`
  - `lib/screens/alarm_editor_screen.dart`
  - `lib/screens/alarm_reliability_screen.dart`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmAudioEngine.kt`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmManager.kt`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmReceiver.kt`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmService.kt`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmActivity.kt`
  - `test/wake_alarm_model_test.dart`, `test/alarms_list_editor_test.dart`
- **Modify:**
  - `assets/sounds/LICENSES.md`
  - `lib/services/storage_service.dart`, `lib/services/cloud_sync_service.dart`
  - `lib/widgets/limit_rule_widgets.dart`
  - `lib/screens/focus_timer_screen.dart` (optional `embedded` flag so AppBar cleanly integrates with `FocusHubScreen`)
  - `lib/screens/main_navigation_shell.dart`
  - `lib/l10n/app_localizations.dart`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/MainActivity.kt`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/BootCompletedReceiver.kt`
  - `android/app/src/main/AndroidManifest.xml`

#### Data Model (Stage 1)
- Full `WakeAlarm` schema v1 (scheduling, sound, volume/style, snooze, strictMode, `maxRingMinutes`; `missions`, `wakeUpCheck*`, `linkedHabitId`, `morningProtection*` defined with safe defaults so later stages require zero schema migrations).

#### Risks & Mitigations (Stage 1)
- **Kotlin syntax/nullability errors caught only in CI:** Keep each Kotlin file focused (<250 lines), use explicit null checks (`?:`), guard every API 26/27/29/31/33/34 call with `Build.VERSION.SDK_INT`, and re-read completely before handoff.
- **Volume stuck at 100% if editor closed mid-preview or service crashes:** Stop preview in editor `dispose()` + `WidgetsBindingObserver.paused`, persist `saved_prev_alarm_vol` in native prefs, and restore it on every `stop()` / `onDestroy()`.
- **MediaPlayer gap or silence on missing nature cache / deleted device ringtone:** Implement 3-tier fallback (`selected source → system default TYPE_ALARM → R.raw.alarm_classic_beep`).
- **Breaking existing Focus Timer or Limits weekday picker:** Keep `RuleWeekdaySelector` default parameters unchanged and verify existing Focus + Limits tests still pass.

#### Local Tests (Stage 1)
- `flutter analyze` (0 issues).
- Unit tests (`test/wake_alarm_model_test.dart`): JSON round-trip & missing-field migration, next-trigger computation (daily, Mon–Fri, Sunday wrap, one-shot today vs tomorrow, DST boundary), repeat summary formatting in AR & EN respecting `startOfWeek`, countdown formatting, cloud sync export/import/merge, sign-out cancellation invocation.
- Widget tests (`test/alarms_list_editor_test.dart`): Focus `Timer | Alarms` switch persistence, Alarms empty state, add/toggle/delete+undo, editor section order, weekday circle week-start ordering, hearing-safety note visible.

#### Phone Tests (Stage 1 — User Checklist on Physical Android Device)
1. Switch Focus → Alarms, verify Timer is unchanged and sub-tab choice is remembered after restarting app.
2. Preview every Intense sound, `soft_chimes`, a cached Focus nature sound, and a picked Device alarm tone — verify volume matches slider and restores your phone's alarm volume afterwards.
3. Tap `"Test alarm in 1 minute"`, **lock the screen** (and test once with app swiped from Recents): confirm full-screen alarm wakes the screen over the lock screen, plays loudly with **zero vibration**, and respects Gentle / Intense / Extra loud volume ramp.
4. Test DND set to "Alarms only": alarm still rings audibly.
5. Test Snooze vs Strict Mode (snooze hidden when strict mode is ON).
6. Sign out and verify scheduled test/real alarms do **not** ring; sign back in and verify they reschedule.
7. Reboot phone with an enabled alarm set 3 minutes ahead; verify `BootCompletedReceiver` reschedules and fires it.

#### Size Estimate (Stage 1)
- **Large (L)** — ~2–3 focused implementation sessions (1: audio script + Flutter model/sync/UI; 2: native Kotlin engine/scheduler/service/activity + CI audit).

---

### Stage 2 — Wake-Up Missions, Persistence & Failsafe
**Goal:** Add Math, Typing, and Shake missions (1–3 per alarm) in both the Flutter editor and native Kotlin `WakeAlarmActivity`, with rock-solid anti-bypass progress persistence and the configurable Failsafe timeout.

#### Checklist
- [ ] **2.1 Mission Models & Pure Logic (Flutter + Kotlin mirror)**
  - Add `AlarmMission` sealed/typed model (`MathMissionConfig`, `TypingMissionConfig`, `ShakeMissionConfig`) + curated default Arabic adhkar/quotes & English quote pools in `lib/models/alarm_mission.dart`.
  - Add pure Dart reference utilities (`lib/services/alarm_mission_logic.dart`) for Math generator (Easy/Medium/Hard), Arabic/English text normalizer, and shake threshold mapping — unit-tested locally before mirroring in Kotlin.
- [ ] **2.2 Editor Mission Picker & Config UI (Flutter)**
  - Build mission section in `AlarmEditorScreen`: add/reorder/remove 1–3 missions, configure Math (difficulty + count `1–10`), Typing (preset AR / preset EN / custom phrases manager + count), Shake (count `10–100` + sensitivity `Low/Medium/High`), plus Failsafe `maxRingMinutes` selector (default `10 min`, options `5 / 10 / 15 / 30`).
  - Show mission icons on alarm cards in `AlarmsListScreen`.
- [ ] **2.3 Native Mission Engines & Persistence (Kotlin)**
  - Create `WakeAlarmMissionEngine.kt`:
    - `MathEngine`: Easy/Medium/Hard expression generator + answer checker.
    - `TextNormalizer`: Arabic tashkeel/tatweel strip, Alef (`أ إ آ ٱ` → `ا`), Ya (`ى` → `ي`), whitespace collapse; English lowercase + whitespace collapse.
    - `TypingPresets`: embedded AR adhkar/quotes & EN quotes (matching Dart pool) + custom user phrases passed via alarm JSON.
  - Create `WakeAlarmSessionStore.kt`: persists `active_ring_session_v1` (`alarmId`, `instanceId`, `startedAtMs`, `failsafeDeadlineMs`, `snoozeCountUsed`, `missionIndex`, `stepDone`, `currentPromptJson`, `missionsJson`, `userPrefix`) in `mizan_native_wake_alarms`.
  - Upgrade `WakeAlarmService.kt`:
    - Return `START_STICKY` while `active_ring_session_v1` is active; restore audio + session on service restart.
    - Override `onTaskRemoved()` to re-launch `WakeAlarmActivity` if session is still incomplete.
    - Schedule wall-clock failsafe tick/check (`failsafeDeadlineMs`) so ring screen unlocks simple dismiss at `maxRingMinutes`.
  - Upgrade `WakeAlarmActivity.kt`:
    - Hide Dismiss button while missions remain and `now < failsafeDeadlineMs`.
    - Render mission card with header (`"Mission 1/2"` & `"Problem 2/5"` / `"14/30"`).
    - **Math UI:** expression card + custom 0–9/Clear/Submit keypad; wrong answer shows red error banner & generates a new problem (no vibration).
    - **Typing UI:** target phrase card + `EditText` with `TYPE_CLASS_TEXT | TYPE_TEXT_FLAG_NO_SUGGESTIONS | TYPE_TEXT_FLAG_MULTI_LINE`, `IMPORTANT_FOR_AUTOFILL_NO`, paste/long-press/action-mode blocked; live mismatch feedback on submit.
    - **Shake UI:** `SensorManager` (`TYPE_ACCELEROMETER`) with sensitivity threshold + `200 ms` debounce, large circular counter & progress bar, auto-advances on completion.
    - **Failsafe banner + simple Dismiss button:** appears automatically once `now >= failsafeDeadlineMs`.
    - Register Android 13+ `OnBackInvokedCallback` (plus legacy `onBackPressed`) to prevent back-button dismissal.
  - **Audit every Kotlin file line-by-line** before completing stage.

#### Files to Change (Stage 2)
- **Create:**
  - `lib/models/alarm_mission.dart`
  - `lib/services/alarm_mission_logic.dart`
  - `lib/widgets/alarm_mission_editor_sheet.dart`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmMissionEngine.kt`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmSessionStore.kt`
  - `test/alarm_mission_logic_test.dart`, `test/alarm_mission_editor_test.dart`
- **Modify:**
  - `lib/models/wake_alarm.dart`
  - `lib/screens/alarm_editor_screen.dart`, `lib/screens/alarms_list_screen.dart`
  - `lib/l10n/app_localizations.dart`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmManager.kt`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmService.kt`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmActivity.kt`

#### Data Model (Stage 2)
- Populates `missions: List<AlarmMission>` (1–3 items) and `maxRingMinutes: int` (default `10`).
- Adds native `active_ring_session_v1` JSON in `mizan_native_wake_alarms` (cleared on clean dismiss, snooze, failsafe dismiss, or sign-out).

#### Risks & Mitigations (Stage 2)
- **Arabic keyboard broken by `VISIBLE_PASSWORD`:** Never use `TYPE_TEXT_VARIATION_VISIBLE_PASSWORD`; use `TYPE_TEXT_FLAG_NO_SUGGESTIONS` + clipboard paste interception (`onTextContextMenuItem` returning `true` for `android.R.id.paste` / `pasteAsPlainText`).
- **Shake false positives or overly hard threshold on different phones:** Subtract gravity (`9.81 m/s²`), use `200 ms` peak debounce, and expose `Low / Medium / High` sensitivity tested on device.
- **Stuck phone if sensor fails or mission is too hard:** Configurable Failsafe (`maxRingMinutes`, default `10`) guarantees simple dismiss unlocks automatically; if device has no accelerometer, auto-skip Shake mission with a notice or fall back to Math.
- **Process kill / Recents swipe:** `START_STICKY` + `onTaskRemoved` + persisted `active_ring_session_v1` ensures audio and exact mission progress resume.

#### Local Tests (Stage 2)
- `test/alarm_mission_logic_test.dart`:
  - Math generation bounds & non-negative Easy results, Medium multiplication, Hard 3-term operator precedence.
  - Arabic normalization: tashkeel, tatweel, `أ/إ/آ/ٱ → ا`, `ى → ي`, extra spaces, mixed punctuation.
  - English normalization: case-insensitivity and whitespace collapse.
  - Serialization of 1–3 mixed missions + backward compatibility with Stage 1 empty `missions`.
- `test/alarm_mission_editor_test.dart`: adding/removing/reordering 1–3 missions, custom typing phrase entry, failsafe duration picker.

#### Phone Tests (Stage 2 — User Checklist on Physical Android Device)
1. Configure 3-mission alarm (Math Medium 3 + Typing AR + Shake 20) and run `"Test alarm in 1 minute"` on locked phone.
2. Math: enter wrong answer → verify clear feedback (no vibration) and new problem; complete all 3 problems.
3. Typing (AR & EN): verify Arabic keyboard works, autocomplete/suggestions are suppressed, long-press paste is blocked, and typing without tashkeel or with `ا` instead of `أ` succeeds.
4. Shake: verify counter increments smoothly and finishes mission.
5. **Anti-bypass test:** mid-mission (e.g. Problem 2/3), press Home, swipe app from Recents, and lock/unlock screen → confirm alarm keeps ringing and resumes at Problem 2/3.
6. **Failsafe test:** set failsafe to shortest option (or 1 min in test mode) and leave ringing → verify simple Dismiss button unlocks cleanly after timeout.

#### Size Estimate (Stage 2)
- **Large (L)** — ~2 implementation sessions (1: Dart mission models/tests/editor UI; 2: Kotlin mission engine/session store/ring UI + audit).

---

### Stage 3 — Wake-Up Check, Habit Link, Morning Protection & Today Card
**Goal:** Complete the post-dismissal ecosystem: `"Are you awake?"` wake-up check, optional Habit completion link (with `"Wake up"` template), optional Morning Protection app block via Limits/Wellbeing, and optional compact `"Next alarm"` card on the Today screen.

#### Checklist
- [ ] **3.1 Wake-Up Check (Flutter config + Native scheduler/prompt)**
  - Wire Wake-up check section in `AlarmEditorScreen` (enable toggle, delay minutes default `5`, response timeout default `60 s`).
  - Native `WakeAlarmManager.scheduleWakeUpCheck(...)` (disjoint request code offset `+20_000`, persists `pending_wakeup_check_v1` with user prefix so `BootCompletedReceiver` restores it and sign-out cancels it).
  - Native `WakeAlarmService` / `WakeAlarmActivity` wake-up check mode: channel `mizan_wakeup_check_v1` (`IMPORTANCE_HIGH`, `enableVibration(false)`), full-screen prompt `"Are you awake?"` (`"هل أنت مستيقظ؟"`) with visible countdown timer (`60 s`) and `"Yes, I'm awake"` button. If countdown hits `0` (or timeout alarm fires because prompt was ignored), immediately restart the full wake-up alarm + missions from step 0.
- [ ] **3.2 Habit Link + `"Wake up"` Habit Template**
  - Add Habit link picker in `AlarmEditorScreen`: None, any existing habit, or one-tap `"Create 'Wake up' habit"` template (AR `"الاستيقاظ مبكراً"` / EN `"Wake up"`, icon `alarm`, morning period, daily).
  - When `WakeAlarmService` finishes all missions cleanly (not failsafe? Or on any completion — see Open Questions), call `HabitAlarmManager.recordHabitDoneFromAlarm(context, linkedHabitId, dateKey)` so the home widget updates immediately and `MainNavigationShell` applies it via `storageService.applyPendingAlarmActions()` on resume.
- [ ] **3.3 Morning Protection (Limits App Block)**
  - Add Morning Protection section in `AlarmEditorScreen`: toggle + duration (`5–180` min, default `30 min`), showing count of currently configured Limits apps (with quick shortcut to Wellbeing/Limits if none configured yet).
  - Sync the user's eligible Limits/Focus-Lock target package list into native prefs whenever Wellbeing rules change (or when saving an alarm), and on clean alarm dismissal in `WakeAlarmService`, write `WellbeingMonitorService.KEY_STRICT_END_MS` (`max(existingEndMs, now + N min)`) and merge targets into `WellbeingMonitorService.KEY_STRICT_TARGETS` + record a pending flag so Flutter `WellbeingService` reflects the active `StrictBlockSession` on resume.
- [ ] **3.4 Optional `"Next alarm"` Card on Today Screen**
  - Add compact `"Next alarm"` card on `HomeScreen` (only shown when at least one wake alarm is enabled, plus a toggle in Settings/Alarms if the user wants to hide it), showing next time, label, and live relative countdown; tapping switches to Focus → Alarms.
- [ ] **Audit every Kotlin file line-by-line** before completing stage.

#### Files to Change (Stage 3)
- **Create:**
  - `lib/widgets/today_next_alarm_card.dart`
  - `test/wake_alarm_links_and_today_test.dart`
- **Modify:**
  - `lib/screens/alarm_editor_screen.dart`
  - `lib/screens/home_screen.dart`, `lib/screens/main_navigation_shell.dart` (allow jumping directly to Focus → Alarms sub-tab, consume pending morning-protection sync on resume)
  - `lib/services/wellbeing_service.dart` (expose helper to fetch current Limits/Focus-Lock app targets & sync pending native morning-protection session)
  - `lib/l10n/app_localizations.dart`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmManager.kt`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmReceiver.kt`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmService.kt`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/WakeAlarmActivity.kt`
  - `android/app/src/main/kotlin/com/calmdaily/calm_companion/BootCompletedReceiver.kt`

#### Data Model (Stage 3)
- Activates `wakeUpCheckEnabled`, `wakeUpCheckDelayMinutes`, `wakeUpCheckTimeoutSeconds`, `linkedHabitId`, `morningProtectionEnabled`, `morningProtectionMinutes` (already present in schema v1).
- Adds native `pending_wakeup_check_v1` and `pending_morning_protection_v1` keys in `mizan_native_wake_alarms`.

#### Risks & Mitigations (Stage 3)
- **Wake-up check missed while screen off if activity isn't shown:** Back the `60 s` response deadline with a second exact `AlarmManager` escalation alarm so even if the user never taps the notification, the alarm reliably re-rings after `60 s`.
- **Morning protection overwriting a longer active Strict Block:** Always take `max(existingStrictEndMs, newEndMs)` and union target package lists instead of replacing.
- **Deleted linked habit:** If `linkedHabitId` no longer exists in `loadHabits()`, gracefully clear/show `"None"` in editor and no-op safely on dismissal.

#### Local Tests (Stage 3)
- `test/wake_alarm_links_and_today_test.dart`: `"Wake up"` habit template creation, linked habit removal safety, Morning Protection target resolution & non-shrinking end-timestamp merge, Today `"Next alarm"` card visibility/hiding/tap navigation, wake-up check config serialization.

#### Phone Tests (Stage 3 — User Checklist on Physical Android Device)
1. Enable Wake-up check (`1 min` delay for testing, `30 s` timeout): dismiss alarm → wait 1 min → verify `"Are you awake?"` prompt appears with no vibration; test both confirming in time AND letting timer expire (verify full alarm + missions restart).
2. Link a habit (and test creating the `"Wake up"` template): dismiss alarm with app killed → reopen app (and check Home widget) → confirm habit is marked done for today.
3. Enable Morning protection (`5 min`) with Instagram/YouTube in Limits: dismiss alarm with app killed → try opening blocked app → confirm Mizan block overlay activates immediately for 5 minutes.
4. Check Today screen `"Next alarm"` card in AR (RTL) and EN (LTR), tap it → lands on Focus → Alarms.

#### Size Estimate (Stage 3)
- **Medium–Large (M–L)** — ~1.5–2 implementation sessions.

---

### Stage 4 — Polish, Edge Cases & Full Verification
**Goal:** Harden edge cases, accessibility, RTL/locale formatting, theme harmony across all 16 Mizan palettes (light + dark), battery/Doze edge cases, and comprehensive automated + manual regression checks.

#### Checklist
- [ ] **4.1 Visual & Accessibility Polish**
  - Verify all new screens (`FocusHubScreen`, `AlarmsListScreen`, `AlarmEditorScreen`, `AlarmReliabilityScreen`, `TodayNextAlarmCard`) in Light + Dark mode and both AR (RTL) and EN (LTR) with large text scale (`1.3x`).
  - Ensure all buttons/switches have semantic labels, ≥48dp tap targets, and clean keyboard dismissal in editor.
  - Ensure `WakeAlarmActivity` looks crisp on narrow and tall screens, handles display cutouts/status bar insets, and never clips the numeric keypad or Arabic typing text.
- [ ] **4.2 Edge-Case Hardening**
  - Overlapping alarms (two alarms at same minute or second fires while first is ringing): queue or take over cleanly without corrupting `saved_prev_alarm_vol`.
  - Timezone change / manual clock change / DST spring-forward & fall-back (`ACTION_TIME_CHANGED`, `ACTION_TIMEZONE_CHANGED` already in `BootCompletedReceiver`).
  - Multi-account switching (User A → Sign out → User B → Sign in → Reboot): zero leaked alarms, zero leaked wake-up checks.
  - Web / non-Android builds: Alarms UI degrades gracefully (shows note that native lock-screen alarms require Android) and never throws `MissingPluginException`.
- [ ] **4.3 Comprehensive Test Suite & Docs**
  - Expand unit/widget tests covering sign-in/sign-out alarm isolation, DST/midnight edge cases, undo-delete rescheduling, and full-suite `flutter analyze` + `flutter test`.
  - Update `NOTIFICATIONS_AUDIT.md` (if maintained) to document channels `mizan_wake_alarms_v1` and `mizan_wakeup_check_v1` (both sound/alarm-only, vibration disabled).

#### Files to Change (Stage 4)
- **Modify:** UI polish in `lib/screens/{focus_hub,alarms_list,alarm_editor,alarm_reliability}_screen.dart`, `WakeAlarmActivity.kt`, `WakeAlarmService.kt`, `WakeAlarmManager.kt`, `lib/l10n/app_localizations.dart`, `NOTIFICATIONS_AUDIT.md`.
- **Create / Expand:** `test/wake_alarm_edge_cases_test.dart`.

#### Data Model (Stage 4)
- No breaking changes; verify forward/backward compatibility tests for `schemaVersion: 1`.

#### Risks & Mitigations (Stage 4)
- **Regression in existing tests:** Run full `flutter test` and `flutter analyze` before closing stage.
- **Unintended vibration regression:** Grep Kotlin + Dart for `vibrate` / `enableVibration(true)` / `HapticFeedback` in all alarm files to verify zero vibration anywhere.

#### Local Tests (Stage 4)
- Full `flutter analyze` (0 warnings/errors).
- Full `flutter test` (all existing + new alarm tests green).
- Static audit grep confirming zero vibration flags and zero `USE_EXACT_ALARM` declarations.

#### Phone Tests (Stage 4 — Final Release Candidate Checklist)
1. Overnight real-world test: set morning alarm, charge phone, leave overnight in Doze + DND "Alarms only", wake up with missions + wake-up check + habit link + morning protection.
2. Samsung One UI test (if Samsung device): verify Reliability screen guides accurately to `Unrestricted` and alarm fires reliably after hours idle.
3. Switch language AR ↔ EN and test both ring screen RTL/LTR layouts and locale number formatting.
4. Test overlapping alarms 1 minute apart and verify alarm volume restores accurately afterwards.

#### Size Estimate (Stage 4)
- **Small–Medium (S–M)** — ~1 implementation session.

---

## 5. Later (Backlog — List Only)
- QR / barcode scan mission
- Photo match mission
- Steps / squats mission

## 6. Out of Scope
- Sleep tracking
- Snoring detection / recording
- Weather forecast integration
- Custom alarm themes
- Paid subscriptions / paywalls
- "Prevent power-off" / power-button interception
- Device Admin privileges

---

## 7. Open Questions for You

1. **Add Alarm button vs. center FAB:** `MainNavigationShell` has a docked center `+` FAB that currently opens "New Habit" from every tab. When the user is on **Focus → Alarms**, should tapping the center `+` FAB create a **New Alarm**, or should the center FAB always create a Habit while Alarms has its own dedicated `"Add alarm"` button in the top bar / bottom of list?
2. **Optional vs. mandatory missions (Stage 2+):** The spec states *"Missions (1 to 3 per alarm; all must be completed to stop the alarm)"*. Once Stage 2 ships, should every alarm **require** at least 1 mission (defaulting new alarms to e.g. 1 Easy Math mission), or should `0` missions (simple dismiss) also be allowed?
3. **Morning Protection app targets:** Should Morning Protection automatically block **all apps currently configured in Limits** (any active limit rule or focus-locked app), or should the alarm editor let the user pick a custom subset of apps per alarm?
4. **Habit Link on Failsafe dismiss:** If an alarm hits the failsafe timeout (e.g., 10 minutes) and the user taps simple Dismiss without completing missions, should the linked habit still be marked complete, or **only** when all missions are actually completed?
5. **Confirm Native Kotlin Ring UI:** Are you happy with **Native Kotlin `WakeAlarmActivity`** (matching `HabitAlarmActivity.kt` for instant cold-start and rock-solid lock-screen/anti-bypass reliability, verified via careful manual audits + GitHub Actions APK builds), or would you prefer to trade cold-start speed for a Flutter ring screen?
6. **Time format & numerals:** Should alarm times follow the device's 12h/24h setting (`MediaQuery.alwaysUse24HourFormat`) and match the rest of Mizan 360's numeral style (Western `0–9` vs. Arabic-Indic `٠–٩` in Arabic)?
