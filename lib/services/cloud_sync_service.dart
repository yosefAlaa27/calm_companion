import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import '../models/focus_category.dart';
import '../models/focus_session.dart';
import '../models/focus_settings.dart';
import '../models/habit.dart';
import '../models/wake_alarm.dart';
import '../theme/tokens.dart';
import 'launcher_icon_service.dart';
import 'notification_service.dart';
import 'storage_service.dart';
import 'wake_alarm_service.dart';
import 'wellbeing_service.dart';

/// Abstraction over cloud persistence so tests and web/offline environments
/// never require a live Firestore instance.
abstract class CloudSyncBackend {
  Future<void> init();
  Future<Map<String, dynamic>?> fetchUserSnapshot(String uid);
  Future<void> saveUserSnapshot(String uid, Map<String, dynamic> data);
}

class FirestoreSyncBackend implements CloudSyncBackend {
  bool _initialized = false;

  @override
  Future<void> init() async {
    if (_initialized || Firebase.apps.isEmpty) return;
    try {
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
      _initialized = true;
    } catch (e) {
      debugPrint('Firestore settings init skipped: $e');
    }
  }

  @override
  Future<Map<String, dynamic>?> fetchUserSnapshot(String uid) async {
    if (Firebase.apps.isEmpty) return null;
    await init();
    final doc =
        await FirebaseFirestore.instance.collection('users').doc(uid).get();
    return doc.data();
  }

  @override
  Future<void> saveUserSnapshot(String uid, Map<String, dynamic> data) async {
    if (Firebase.apps.isEmpty) return;
    await init();
    // Full document overwrite (NOT merge: true) so deleted keys inside nested
    // maps like `wellbeing.limitRulesV3` and `wellbeing.groupPasswords` are
    // permanently removed from Firestore instead of lingering and resurrecting.
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .set(data);
  }
}

class NoOpCloudSyncBackend implements CloudSyncBackend {
  @override
  Future<void> init() async {}

  @override
  Future<Map<String, dynamic>?> fetchUserSnapshot(String uid) async => null;

  @override
  Future<void> saveUserSnapshot(String uid, Map<String, dynamic> data) async {}
}

/// Local-first Firestore synchronization service scoped to `users/{uid}`.
///
/// Writes always hit local [StorageService] / [WellbeingService] immediately,
/// then asynchronously push to Firestore without blocking the UI.
class CloudSyncService {
  final StorageService storage;
  final WellbeingService wellbeing;
  final CloudSyncBackend backend;

  /// Optional callback invoked when a background sync fails (e.g. offline).
  void Function(String message)? onSyncError;

  bool _isApplyingRemote = false;

  CloudSyncService({
    required this.storage,
    required this.wellbeing,
    CloudSyncBackend? backend,
  }) : backend = backend ?? FirestoreSyncBackend();

  Future<void> init() async {
    try {
      await backend.init();
    } catch (e) {
      debugPrint('CloudSyncService init error: $e');
    }
  }

  /// Attaches change listeners to [storage] and [wellbeing] so every local
  /// mutation automatically triggers a non-blocking cloud push when signed in.
  void attachAutoPush() {
    storage.onDataChanged = () {
      if (_isApplyingRemote) return;
      pushCurrentUserSnapshot();
    };
    wellbeing.onDataChanged = () {
      if (_isApplyingRemote) return;
      pushCurrentUserSnapshot();
    };
  }

  Map<String, dynamic> buildLocalSnapshot() {
    final themeMode = storage.loadThemeMode();
    final themeModeStr = switch (themeMode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };

    return {
      'habits': storage.loadHabits().map((h) => h.toJson()).toList(),
      'focusSessions':
          storage.loadFocusSessions().map((s) => s.toJson()).toList(),
      'focusCategories':
          storage.loadFocusCategories().map((c) => c.toJson()).toList(),
      'focusSettings': storage.loadFocusSettings().toJson(),
      'focusInterruptions': storage.loadFocusInterruptions(),
      'wakeAlarms': storage.loadWakeAlarms().map((a) => a.toJson()).toList(),
      'settings': {
        'userName': storage.loadUserName(),
        'startOfWeek': storage.loadStartOfWeek(),
        'autoDeleteOnce': storage.loadAutoDeleteOnce(),
        'snoozeMinutes': storage.loadSnoozeMinutes(),
        'extraJoy': storage.loadExtraJoy(),
        'completionSound': storage.loadCompletionSound(),
        'allDoneSound': storage.loadAllDoneSound(),
        'completedDisplayMode': storage.loadCompletedHabitsDisplayMode(),
        'habitSortMode': storage.loadHabitSortMode(),
        'customHabitOrder': storage.loadCustomHabitOrder(),
        'quotesEnabled': storage.loadQuotesEnabled(),
        'customQuote': storage.loadCustomQuote(),
        'customQuoteOnly': storage.loadCustomQuoteOnly(),
        'selectedQuoteIndex': storage.loadSelectedQuoteIndex(),
        'themeMode': themeModeStr,
        'appIcon': storage.loadAppIconKey(),
        'themeColor': storage.loadThemeColorId().name,
        'paletteId': storage.loadThemeColorId().name,
        'appTheme': storage.loadThemeColorId().name,
        'locale': storage.loadLocale().languageCode,
        'widgetColor': storage.loadWidgetColor(),
      },
      'wellbeing': wellbeing.exportUserSettings(),
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    };
  }

  /// Pushes the active user's local snapshot to `users/{uid}` in the background.
  /// Never throws or blocks the caller.
  Future<void> pushCurrentUserSnapshot() async {
    final uid = storage.currentUid;
    if (uid == null || uid.isEmpty) return;
    try {
      await backend.saveUserSnapshot(uid, buildLocalSnapshot());
    } catch (e) {
      debugPrint('Cloud push failed (offline?): $e');
      onSyncError?.call('تعذرت المزامنة السحابية، تم الحفظ محلياً');
    }
  }

  /// Synchronizes data when a user signs in with [uid].
  ///
  /// - If [migrateGuestData] is true, local guest habits/settings are migrated
  ///   to `u_<uid>_` before merging/pushing.
  /// - Pulls `users/{uid}` from Firestore and applies it locally.
  /// - Updates theme, locale, palette notifiers and the Android home widget.
  Future<void> syncOnSignIn(
    String uid, {
    bool migrateGuestData = false,
    ValueNotifier<ThemeMode>? themeModeNotifier,
    ValueNotifier<Locale>? localeNotifier,
    ValueNotifier<MizanPaletteId>? paletteNotifier,
  }) async {
    if (migrateGuestData) {
      await storage.migrateGuestDataToUser(uid);
      await wellbeing.migrateGuestToUser(uid);
    }

    await storage.setCurrentUserUid(uid);

    try {
      final remote = await backend.fetchUserSnapshot(uid);
      if (remote != null && remote.isNotEmpty) {
        if (migrateGuestData) {
          await _mergeRemoteWithLocal(
            remote,
            themeModeNotifier: themeModeNotifier,
            localeNotifier: localeNotifier,
            paletteNotifier: paletteNotifier,
          );
          await backend.saveUserSnapshot(uid, buildLocalSnapshot());
        } else {
          final needsPush = await applySnapshotToLocal(
            remote,
            themeModeNotifier: themeModeNotifier,
            localeNotifier: localeNotifier,
            paletteNotifier: paletteNotifier,
          );
          if (needsPush) {
            await backend.saveUserSnapshot(uid, buildLocalSnapshot());
          }
        }
      } else {
        // First time this account has no cloud snapshot yet — upload local state
        await backend.saveUserSnapshot(uid, buildLocalSnapshot());
      }
      await NotificationService.instance
          .rescheduleAllHabitReminders(storage.loadHabits());
      await WakeAlarmService.instance
          .rescheduleAllAlarms(storage.loadWakeAlarms());
    } catch (e) {
      debugPrint('Cloud pull on sign-in failed: $e');
      onSyncError?.call('تعذر جلب البيانات السحابية، يتم استخدام النسخة المحلية');
      await NotificationService.instance
          .rescheduleAllHabitReminders(storage.loadHabits());
      await WakeAlarmService.instance
          .rescheduleAllAlarms(storage.loadWakeAlarms());
    }

    await storage.syncHomeWidget();
  }

  /// Stops all blocking, cancels all alarms & notifications, clears ALL local
  /// data for the signed-out user (`u_<uid>_*`), and switches back to `guest_`
  /// while keeping their Firestore server data intact for future logins.
  Future<void> handleSignOut() async {
    final previousUid = storage.currentUid;
    final previousHabits = storage.loadHabits();
    await wellbeing.clearAllNativeRules();
    await storage.setCurrentUserUid(null);
    if (previousUid != null && previousUid.isNotEmpty) {
      await storage.clearUserLocalData(previousUid);
    }
    await NotificationService.instance.rescheduleAllHabitReminders(
      storage.loadHabits(),
      previousHabits: previousHabits,
    );
    await WakeAlarmService.instance.stopPreview();
    await WakeAlarmService.instance
        .rescheduleAllAlarms(storage.loadWakeAlarms());
    await storage.syncHomeWidget();
  }

  Future<void> _mergeRemoteWithLocal(
    Map<String, dynamic> remote, {
    ValueNotifier<ThemeMode>? themeModeNotifier,
    ValueNotifier<Locale>? localeNotifier,
    ValueNotifier<MizanPaletteId>? paletteNotifier,
  }) async {
    final localHabits = storage.loadHabits();
    final localAlarms = storage.loadWakeAlarms();
    final remoteHabitsRaw = remote['habits'] as List<dynamic>? ?? const [];
    final remoteHabits = remoteHabitsRaw
        .whereType<Map<String, dynamic>>()
        .map(Habit.fromJson)
        .toList();

    final mergedMap = <String, Habit>{
      for (final h in remoteHabits) h.id: h,
    };
    for (final h in localHabits) {
      mergedMap.putIfAbsent(h.id, () => h);
    }

    final remoteAlarmsRaw = remote['wakeAlarms'] as List<dynamic>? ?? const [];
    final remoteAlarms = remoteAlarmsRaw
        .whereType<Map<String, dynamic>>()
        .map(WakeAlarm.fromJson)
        .toList();
    final mergedAlarms = <String, WakeAlarm>{
      for (final a in remoteAlarms) a.id: a,
    };
    for (final a in localAlarms) {
      final existing = mergedAlarms[a.id];
      if (existing == null || a.updatedAtMs > existing.updatedAtMs) {
        mergedAlarms[a.id] = a;
      }
    }

    await applySnapshotToLocal(
      remote,
      themeModeNotifier: themeModeNotifier,
      localeNotifier: localeNotifier,
      paletteNotifier: paletteNotifier,
    );
    _isApplyingRemote = true;
    try {
      await storage.saveAllHabits(mergedMap.values.toList());
      await storage.saveAllWakeAlarms(mergedAlarms.values.toList());
    } finally {
      _isApplyingRemote = false;
    }
  }

  Future<bool> applySnapshotToLocal(
    Map<String, dynamic> data, {
    ValueNotifier<ThemeMode>? themeModeNotifier,
    ValueNotifier<Locale>? localeNotifier,
    ValueNotifier<MizanPaletteId>? paletteNotifier,
  }) async {
    bool needsCloudPush = false;
    _isApplyingRemote = true;
    try {
      // Habits & completions/history
      if (data['habits'] is List) {
        final habits = (data['habits'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(Habit.fromJson)
            .toList();
        await storage.saveAllHabits(habits);
      }

      // Focus sessions
      if (data['focusSessions'] is List) {
        final sessions = (data['focusSessions'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(FocusSession.fromJson)
            .toList();
        await storage.saveAllFocusSessions(sessions);
      }

      // Focus categories
      if (data['focusCategories'] is List) {
        final cats = (data['focusCategories'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(FocusCategory.fromJson)
            .toList();
        if (cats.isNotEmpty) {
          await storage.saveFocusCategories(cats);
        }
      }

      // Focus settings
      if (data['focusSettings'] is Map<String, dynamic>) {
        await storage.saveFocusSettings(
          FocusSettings.fromJson(data['focusSettings'] as Map<String, dynamic>),
        );
      }

      // Focus interruptions
      if (data['focusInterruptions'] is List) {
        final list = (data['focusInterruptions'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList();
        await storage.saveAllFocusInterruptions(list);
      }

      // Standalone wake-up alarms
      if (data['wakeAlarms'] is List) {
        final alarms = (data['wakeAlarms'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(WakeAlarm.fromJson)
            .toList();
        await storage.saveAllWakeAlarms(alarms);
      }

      // Settings
      final settings = data['settings'];
      if (settings is Map<String, dynamic>) {
        if (settings['userName'] is String) {
          await storage.saveUserName(settings['userName'] as String);
        }
        if (settings['startOfWeek'] is num) {
          await storage.saveStartOfWeek((settings['startOfWeek'] as num).toInt());
        }
        if (settings['autoDeleteOnce'] is bool) {
          await storage.saveAutoDeleteOnce(settings['autoDeleteOnce'] as bool);
        }
        if (settings['snoozeMinutes'] is num) {
          await storage.saveSnoozeMinutes((settings['snoozeMinutes'] as num).toInt());
        }
        if (settings['extraJoy'] is bool) {
          await storage.saveExtraJoy(settings['extraJoy'] as bool);
        }
        if (settings['completionSound'] is bool) {
          await storage.saveCompletionSound(settings['completionSound'] as bool);
        }
        if (settings['allDoneSound'] is bool) {
          await storage.saveAllDoneSound(settings['allDoneSound'] as bool);
        }
        if (settings['completedDisplayMode'] is String) {
          await storage.saveCompletedHabitsDisplayMode(
              settings['completedDisplayMode'] as String);
        }
        if (settings['habitSortMode'] is String) {
          await storage.saveHabitSortMode(settings['habitSortMode'] as String);
        }
        if (settings['customHabitOrder'] is List) {
          await storage.saveCustomHabitOrder(
            (settings['customHabitOrder'] as List<dynamic>)
                .map((e) => e.toString())
                .toList(),
          );
        }
        if (settings['quotesEnabled'] is bool) {
          await storage.saveQuotesEnabled(settings['quotesEnabled'] as bool);
        }
        if (settings.containsKey('customQuote')) {
          await storage.saveCustomQuote(settings['customQuote'] as String?);
        }
        if (settings['customQuoteOnly'] is bool) {
          await storage.saveCustomQuoteOnly(settings['customQuoteOnly'] as bool);
        }
        if (settings['selectedQuoteIndex'] is num) {
          await storage.saveSelectedQuoteIndex(
              (settings['selectedQuoteIndex'] as num).toInt());
        }
        if (settings['themeMode'] is String) {
          final mode = switch (settings['themeMode'] as String) {
            'light' => ThemeMode.light,
            'dark' => ThemeMode.dark,
            _ => ThemeMode.system,
          };
          await storage.saveThemeMode(mode);
          themeModeNotifier?.value = mode;
        }
        final iconRaw = settings['appIcon'] ?? settings['appTheme'] ?? settings['paletteId'];
        if (iconRaw is String) {
          await storage.saveAppIconKey(iconRaw);
          await LauncherIconService.instance.syncLauncherIconIfNeeded(iconRaw);
        }
        final themeRaw =
            settings['themeColor'] ?? settings['appTheme'] ?? settings['paletteId'];
        if (themeRaw is String) {
          final paletteId = MizanPaletteId.fromKey(themeRaw);
          await storage.saveThemeColorId(paletteId);
          paletteNotifier?.value = paletteId;
        }
        if (settings['locale'] is String) {
          final code = settings['locale'] as String == 'en' ? 'en' : 'ar';
          final locale = Locale(code);
          await storage.saveLocale(locale);
          localeNotifier?.value = locale;
        }
        if (settings['widgetColor'] is String) {
          await storage.saveWidgetColor(settings['widgetColor'] as String);
        }
      }

      // Wellbeing settings
      if (data['wellbeing'] is Map<String, dynamic>) {
        needsCloudPush = await wellbeing.importUserSettings(
            data['wellbeing'] as Map<String, dynamic>);
      }
    } finally {
      _isApplyingRemote = false;
    }

    await storage.syncHomeWidget();
    return needsCloudPush;
  }
}
