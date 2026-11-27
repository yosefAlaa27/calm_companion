import 'dart:async';
import 'package:flutter/material.dart';
import '../models/focus_category.dart';
import '../models/focus_session.dart';
import '../models/focus_settings.dart';
import 'notification_service.dart';
import 'sound/sound_service.dart';
import 'storage_service.dart';

typedef ClockNow = DateTime Function();
typedef SoundCallback = Future<void> Function();
typedef NotifyCallback = Future<void> Function({required String title, required String body});

class FocusController extends ChangeNotifier {
  final StorageService storageService;
  final ClockNow _now;
  final SoundCallback _playChime;
  final NotifyCallback _notifyComplete;

  Timer? _ticker;
  late FocusSettings _settings;
  late List<FocusCategory> _categories;
  String _selectedCategoryId = 'cat_study';

  FocusPhaseType _phaseType = FocusPhaseType.focus;
  int _cycleIndex = 0; // 0..(sessionsBeforeLongBreak - 1)
  int _plannedSec = 25 * 60;

  bool _isRunning = false;
  DateTime? _startedAt;
  DateTime? _pausedAt;
  int _accumulatedPausedMs = 0;
  bool _zeroAlertPlayed = false;

  FocusController(
    this.storageService, {
    ClockNow? clock,
    SoundCallback? playChime,
    NotifyCallback? notifyComplete,
  })  : _now = clock ?? DateTime.now,
        _playChime = playChime ?? (() => SoundService().playHabitCompletionSound()),
        _notifyComplete =
            notifyComplete ?? NotificationService.instance.showTimerCompleteNotification {
    _loadFromStorage();
    storageService.addListener(_onStorageUpdated);
  }

  void _onStorageUpdated() {
    _settings = storageService.loadFocusSettings();
    _categories = storageService.loadFocusCategories();
    if (_categories.isNotEmpty &&
        !_categories.any((c) => c.id == _selectedCategoryId)) {
      _selectedCategoryId = _categories.first.id;
    }
    notifyListeners();
  }

  void _loadFromStorage() {
    _settings = storageService.loadFocusSettings();
    _categories = storageService.loadFocusCategories();
    if (_categories.isNotEmpty) {
      _selectedCategoryId = _categories.first.id;
    }

    final saved = storageService.loadFocusRunningState();
    if (saved != null) {
      _phaseType = FocusPhaseType.fromKey(saved['phaseType'] as String?);
      _cycleIndex = (saved['cycleIndex'] as num?)?.toInt() ?? 0;
      _selectedCategoryId =
          saved['categoryId'] as String? ?? _selectedCategoryId;
      _plannedSec = (saved['plannedSec'] as num?)?.toInt() ?? _plannedForPhase(_phaseType);
      _isRunning = saved['isRunning'] as bool? ?? false;
      _accumulatedPausedMs = (saved['accumulatedPausedMs'] as num?)?.toInt() ?? 0;
      _zeroAlertPlayed = saved['zeroAlertPlayed'] as bool? ?? false;

      final startedMs = (saved['startedAtMs'] as num?)?.toInt();
      final pausedMs = (saved['pausedAtMs'] as num?)?.toInt();
      _startedAt = startedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(startedMs)
          : null;
      _pausedAt = pausedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(pausedMs)
          : null;

      if (_isRunning && _startedAt != null) {
        _startTicker();
        _evaluateTick();
      }
    } else {
      _plannedSec = _plannedForPhase(_phaseType);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    storageService.removeListener(_onStorageUpdated);
    super.dispose();
  }

  // --- Getters ---

  FocusSettings get settings => _settings;
  List<FocusCategory> get categories => List.unmodifiable(_categories);
  String get selectedCategoryId => _selectedCategoryId;
  String get selectedCategoryName =>
      storageService.resolveCategoryName(_selectedCategoryId);
  FocusPhaseType get phaseType => _phaseType;
  int get cycleIndex => _cycleIndex;
  int get plannedSec => _plannedSec;
  bool get isRunning => _isRunning;
  bool get hasStarted => _startedAt != null;

  int get elapsedSec {
    if (_startedAt == null) return 0;
    final refTime = _isRunning ? _now() : (_pausedAt ?? _now());
    final totalMs = refTime.difference(_startedAt!).inMilliseconds - _accumulatedPausedMs;
    if (totalMs <= 0) return 0;
    return totalMs ~/ 1000;
  }

  int get remainingSec {
    final rem = _plannedSec - elapsedSec;
    return rem > 0 ? rem : 0;
  }

  int get overtimeSec {
    final over = elapsedSec - _plannedSec;
    return over > 0 ? over : 0;
  }

  bool get isInOvertime => _startedAt != null && elapsedSec >= _plannedSec;

  double get progress {
    if (_plannedSec <= 0) return 0.0;
    return (elapsedSec / _plannedSec).clamp(0.0, 1.0);
  }

  String get formattedTime {
    if (isInOvertime) {
      final over = overtimeSec;
      final m = (over ~/ 60).toString().padLeft(2, '0');
      final s = (over % 60).toString().padLeft(2, '0');
      return '+$m:$s';
    }
    final rem = remainingSec;
    final m = (rem ~/ 60).toString().padLeft(2, '0');
    final s = (rem % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  int _plannedForPhase(FocusPhaseType phase) {
    switch (phase) {
      case FocusPhaseType.focus:
        return _settings.focusMin * 60;
      case FocusPhaseType.shortBreak:
        return _settings.shortBreakMin * 60;
      case FocusPhaseType.longBreak:
        return _settings.longBreakMin * 60;
    }
  }

  // --- Controls ---

  void start() {
    if (_isRunning) return;
    final now = _now();
    if (_startedAt == null) {
      _startedAt = now;
      _accumulatedPausedMs = 0;
      _zeroAlertPlayed = false;
      _plannedSec = _plannedForPhase(_phaseType);
    } else if (_pausedAt != null) {
      _accumulatedPausedMs += now.difference(_pausedAt!).inMilliseconds;
      _pausedAt = null;
    }
    _isRunning = true;
    _startTicker();
    _persistRunningState();
    notifyListeners();
  }

  void pause() {
    if (!_isRunning) return;
    _isRunning = false;
    _pausedAt = _now();
    _ticker?.cancel();
    _persistRunningState();
    notifyListeners();
  }

  void reset() {
    _ticker?.cancel();
    _isRunning = false;
    _startedAt = null;
    _pausedAt = null;
    _accumulatedPausedMs = 0;
    _zeroAlertPlayed = false;
    _plannedSec = _plannedForPhase(_phaseType);
    storageService.clearFocusRunningState();
    notifyListeners();
  }

  Future<void> advanceToNextPhase({bool autoStart = true}) async {
    await _logCurrentSessionIfEligible();
    _moveToNextPhaseInternal();
    if (autoStart) {
      _startedAt = _now();
      _pausedAt = null;
      _accumulatedPausedMs = 0;
      _zeroAlertPlayed = false;
      _isRunning = true;
      _startTicker();
      await _persistRunningState();
    } else {
      _isRunning = false;
      _startedAt = null;
      _pausedAt = null;
      _accumulatedPausedMs = 0;
      _zeroAlertPlayed = false;
      _ticker?.cancel();
      await storageService.clearFocusRunningState();
    }
    notifyListeners();
  }

  void selectCategory(String categoryId) {
    _selectedCategoryId = categoryId;
    _persistRunningState();
    notifyListeners();
  }

  Future<void> updateSettings(FocusSettings newSettings) async {
    _settings = newSettings;
    await storageService.saveFocusSettings(newSettings);
    if (_startedAt == null) {
      _plannedSec = _plannedForPhase(_phaseType);
    }
    notifyListeners();
  }

  // --- Category CRUD ---

  Future<void> addCategory(String name, {int colorValue = 0xFF5B4BDB}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final list = List<FocusCategory>.from(_categories);
    final newCat = FocusCategory(
      id: 'cat_${_now().millisecondsSinceEpoch}',
      name: trimmed,
      colorValue: colorValue,
    );
    list.add(newCat);
    _categories = list;
    await storageService.saveFocusCategories(list);
    notifyListeners();
  }

  Future<void> renameCategory(String id, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final list = _categories
        .map((c) => c.id == id ? c.copyWith(name: trimmed) : c)
        .toList();
    _categories = list;
    await storageService.saveFocusCategories(list);
    notifyListeners();
  }

  Future<void> deleteCategory(String id) async {
    final list = _categories.where((c) => c.id != id).toList();
    _categories = list;
    if (_selectedCategoryId == id && list.isNotEmpty) {
      _selectedCategoryId = list.first.id;
    }
    await storageService.saveFocusCategories(list);
    notifyListeners();
  }

  // --- Internal Ticker & Lifecycle ---

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _evaluateTick());
  }

  void _evaluateTick() {
    if (!_isRunning || _startedAt == null) return;
    final elapsed = elapsedSec;
    if (elapsed >= _plannedSec) {
      if (_settings.autoTransition) {
        // Log completed session and immediately start next phase
        _handleAutoTransition();
        return;
      } else if (!_zeroAlertPlayed) {
        _zeroAlertPlayed = true;
        _triggerZeroReachedFeedback();
        _persistRunningState();
      }
    }
    notifyListeners();
  }

  Future<void> _handleAutoTransition() async {
    final actual = _plannedSec;
    if (actual >= 10 && _startedAt != null) {
      await storageService.addFocusSession(
        FocusSession(
          id: _now().millisecondsSinceEpoch.toString(),
          categoryId: _selectedCategoryId,
          phaseType: _phaseType,
          plannedSec: _plannedSec,
          actualSec: actual,
          overtimeSec: 0,
          startedAt: _startedAt!,
          completed: true,
        ),
      );
    }
    _triggerZeroReachedFeedback();
    _moveToNextPhaseInternal();
    _startedAt = _now();
    _pausedAt = null;
    _accumulatedPausedMs = 0;
    _zeroAlertPlayed = false;
    _isRunning = true;
    await _persistRunningState();
    notifyListeners();
  }

  void _triggerZeroReachedFeedback() {
    if (_settings.soundsEnabled) {
      _playChime();
    }
    _notifyComplete(
      title: _phaseType == FocusPhaseType.focus
          ? 'انتهت جلسة التركيز'
          : 'انتهت الاستراحة',
      body: 'Mizan 360 • حان وقت الانتقال للفترة التالية',
    );
  }

  Future<void> _logCurrentSessionIfEligible() async {
    if (_startedAt == null) return;
    final elapsed = elapsedSec;
    if (elapsed < 10) return; // Discard sessions shorter than 10s
    final completed = elapsed >= _plannedSec;
    final over = completed ? (elapsed - _plannedSec) : 0;

    await storageService.addFocusSession(
      FocusSession(
        id: _now().millisecondsSinceEpoch.toString(),
        categoryId: _selectedCategoryId,
        phaseType: _phaseType,
        plannedSec: _plannedSec,
        actualSec: elapsed,
        overtimeSec: over,
        startedAt: _startedAt!,
        completed: completed,
      ),
    );
  }

  void _moveToNextPhaseInternal() {
    if (_phaseType == FocusPhaseType.focus) {
      if (_cycleIndex + 1 >= _settings.sessionsBeforeLongBreak) {
        _phaseType = FocusPhaseType.longBreak;
      } else {
        _phaseType = FocusPhaseType.shortBreak;
      }
    } else if (_phaseType == FocusPhaseType.shortBreak) {
      _cycleIndex = (_cycleIndex + 1) % _settings.sessionsBeforeLongBreak;
      _phaseType = FocusPhaseType.focus;
    } else {
      // longBreak -> back to Focus 1
      _cycleIndex = 0;
      _phaseType = FocusPhaseType.focus;
    }
    _plannedSec = _plannedForPhase(_phaseType);
  }

  Future<void> _persistRunningState() async {
    await storageService.saveFocusRunningState({
      'phaseType': _phaseType.name,
      'cycleIndex': _cycleIndex,
      'categoryId': _selectedCategoryId,
      'plannedSec': _plannedSec,
      'isRunning': _isRunning,
      'startedAtMs': _startedAt?.millisecondsSinceEpoch,
      'pausedAtMs': _pausedAt?.millisecondsSinceEpoch,
      'accumulatedPausedMs': _accumulatedPausedMs,
      'zeroAlertPlayed': _zeroAlertPlayed,
    });
  }
}
