import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/focus_category.dart';
import '../models/focus_session.dart';
import '../models/focus_settings.dart';
import '../models/habit.dart';
import '../theme/tokens.dart';
import 'notification_service.dart';

typedef HabitReminderScheduler = Future<void> Function(Habit habit);
typedef HabitReminderCanceller = Future<void> Function(String habitId);

class StorageService extends ChangeNotifier {
  static const String _keyHabits = 'mizan_habits_v4';
  static const String _keyThemeMode = 'mizan_theme_mode';
  static const String _keyPaletteId = 'mizan_palette_id';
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

  static const String keyActivePrefix = 'active_prefix';
  static const String _keySnoozeMinutes = 'mizan_snooze_minutes';
  static const String _keyQuotesEnabled = 'mizan_quotes_enabled';
  static const String _keyCustomQuote = 'mizan_custom_quote';
  static const String _keySelectedQuoteIndex = 'mizan_selected_quote_index';
  static const String _keyCustomHabitOrder = 'mizan_custom_habit_order';

  final SharedPreferences _prefs;
  final HabitReminderScheduler _scheduleReminder;
  final HabitReminderCanceller _cancelReminder;

  StorageService(
    this._prefs, {
    HabitReminderScheduler? scheduleReminder,
    HabitReminderCanceller? cancelReminder,
  })  : _scheduleReminder =
            scheduleReminder ?? NotificationService.instance.scheduleHabitReminder,
        _cancelReminder =
            cancelReminder ?? NotificationService.instance.cancelHabitReminder {
    _prefs.setString(keyActivePrefix, _prefix);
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

  Future<void> reloadFromPrefs() async {
    await _prefs.reload();
    notifyListeners();
  }

  bool hasGuestData() {
    final guestHabits = _prefs.getString('guest_$_keyHabits');
    final guestSessions = _prefs.getString('guest_$_keyFocusSessions');
    return (guestHabits != null && guestHabits.isNotEmpty) ||
        (guestSessions != null && guestSessions.isNotEmpty);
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
      _keyQuotesEnabled,
      _keyCustomQuote,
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
      // Seed defaults only for first-time guest or empty user if never initialized
      final seededKey = _k('mizan_seeded_v1');
      if (_prefs.getBool(seededKey) == true) return [];

      final now = DateTime.now();
      final yesterday = Habit.formatDateKey(now.subtract(const Duration(days: 1)));
      final initialHabits = [
        Habit(
          id: 'h_hygiene',
          title: 'أذكار الصباح والنظافة الشخصية',
          periods: [HabitPeriod.morning],
          frequencyType: FrequencyType.daily,
          colorValue: 0xFF1E8E5A,
          iconCodePoint: Icons.spa_rounded.codePoint,
          completedDates: [yesterday],
        ),
        Habit(
          id: 'h_water',
          title: 'شرب الماء بانتظام',
          periods: [HabitPeriod.morning, HabitPeriod.afternoon],
          frequencyType: FrequencyType.daily,
          colorValue: 0xFF0E8A9D,
          iconCodePoint: Icons.water_drop_rounded.codePoint,
          isMeasurable: true,
          targetValue: 8,
          unit: 'أكواب',
          dailyProgress: {Habit.todayKey: 4, yesterday: 8},
          completedDates: [yesterday],
        ),
        Habit(
          id: 'h_reading',
          title: 'قراءة ورد يومي من الكتاب',
          periods: [HabitPeriod.evening],
          frequencyType: FrequencyType.daily,
          colorValue: 0xFF5B4BDB,
          iconCodePoint: Icons.menu_book_rounded.codePoint,
          isMeasurable: true,
          targetValue: 20,
          unit: 'صفحة',
          dailyProgress: {Habit.todayKey: 10, yesterday: 20},
          completedDates: [yesterday],
        ),
      ];
      _prefs.setBool(seededKey, true);
      saveAllHabits(initialHabits);
      return initialHabits;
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
    await _prefs.setBool(_k('mizan_seeded_v1'), true);
    final rawList = habits.map((h) => h.toJson()).toList();
    final res = await _prefs.setString(_k(_keyHabits), jsonEncode(rawList));
    notifyListeners();
    _syncHomeWidget();
    return res;
  }

  Future<void> _syncHomeWidget() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      const channel = MethodChannel('com.calmdaily.mizan/wellbeing');
      await channel.invokeMethod('updateHomeWidget');
    } catch (_) {
      // Safe no-op in tests or when native side isn't attached
    }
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

  // --- Profile & Preferences ---

  String loadUserName() => _prefs.getString(_k(_keyUserName)) ?? 'طارق';

  Future<void> saveUserName(String name) async {
    await _prefs.setString(_k(_keyUserName), name);
    notifyListeners();
  }

  int loadStartOfWeek() => _prefs.getInt(_k(_keyStartOfWeek)) ?? 6;

  Future<void> saveStartOfWeek(int day) async {
    await _prefs.setInt(_k(_keyStartOfWeek), day);
    notifyListeners();
  }

  bool loadAutoDeleteOnce() => _prefs.getBool(_k(_keyAutoDeleteOnce)) ?? false;

  Future<void> saveAutoDeleteOnce(bool val) async {
    await _prefs.setBool(_k(_keyAutoDeleteOnce), val);
    notifyListeners();
  }

  int loadSnoozeMinutes() =>
      (_prefs.getInt(_k(_keySnoozeMinutes)) ?? 15).clamp(1, 240);

  Future<void> saveSnoozeMinutes(int minutes) async {
    await _prefs.setInt(_k(_keySnoozeMinutes), minutes.clamp(1, 240));
    notifyListeners();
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
    notifyListeners();
  }

  bool loadCompletionSound() => _prefs.getBool(_k(_keyCompletionSound)) ?? true;
  Future<void> saveCompletionSound(bool val) async {
    await _prefs.setBool(_k(_keyCompletionSound), val);
    notifyListeners();
  }

  bool loadAllDoneSound() => _prefs.getBool(_k(_keyAllDoneSound)) ?? true;
  Future<void> saveAllDoneSound(bool val) async {
    await _prefs.setBool(_k(_keyAllDoneSound), val);
    notifyListeners();
  }

  String loadCompletedHabitsDisplayMode() {
    final val = _prefs.getString(_k(_keyCompletedDisplayMode)) ?? 'bottom';
    if (val == 'hide') return 'bottom';
    return val;
  }

  Future<void> saveCompletedHabitsDisplayMode(String mode) async {
    await _prefs.setString(_k(_keyCompletedDisplayMode), mode);
    notifyListeners();
  }

  String loadHabitSortMode() {
    final val = _prefs.getString(_k(_keyHabitSortMode)) ?? 'period';
    if (val == 'color' || val == 'title') return 'period';
    return val;
  }

  Future<void> saveHabitSortMode(String mode) async {
    await _prefs.setString(_k(_keyHabitSortMode), mode);
    notifyListeners();
  }

  List<String> loadCustomHabitOrder() =>
      _prefs.getStringList(_k(_keyCustomHabitOrder)) ?? [];

  Future<void> saveCustomHabitOrder(List<String> ids) async {
    await _prefs.setStringList(_k(_keyCustomHabitOrder), ids);
    notifyListeners();
  }

  // --- Quotes ---

  bool loadQuotesEnabled() => _prefs.getBool(_k(_keyQuotesEnabled)) ?? true;
  Future<void> saveQuotesEnabled(bool val) async {
    await _prefs.setBool(_k(_keyQuotesEnabled), val);
    notifyListeners();
  }

  String? loadCustomQuote() => _prefs.getString(_k(_keyCustomQuote));
  Future<void> saveCustomQuote(String? text) async {
    if (text == null || text.trim().isEmpty) {
      await _prefs.remove(_k(_keyCustomQuote));
    } else {
      await _prefs.setString(_k(_keyCustomQuote), text.trim());
    }
    notifyListeners();
  }

  int? loadSelectedQuoteIndex() => _prefs.getInt(_k(_keySelectedQuoteIndex));
  Future<void> saveSelectedQuoteIndex(int? index) async {
    if (index == null) {
      await _prefs.remove(_k(_keySelectedQuoteIndex));
    } else {
      await _prefs.setInt(_k(_keySelectedQuoteIndex), index);
    }
    notifyListeners();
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
    notifyListeners();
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
    notifyListeners();
  }

  String resolveCategoryName(String categoryId) {
    final cats = loadFocusCategories();
    for (final c in cats) {
      if (c.id == categoryId) return c.name;
    }
    return 'محذوفة';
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

  Future<void> addFocusSession(FocusSession session) async {
    final sessions = loadFocusSessions();
    sessions.insert(0, session);
    await _prefs.setString(
      _k(_keyFocusSessions),
      jsonEncode(sessions.map((s) => s.toJson()).toList()),
    );
    notifyListeners();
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

  Future<void> recordFocusInterruption(String reason) async {
    final list = loadFocusInterruptions();
    list.insert(0, {
      'reason': reason,
      'timestampMs': DateTime.now().millisecondsSinceEpoch,
    });
    await _prefs.setString(_k(_keyFocusInterruptions), jsonEncode(list));
    notifyListeners();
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
  }

  Locale loadLocale() {
    final code = _prefs.getString(_keyLocale);
    if (code == 'en') return const Locale('en');
    return const Locale('ar');
  }

  Future<void> saveLocale(Locale locale) async {
    await _prefs.setString(_keyLocale, locale.languageCode);
  }

  MizanPaletteId loadPaletteId() {
    return MizanPaletteId.fromKey(_prefs.getString(_keyPaletteId));
  }

  Future<void> savePaletteId(MizanPaletteId id) async {
    await _prefs.setString(_keyPaletteId, id.name);
    notifyListeners();
  }
}
