import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_localizations.dart';
import '../models/focus_category.dart';
import '../models/focus_session.dart';
import '../models/focus_settings.dart';
import '../models/habit.dart';
import '../models/wake_alarm.dart';
import '../theme/app_icon_catalog.dart';
import '../theme/tokens.dart';
import 'habit_ordering.dart';
import 'notification_service.dart';
import 'wake_alarm_service.dart';

typedef HabitReminderScheduler = Future<void> Function(Habit habit);
typedef HabitReminderCanceller = Future<void> Function(String habitId);

class StorageService extends ChangeNotifier {
  static const String _keyHabits = 'mizan_habits_v4';
  static const String _keyThemeMode = 'mizan_theme_mode';
  static const String _keyPaletteId = 'mizan_palette_id';
  static const String keySelectedAppIcon = 'selectedAppIcon';
  static const String keySelectedThemeColor = 'selectedThemeColor';
  static const String _keyLocale = 'mizan_locale';
  static const String _keyUserName = 'mizan_user_name';
  static const String _keyStartOfWeek = 'mizan_start_of_week';
  static const String _keyAutoDeleteOnce = 'mizan_auto_delete_once';
  static const String _keyGoogleEmail = 'mizan_google_email';
  static const String _keyCurrentUid = 'mizan_current_uid';

  static const String _keyCompletedDisplayMode = 'mizan_completed_display_mode';
  static const String _keyHabitSortMode = 'mizan_habit_sort_mode';
  static const String _keyExtraJoy = 'mizan_extra_joy';
  static const String _keyCompletionSound = 'mizan_completion_sound';
  static const String _keyAllDoneSound = 'mizan_all_done_sound';

  static const String _keyFocusSettings = 'mizan_focus_settings_v1';
  static const String _keyFocusCategories = 'mizan_focus_categories_v1';
  static const String _keyFocusSessions = 'mizan_focus_sessions_v2';
  static const String _keyFocusRunningState = 'mizan_focus_running_state_v1';
  static const String _keyFocusInterruptions = 'mizan_focus_interruptions_v1';
  static const String _keyFocusSubTab = 'mizan_focus_subtab_v1';
  static const String _keyWakeAlarms = 'mizan_wake_alarms_v1';

  static const String keyActivePrefix = 'active_prefix';
  static const String _keySnoozeMinutes = 'mizan_snooze_minutes';
  static const String _keyQuotesEnabled = 'mizan_quotes_enabled';
  static const String _keyCustomQuote = 'mizan_custom_quote';
  static const String _keyCustomQuoteOnly = 'mizan_custom_quote_only_v1';
  static const String _keySelectedQuoteIndex = 'mizan_selected_quote_index';
  static const String _keyCustomHabitOrder = 'mizan_custom_habit_order';

  final SharedPreferences _prefs;
  final HabitReminderScheduler _scheduleReminder;
  final HabitReminderCanceller _cancelReminder;

  /// Optional hook invoked after local mutations so [CloudSyncService] can
  /// push updates to Firestore without blocking the UI.
  VoidCallback? onDataChanged;

  StorageService(
    this._prefs, {
    HabitReminderScheduler? scheduleReminder,
    HabitReminderCanceller? cancelReminder,
  })  : _scheduleReminder =
            scheduleReminder ?? NotificationService.instance.scheduleHabitReminder,
        _cancelReminder =
            cancelReminder ?? NotificationService.instance.cancelHabitReminder {
    _prefs.setString(keyActivePrefix, _prefix);
    _migrateLegacyAppearanceIfNeeded();
  }

  /// Additive migration: if a user had the old combined `mizan_palette_id`
  /// stored, seed the decoupled `selectedAppIcon` and `selectedThemeColor`
  /// keys once without deleting or overwriting the legacy key.
  void _migrateLegacyAppearanceIfNeeded() {
    final legacy = _prefs.getString(_keyPaletteId);
    if (legacy == null) return;
    if (!_prefs.containsKey(keySelectedAppIcon)) {
      _prefs.setString(
        keySelectedAppIcon,
        AppIconCatalog.normalizeKey(legacy),
      );
    }
    if (!_prefs.containsKey(keySelectedThemeColor)) {
      _prefs.setString(
        keySelectedThemeColor,
        MizanPaletteId.fromKey(legacy).name,
      );
    }
  }

  void _notifyAndSync() {
    notifyListeners();
    onDataChanged?.call();
  }

  static Future<StorageService> init() async {
    final prefs = await SharedPreferences.getInstance();
    return StorageService(prefs);
  }

  // --- Per-User Data Isolation (u_<uid>_ vs guest_) ---

  String? get currentUid => _prefs.getString(_keyCurrentUid);

  String get _prefix {
    final uid = currentUid;
    if (uid == null || uid.isEmpty) return 'guest_';
    return 'u_${uid}_';
  }

  String _k(String baseKey) => '$_prefix$baseKey';

  Future<void> setCurrentUserUid(String? uid) async {
    if (uid == null || uid.isEmpty) {
      await _prefs.remove(_keyCurrentUid);
    } else {
      await _prefs.setString(_keyCurrentUid, uid);
    }
    await _prefs.setString(keyActivePrefix, _prefix);
    notifyListeners();
  }

  /// Removes ALL local SharedPreferences keys belonging to [uid] (`u_<uid>_*`).
  /// Used on sign-out so the signed-out user's local data is completely cleared
  /// while their Firestore server data remains intact for future logins.
  Future<void> clearUserLocalData(String uid) async {
    if (uid.isEmpty) return;
    final prefix = 'u_${uid}_';
    final keysToRemove =
        _prefs.getKeys().where((k) => k.startsWith(prefix)).toList();
    for (final k in keysToRemove) {
      await _prefs.remove(k);
    }
    notifyListeners();
  }

  Future<void> reloadFromPrefs() async {
    await _prefs.reload();
    notifyListeners();
  }

  bool hasGuestData() {
    final guestHabits = _prefs.getString('guest_$_keyHabits');
    final guestSessions = _prefs.getString('guest_$_keyFocusSessions');
    final guestAlarms = _prefs.getString('guest_$_keyWakeAlarms');
    return (guestHabits != null && guestHabits.isNotEmpty) ||
        (guestSessions != null && guestSessions.isNotEmpty) ||
        (guestAlarms != null && guestAlarms.isNotEmpty);
  }

  Future<void> migrateGuestDataToUser(String uid) async {
    final targetPrefix = 'u_${uid}_';
    final keysToMigrate = [
      _keyHabits,
      _keyUserName,
      _keyStartOfWeek,
      _keyAutoDeleteOnce,
      _keyCompletedDisplayMode,
      _keyHabitSortMode,
      _keyExtraJoy,
      _keyCompletionSound,
      _keyAllDoneSound,
      _keyFocusSettings,
      _keyFocusCategories,
      _keyFocusSessions,
      _keyFocusInterruptions,
      _keyFocusSubTab,
      _keyWakeAlarms,
      _keyQuotesEnabled,
      _keyCustomQuote,
      _keyCustomQuoteOnly,
      _keySelectedQuoteIndex,
      _keyCustomHabitOrder,
    ];

    for (final base in keysToMigrate) {
      final guestKey = 'guest_$base';
      final userKey = '$targetPrefix$base';
      if (!_prefs.containsKey(guestKey)) continue;
      final val = _prefs.get(guestKey);
      if (val is String) {
        await _prefs.setString(userKey, val);
      } else if (val is int) {
        await _prefs.setInt(userKey, val);
      } else if (val is bool) {
        await _prefs.setBool(userKey, val);
      } else if (val is List<String>) {
        await _prefs.setStringList(userKey, val);
      }
    }
    notifyListeners();
  }

  // --- Habits CRUD ---

  List<Habit> loadHabits() {
    final rawJson = _prefs.getString(_k(_keyHabits));
    if (rawJson == null || rawJson.isEmpty) {
      return [];
    }

    try {
      final List<dynamic> list = jsonDecode(rawJson) as List<dynamic>;
      return list
          .map((item) => Habit.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('Error parsing habits: $e');
      return [];
    }
  }

  Future<bool> saveAllHabits(List<Habit> habits) async {
    final rawList = habits.map((h) => h.toJson()).toList();
    final res = await _prefs.setString(_k(_keyHabits), jsonEncode(rawList));
    _notifyAndSync();
    syncHomeWidget();
    return res;
  }

  Future<void> syncHomeWidget() async {
    final today = DateTime.now();
    final startOfWeek = loadStartOfWeek();
    final ordered = orderHabitsForDate(
      loadHabits(),
      date: today,
      startOfWeek: startOfWeek,
      sortMode: loadHabitSortMode(),
      completedDisplayMode: loadCompletedHabitsDisplayMode(),
      customOrder: loadCustomHabitOrder(),
    );
    // Assign stable pre-completion orderIndex based on custom/period order
    final baseOrdered = List<Habit>.from(ordered);
    final customOrder = loadCustomHabitOrder();
    final sortMode = loadHabitSortMode();
    baseOrdered.sort((a, b) {
      if (sortMode == 'custom') {
        final ia = customOrder.indexOf(a.id);
        final ib = customOrder.indexOf(b.id);
        if (ia != -1 && ib != -1) return ia.compareTo(ib);
        if (ia != -1) return -1;
        if (ib != -1) return 1;
      }
      final pc = a.earliestPeriod.priority.compareTo(b.earliestPeriod.priority);
      return pc != 0 ? pc : a.title.compareTo(b.title);
    });
    final baseIdx = <String, int>{
      for (int i = 0; i < baseOrdered.length; i++) baseOrdered[i].id: i,
    };
    final snapshot = ordered
        .map((h) => {
              'id': h.id,
              'emoji': h.emoji,
              'iconKey': h.iconKey,
              'accentColor': h.accentColor,
              'name': h.title,
              'period': h.periods.isNotEmpty ? h.periods.first.name : '',
              'periods': h.periods.map((p) => p.name).toList(),
              'done': h.isCompletedOn(today),
              'orderIndex': baseIdx[h.id] ?? 0,
              'streak': calculateHabitStreak(
                h,
                asOf: today,
                startOfWeek: startOfWeek,
              ),
            })
        .toList();

    await _prefs.setString('widget_snapshot', jsonEncode(snapshot));
    await _prefs.setString('widget_color', loadWidgetColor());

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      const channel = MethodChannel('com.calmdaily.mizan/wellbeing');
      await channel.invokeMethod('updateHomeWidget');
    } catch (_) {
      // Safe no-op in tests or when native side isn't attached
    }
  }

  static const String _keyWidgetColor = 'mizan_widget_color_v1';

  String loadWidgetColor() {
    final val = _prefs.getString(_k(_keyWidgetColor));
    if (val == 'darkBlue' || val == 'lightBlue' || val == 'black') {
      return val!;
    }
    return 'black';
  }

  Future<void> saveWidgetColor(String colorKey) async {
    final normalized =
        (colorKey == 'darkBlue' || colorKey == 'lightBlue') ? colorKey : 'black';
    await _prefs.setString(_k(_keyWidgetColor), normalized);
    await _prefs.setString('widget_color', normalized);
    _notifyAndSync();
    await syncHomeWidget();
  }

  Future<void> applyPendingWidgetToggles() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      const channel = MethodChannel('com.calmdaily.mizan/wellbeing');
      final raw = await channel.invokeMethod<List<dynamic>>(
        'consumePendingWidgetToggles',
      );
      if (raw == null || raw.isEmpty) return;
      for (final item in raw) {
        if (item is! Map) continue;
        final id = item['id']?.toString();
        final dateStr = item['date']?.toString();
        if (id == null || id.isEmpty) continue;
        final date = (dateStr != null ? DateTime.tryParse(dateStr) : null) ??
            DateTime.now();
        await toggleHabitForDate(id, date);
      }
    } catch (_) {}
  }

  Future<void> applyPendingAlarmActions() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      const channel = MethodChannel('com.calmdaily.mizan/alarms');
      final raw = await channel.invokeMethod<List<dynamic>>(
        'consumePendingAlarmActions',
      );
      if (raw == null || raw.isEmpty) return;
      final habits = loadHabits();
      for (final item in raw) {
        if (item is! Map) continue;
        final id = item['habitId']?.toString();
        final dateStr = item['date']?.toString();
        final action = item['action']?.toString();
        if (id == null || id.isEmpty || action != 'done') continue;
        final date = (dateStr != null ? DateTime.tryParse(dateStr) : null) ??
            DateTime.now();
        final idx = habits.indexWhere((h) => h.id == id);
        if (idx >= 0 && !habits[idx].isCompletedOn(date)) {
          await toggleHabitForDate(id, date);
        }
      }
    } catch (_) {}
  }

  Future<void> saveHabit(Habit habit) async {
    final list = loadHabits();
    final index = list.indexWhere((h) => h.id == habit.id);
    if (index >= 0) {
      list[index] = habit;
    } else {
      list.add(habit);
    }
    await saveAllHabits(list);
    await _scheduleReminder(habit);
  }

  Future<void> deleteHabit(String id) async {
    final list = loadHabits();
    list.removeWhere((h) => h.id == id);
    await saveAllHabits(list);
    await _cancelReminder(id);
  }

  Future<Habit?> toggleHabitForDate(String id, DateTime date) async {
    final list = loadHabits();
    final index = list.indexWhere((h) => h.id == id);
    if (index >= 0) {
      final habit = list[index];
      final updated = habit.toggleForDate(date);

      if (updated.isOnce && updated.isCompletedOn(date) && loadAutoDeleteOnce()) {
        list.removeAt(index);
      } else {
        list[index] = updated;
      }

      await saveAllHabits(list);
      return updated;
    }
    return null;
  }

  Future<Habit?> toggleHabit(String id) => toggleHabitForDate(id, DateTime.now());

  Future<Habit?> toggleSubStep(String habitId, String subStepId, DateTime date) async {
    final list = loadHabits();
    final index = list.indexWhere((h) => h.id == habitId);
    if (index >= 0) {
      final updated = list[index].toggleSubStep(subStepId, date);
      list[index] = updated;
      await saveAllHabits(list);
      return updated;
    }
    return null;
  }

  Future<Habit?> updateHabitProgressForDate(String id, DateTime date, int delta) async {
    final list = loadHabits();
    final index = list.indexWhere((h) => h.id == id);
    if (index >= 0) {
      final updated = list[index].updateProgressForDate(date, delta);
      list[index] = updated;
      await saveAllHabits(list);
      return updated;
    }
    return null;
  }

  Future<Habit?> setHabitProgressForDate(String id, DateTime date, int value) async {
    final list = loadHabits();
    final index = list.indexWhere((h) => h.id == id);
    if (index >= 0) {
      final updated = list[index].setProgressForDate(date, value);
      list[index] = updated;
      await saveAllHabits(list);
      return updated;
    }
    return null;
  }

  // --- Profile & Preferences ---

  String loadUserName() => _prefs.getString(_k(_keyUserName)) ?? '';

  Future<void> saveUserName(String name) async {
    await _prefs.setString(_k(_keyUserName), name);
    _notifyAndSync();
  }

  int loadStartOfWeek() => _prefs.getInt(_k(_keyStartOfWeek)) ?? 6;

  Future<void> saveStartOfWeek(int day) async {
    await _prefs.setInt(_k(_keyStartOfWeek), day);
    _notifyAndSync();
    await syncHomeWidget();
  }

  bool loadAutoDeleteOnce() => _prefs.getBool(_k(_keyAutoDeleteOnce)) ?? false;

  Future<void> saveAutoDeleteOnce(bool val) async {
    await _prefs.setBool(_k(_keyAutoDeleteOnce), val);
    _notifyAndSync();
  }

  int loadSnoozeMinutes() =>
      (_prefs.getInt(_k(_keySnoozeMinutes)) ?? 15).clamp(1, 240);

  Future<void> saveSnoozeMinutes(int minutes) async {
    await _prefs.setInt(_k(_keySnoozeMinutes), minutes.clamp(1, 240));
    _notifyAndSync();
  }

  String? loadGoogleAccountEmail() => _prefs.getString(_keyGoogleEmail);

  Future<void> saveGoogleAccountEmail(String? email) async {
    if (email == null) {
      await _prefs.remove(_keyGoogleEmail);
    } else {
      await _prefs.setString(_keyGoogleEmail, email);
    }
    notifyListeners();
  }

  // --- More Customization ---

  bool loadExtraJoy() => _prefs.getBool(_k(_keyExtraJoy)) ?? true;
  Future<void> saveExtraJoy(bool val) async {
    await _prefs.setBool(_k(_keyExtraJoy), val);
    _notifyAndSync();
  }

  bool loadCompletionSound() => _prefs.getBool(_k(_keyCompletionSound)) ?? true;
  Future<void> saveCompletionSound(bool val) async {
    await _prefs.setBool(_k(_keyCompletionSound), val);
    _notifyAndSync();
  }

  bool loadAllDoneSound() => _prefs.getBool(_k(_keyAllDoneSound)) ?? true;
  Future<void> saveAllDoneSound(bool val) async {
    await _prefs.setBool(_k(_keyAllDoneSound), val);
    _notifyAndSync();
  }

  /// Returns `'inline'` (Keep in Place) or `'bottom'` (Move to Bottom, default).
  String loadCompletedHabitsDisplayMode() {
    final val = _prefs.getString(_k(_keyCompletedDisplayMode));
    return val == 'inline' ? 'inline' : 'bottom';
  }

  Future<void> saveCompletedHabitsDisplayMode(String mode) async {
    final normalized = mode == 'inline' ? 'inline' : 'bottom';
    await _prefs.setString(_k(_keyCompletedDisplayMode), normalized);
    _notifyAndSync();
    await syncHomeWidget();
  }

  String loadHabitSortMode() {
    final val = _prefs.getString(_k(_keyHabitSortMode)) ?? 'period';
    if (val == 'color' || val == 'title') return 'period';
    return val;
  }

  Future<void> saveHabitSortMode(String mode) async {
    await _prefs.setString(_k(_keyHabitSortMode), mode);
    _notifyAndSync();
    await syncHomeWidget();
  }

  List<String> loadCustomHabitOrder() =>
      _prefs.getStringList(_k(_keyCustomHabitOrder)) ?? [];

  Future<void> saveCustomHabitOrder(List<String> ids) async {
    await _prefs.setStringList(_k(_keyCustomHabitOrder), ids);
    _notifyAndSync();
    await syncHomeWidget();
  }

  // --- Quotes ---

  bool loadQuotesEnabled() => _prefs.getBool(_k(_keyQuotesEnabled)) ?? true;
  Future<void> saveQuotesEnabled(bool val) async {
    await _prefs.setBool(_k(_keyQuotesEnabled), val);
    _notifyAndSync();
  }

  String? loadCustomQuote() => _prefs.getString(_k(_keyCustomQuote));
  Future<void> saveCustomQuote(String? text) async {
    if (text == null || text.trim().isEmpty) {
      await _prefs.remove(_k(_keyCustomQuote));
    } else {
      await _prefs.setString(_k(_keyCustomQuote), text.trim());
    }
    _notifyAndSync();
  }

  bool loadCustomQuoteOnly() => _prefs.getBool(_k(_keyCustomQuoteOnly)) ?? false;
  Future<void> saveCustomQuoteOnly(bool val) async {
    await _prefs.setBool(_k(_keyCustomQuoteOnly), val);
    _notifyAndSync();
  }

  int? loadSelectedQuoteIndex() => _prefs.getInt(_k(_keySelectedQuoteIndex));
  Future<void> saveSelectedQuoteIndex(int? index) async {
    if (index == null) {
      await _prefs.remove(_k(_keySelectedQuoteIndex));
    } else {
      await _prefs.setInt(_k(_keySelectedQuoteIndex), index);
    }
    _notifyAndSync();
  }

  // --- Focus Settings, Categories, Sessions & Running State ---

  FocusSettings loadFocusSettings() {
    final raw = _prefs.getString(_k(_keyFocusSettings));
    if (raw == null || raw.isEmpty) return const FocusSettings();
    try {
      return FocusSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const FocusSettings();
    }
  }

  Future<void> saveFocusSettings(FocusSettings settings) async {
    await _prefs.setString(_k(_keyFocusSettings), jsonEncode(settings.toJson()));
    _notifyAndSync();
  }

  List<FocusCategory> loadFocusCategories() {
    final raw = _prefs.getString(_k(_keyFocusCategories));
    if (raw == null || raw.isEmpty) {
      final defaults = FocusCategory.defaults;
      _prefs.setString(
        _k(_keyFocusCategories),
        jsonEncode(defaults.map((c) => c.toJson()).toList()),
      );
      return defaults;
    }
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => FocusCategory.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return FocusCategory.defaults;
    }
  }

  Future<void> saveFocusCategories(List<FocusCategory> categories) async {
    await _prefs.setString(
      _k(_keyFocusCategories),
      jsonEncode(categories.map((c) => c.toJson()).toList()),
    );
    _notifyAndSync();
  }

  String resolveCategoryName(String categoryId, {AppLocalizations? l10n}) {
    if (categoryId.isEmpty || categoryId == 'uncategorized') {
      return l10n != null ? l10n.translate('focus_uncategorized') : 'غير مصنّف';
    }
    final cats = loadFocusCategories();
    for (final c in cats) {
      if (c.id == categoryId) {
        return l10n != null ? c.localizedName(l10n) : c.name;
      }
    }
    return l10n != null ? l10n.translate('focus_cat_deleted') : 'محذوفة';
  }

  List<FocusSession> loadFocusSessions() {
    final raw = _prefs.getString(_k(_keyFocusSessions));
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => FocusSession.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveAllFocusSessions(List<FocusSession> sessions) async {
    await _prefs.setString(
      _k(_keyFocusSessions),
      jsonEncode(sessions.map((s) => s.toJson()).toList()),
    );
    _notifyAndSync();
  }

  Future<void> addFocusSession(FocusSession session) async {
    final sessions = loadFocusSessions();
    sessions.insert(0, session);
    await saveAllFocusSessions(sessions);
  }

  Map<String, dynamic>? loadFocusRunningState() {
    final raw = _prefs.getString(_k(_keyFocusRunningState));
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveFocusRunningState(Map<String, dynamic> state) async {
    await _prefs.setString(_k(_keyFocusRunningState), jsonEncode(state));
  }

  Future<void> clearFocusRunningState() async {
    await _prefs.remove(_k(_keyFocusRunningState));
  }

  List<Map<String, dynamic>> loadFocusInterruptions() {
    final raw = _prefs.getString(_k(_keyFocusInterruptions));
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveAllFocusInterruptions(
      List<Map<String, dynamic>> list) async {
    await _prefs.setString(_k(_keyFocusInterruptions), jsonEncode(list));
    _notifyAndSync();
  }

  Future<void> recordFocusInterruption(String reason) async {
    final list = loadFocusInterruptions();
    list.insert(0, {
      'reason': reason,
      'timestampMs': DateTime.now().millisecondsSinceEpoch,
    });
    await saveAllFocusInterruptions(list);
  }

  // --- Focus Sub-Tab & Standalone Wake-Up Alarms ---

  /// Returns `'alarms'` or `'timer'` (default `'timer'`), scoped per user.
  String loadFocusSubTab() {
    final v = _prefs.getString(_k(_keyFocusSubTab));
    return v == 'alarms' ? 'alarms' : 'timer';
  }

  Future<void> saveFocusSubTab(String tab) async {
    final normalized = tab == 'alarms' ? 'alarms' : 'timer';
    await _prefs.setString(_k(_keyFocusSubTab), normalized);
  }

  List<WakeAlarm> loadWakeAlarms() {
    final raw = _prefs.getString(_k(_keyWakeAlarms));
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final alarms = list
          .whereType<Map<String, dynamic>>()
          .map(WakeAlarm.fromJson)
          .toList();
      alarms.sort((a, b) {
        final cmpH = a.hour.compareTo(b.hour);
        if (cmpH != 0) return cmpH;
        final cmpM = a.minute.compareTo(b.minute);
        if (cmpM != 0) return cmpM;
        return a.createdAtMs.compareTo(b.createdAtMs);
      });
      return alarms;
    } catch (e) {
      debugPrint('Error parsing wake alarms: $e');
      return [];
    }
  }

  Future<void> saveAllWakeAlarms(List<WakeAlarm> alarms) async {
    final rawList = alarms.map((a) => a.toJson()).toList();
    await _prefs.setString(_k(_keyWakeAlarms), jsonEncode(rawList));
    _notifyAndSync();
  }

  Future<void> saveWakeAlarm(WakeAlarm alarm) async {
    final list = loadWakeAlarms();
    final idx = list.indexWhere((a) => a.id == alarm.id);
    if (idx >= 0) {
      list[idx] = alarm;
    } else {
      list.add(alarm);
    }
    await saveAllWakeAlarms(list);
    await WakeAlarmService.instance.scheduleAlarm(alarm);
  }

  Future<void> deleteWakeAlarm(String id) async {
    final list = loadWakeAlarms();
    list.removeWhere((a) => a.id == id);
    await saveAllWakeAlarms(list);
    await WakeAlarmService.instance.cancelAlarm(id);
  }

  Future<void> applyFiredOneShotWakeAlarms() async {
    final firedIds =
        await WakeAlarmService.instance.consumeFiredOneShotAlarmIds();
    if (firedIds.isEmpty) return;
    final list = loadWakeAlarms();
    bool changed = false;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (int i = 0; i < list.length; i++) {
      final a = list[i];
      if (firedIds.contains(a.id) && a.isOneShot && a.enabled) {
        list[i] = a.copyWith(enabled: false, updatedAtMs: nowMs);
        changed = true;
      }
    }
    if (changed) {
      await saveAllWakeAlarms(list);
    }
  }

  // --- Theme Mode & Locale (Global) ---

  ThemeMode loadThemeMode() {
    final val = _prefs.getString(_keyThemeMode);
    switch (val) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    String val = 'system';
    if (mode == ThemeMode.light) val = 'light';
    if (mode == ThemeMode.dark) val = 'dark';
    await _prefs.setString(_keyThemeMode, val);
    _notifyAndSync();
  }

  Locale loadLocale() {
    final code = _prefs.getString(_keyLocale);
    if (code == 'en') return const Locale('en');
    return const Locale('ar');
  }

  Future<void> saveLocale(Locale locale) async {
    await _prefs.setString(_keyLocale, locale.languageCode);
    _notifyAndSync();
  }

  String loadAppIconKey() {
    final raw =
        _prefs.getString(keySelectedAppIcon) ?? _prefs.getString(_keyPaletteId);
    return AppIconCatalog.normalizeKey(raw);
  }

  Future<void> saveAppIconKey(String iconKey) async {
    await _prefs.setString(
      keySelectedAppIcon,
      AppIconCatalog.normalizeKey(iconKey),
    );
    _notifyAndSync();
  }

  MizanPaletteId loadThemeColorId() {
    final raw = _prefs.getString(keySelectedThemeColor) ??
        _prefs.getString(_keyPaletteId);
    return MizanPaletteId.fromKey(raw);
  }

  Future<void> saveThemeColorId(MizanPaletteId id) async {
    await _prefs.setString(keySelectedThemeColor, id.name);
    _notifyAndSync();
  }

  MizanPaletteId loadPaletteId() => loadThemeColorId();

  Future<void> savePaletteId(MizanPaletteId id) => saveThemeColorId(id);
}
