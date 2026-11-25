import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/habit.dart';
import 'notification_service.dart';

class StorageService extends ChangeNotifier {
  static const String _keyHabits = 'mizan_habits_v4';
  static const String _keyThemeMode = 'mizan_theme_mode';
  static const String _keyLocale = 'mizan_locale';
  static const String _keyUserName = 'mizan_user_name';
  static const String _keyStartOfWeek = 'mizan_start_of_week'; // 6: Sat, 7: Sun, 1: Mon
  static const String _keyAutoDeleteOnce = 'mizan_auto_delete_once';
  static const String _keyGoogleEmail = 'mizan_google_email';

  // Customization Settings (Screenshot 3 - تخصيص أكثر)
  static const String _keyCompletedDisplayMode = 'mizan_completed_display_mode'; // 'bottom', 'hide', 'inline'
  static const String _keyHabitSortMode = 'mizan_habit_sort_mode'; // 'period', 'color', 'title'
  static const String _keyExtraJoy = 'mizan_extra_joy'; // Confetti
  static const String _keyCompletionSound = 'mizan_completion_sound';
  static const String _keyAllDoneSound = 'mizan_all_done_sound';

  // Pomodoro Preferences
  static const String _keyFocusMins = 'mizan_pomo_focus';
  static const String _keyShortBreakMins = 'mizan_pomo_short_break';
  static const String _keyLongBreakMins = 'mizan_pomo_long_break';

  final SharedPreferences _prefs;

  StorageService(this._prefs);

  static Future<StorageService> init() async {
    final prefs = await SharedPreferences.getInstance();
    return StorageService(prefs);
  }

  // --- Habits CRUD ---

  List<Habit> loadHabits() {
    final rawJson = _prefs.getString(_keyHabits);
    if (rawJson == null || rawJson.isEmpty) {
      final now = DateTime.now();
      final yesterday = Habit.formatDateKey(now.subtract(const Duration(days: 1)));
      final twoDaysAgo = Habit.formatDateKey(now.subtract(const Duration(days: 2)));
      final threeDaysAgo = Habit.formatDateKey(now.subtract(const Duration(days: 3)));

      final initialHabits = [
        Habit(
          id: 'h_hygiene',
          title: 'Morning Hygiene & Wellness',
          periods: [HabitPeriod.morning],
          frequencyType: FrequencyType.daily,
          colorValue: 0xFF4C6653, // Deep Olive
          iconCodePoint: Icons.clean_hands_rounded.codePoint,
          subSteps: [
            SubStep(id: 's1', title: 'Brush & Floss Teeth', completedDates: [yesterday]),
            SubStep(id: 's2', title: 'Warm Water Face Wash', completedDates: [yesterday, twoDaysAgo]),
            SubStep(id: 's3', title: '5-Minute Stretch & Breathe', completedDates: [yesterday]),
          ],
          completedDates: [yesterday, twoDaysAgo],
        ),
        Habit(
          id: 'h_water',
          title: 'Pure Hydration',
          periods: [HabitPeriod.morning, HabitPeriod.afternoon],
          frequencyType: FrequencyType.daily,
          colorValue: 0xFF3B7A84, // Twilight Teal
          iconCodePoint: Icons.water_drop_rounded.codePoint,
          isMeasurable: true,
          targetValue: 8,
          unit: 'glasses',
          dailyProgress: {
            Habit.todayKey: 5,
            yesterday: 8,
            twoDaysAgo: 7,
          },
          completedDates: [yesterday],
        ),
        Habit(
          id: 'h_reading',
          title: 'Wisdom & Literature Pages',
          periods: [HabitPeriod.afternoon, HabitPeriod.evening],
          frequencyType: FrequencyType.weeklyDays,
          specificWeekdays: [1, 2, 3, 4, 5, 6, 7],
          colorValue: 0xFF6F69AF, // StayFree Lavender
          iconCodePoint: Icons.menu_book_rounded.codePoint,
          isMeasurable: true,
          targetValue: 20,
          unit: 'pages',
          dailyProgress: {
            Habit.todayKey: 15,
            yesterday: 20,
          },
          completedDates: [yesterday, threeDaysAgo],
        ),
        Habit(
          id: 'h_audit',
          title: 'Audit Weekly Productivity',
          targetDate: now,
          periods: [HabitPeriod.evening],
          frequencyType: FrequencyType.once, // Once item
          colorValue: 0xFFC36644, // Clay
          iconCodePoint: Icons.task_alt_rounded.codePoint,
          completedDates: [],
        ),
      ];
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
    final rawList = habits.map((h) => h.toJson()).toList();
    final res = await _prefs.setString(_keyHabits, jsonEncode(rawList));
    notifyListeners();
    return res;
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
    await NotificationService.instance.scheduleHabitReminder(habit);
  }

  Future<void> deleteHabit(String id) async {
    final list = loadHabits();
    list.removeWhere((h) => h.id == id);
    await saveAllHabits(list);
    await NotificationService.instance.cancelHabitReminder(id);
  }

  Future<Habit?> toggleHabitForDate(String id, DateTime date) async {
    final list = loadHabits();
    final index = list.indexWhere((h) => h.id == id);
    if (index >= 0) {
      final habit = list[index];
      final updated = habit.toggleForDate(date);

      // Check auto-delete once items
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

  String loadUserName() {
    return _prefs.getString(_keyUserName) ?? 'Tariq';
  }

  Future<void> saveUserName(String name) async {
    await _prefs.setString(_keyUserName, name);
    notifyListeners();
  }

  int loadStartOfWeek() {
    return _prefs.getInt(_keyStartOfWeek) ?? 6; // Default Saturday (6) or Monday (1)
  }

  Future<void> saveStartOfWeek(int day) async {
    await _prefs.setInt(_keyStartOfWeek, day);
    notifyListeners();
  }

  bool loadAutoDeleteOnce() {
    return _prefs.getBool(_keyAutoDeleteOnce) ?? false;
  }

  Future<void> saveAutoDeleteOnce(bool val) async {
    await _prefs.setBool(_keyAutoDeleteOnce, val);
    notifyListeners();
  }

  String? loadGoogleAccountEmail() {
    return _prefs.getString(_keyGoogleEmail);
  }

  Future<void> saveGoogleAccountEmail(String? email) async {
    if (email == null) {
      await _prefs.remove(_keyGoogleEmail);
    } else {
      await _prefs.setString(_keyGoogleEmail, email);
    }
    notifyListeners();
  }

  // --- More Customization (تخصيص أكثر) Settings ---

  // 1. Extra Joy (Confetti visual effects)
  bool loadExtraJoy() => _prefs.getBool(_keyExtraJoy) ?? true;
  Future<void> saveExtraJoy(bool val) async {
    await _prefs.setBool(_keyExtraJoy, val);
    notifyListeners();
  }

  // 2. Completion Sound
  bool loadCompletionSound() => _prefs.getBool(_keyCompletionSound) ?? true;
  Future<void> saveCompletionSound(bool val) async {
    await _prefs.setBool(_keyCompletionSound, val);
    notifyListeners();
  }

  // 3. All-Done Sound
  bool loadAllDoneSound() => _prefs.getBool(_keyAllDoneSound) ?? true;
  Future<void> saveAllDoneSound(bool val) async {
    await _prefs.setBool(_keyAllDoneSound, val);
    notifyListeners();
  }

  // 4. Completed Habits Display Mode: 'bottom' (default), 'hide', 'inline'
  String loadCompletedHabitsDisplayMode() =>
      _prefs.getString(_keyCompletedDisplayMode) ?? 'bottom';
  Future<void> saveCompletedHabitsDisplayMode(String mode) async {
    await _prefs.setString(_keyCompletedDisplayMode, mode);
    notifyListeners();
  }

  // 5. Sort Habits By: 'period' (default), 'color', 'title'
  String loadHabitSortMode() => _prefs.getString(_keyHabitSortMode) ?? 'period';
  Future<void> saveHabitSortMode(String mode) async {
    await _prefs.setString(_keyHabitSortMode, mode);
    notifyListeners();
  }

  // --- Pomodoro Settings ---

  int loadFocusMinutes() => _prefs.getInt(_keyFocusMins) ?? 25;
  Future<void> saveFocusMinutes(int mins) => _prefs.setInt(_keyFocusMins, mins);

  int loadShortBreakMinutes() => _prefs.getInt(_keyShortBreakMins) ?? 5;
  Future<void> saveShortBreakMinutes(int mins) => _prefs.setInt(_keyShortBreakMins, mins);

  int loadLongBreakMinutes() => _prefs.getInt(_keyLongBreakMins) ?? 15;
  Future<void> saveLongBreakMinutes(int mins) => _prefs.setInt(_keyLongBreakMins, mins);

  // --- Theme Mode ---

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

  // --- Locale ---

  Locale loadLocale() {
    final code = _prefs.getString(_keyLocale);
    if (code == 'ar') return const Locale('ar');
    return const Locale('en');
  }

  Future<void> saveLocale(Locale locale) async {
    await _prefs.setString(_keyLocale, locale.languageCode);
  }
}
