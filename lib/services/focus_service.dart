import 'dart:async';
import 'package:flutter/material.dart';
import 'storage_service.dart';
import 'web_visibility/visibility_listener.dart';

enum PomodoroPhase {
  focus1,
  shortBreak1,
  focus2,
  shortBreak2,
  focus3,
  shortBreak3,
  focus4,
  longBreak;

  bool get isFocus =>
      this == PomodoroPhase.focus1 ||
      this == PomodoroPhase.focus2 ||
      this == PomodoroPhase.focus3 ||
      this == PomodoroPhase.focus4;

  int get sessionNumber {
    switch (this) {
      case PomodoroPhase.focus1:
      case PomodoroPhase.shortBreak1:
        return 1;
      case PomodoroPhase.focus2:
      case PomodoroPhase.shortBreak2:
        return 2;
      case PomodoroPhase.focus3:
      case PomodoroPhase.shortBreak3:
        return 3;
      case PomodoroPhase.focus4:
      case PomodoroPhase.longBreak:
        return 4;
    }
  }

  PomodoroPhase get next {
    const values = PomodoroPhase.values;
    final nextIndex = (index + 1) % values.length;
    return values[nextIndex];
  }
}

class FocusService extends ChangeNotifier with WidgetsBindingObserver {
  static FocusService? _instance;
  static FocusService getInstance(StorageService storageService) {
    _instance ??= FocusService._(storageService);
    return _instance!;
  }

  final StorageService storageService;
  Timer? _timer;
  WebVisibilityListener? _webVisibilityListener;

  PomodoroPhase _currentPhase = PomodoroPhase.focus1;
  int _focusMinutes = 25;
  int _shortBreakMinutes = 5;
  int _longBreakMinutes = 15;

  int _totalSeconds = 25 * 60;
  int _remainingSeconds = 25 * 60;
  bool _isRunning = false;
  bool _isDimmedMode = false;
  String? _linkedHabitId;

  DateTime? _leftAt;
  bool _sessionResetDueToLeave = false;
  int _returnedGraceSeconds = 0;
  bool _showGraceBanner = false;

  FocusService._(this.storageService) {
    WidgetsBinding.instance.addObserver(this);
    _webVisibilityListener = WebVisibilityListener.create(
      onHidden: _onBackgrounded,
      onVisible: _onForegrounded,
    );
    loadDurations();
    _resetToCurrentPhase();
  }

  // Getters
  PomodoroPhase get currentPhase => _currentPhase;
  int get focusMinutes => _focusMinutes;
  int get shortBreakMinutes => _shortBreakMinutes;
  int get longBreakMinutes => _longBreakMinutes;
  int get totalSeconds => _totalSeconds;
  int get remainingSeconds => _remainingSeconds;
  bool get isRunning => _isRunning;
  bool get isDimmedMode => _isDimmedMode;
  String? get linkedHabitId => _linkedHabitId;
  bool get sessionResetDueToLeave => _sessionResetDueToLeave;
  bool get showGraceBanner => _showGraceBanner;
  int get returnedGraceSeconds => _returnedGraceSeconds;

  double get progress => _totalSeconds > 0
      ? (_totalSeconds - _remainingSeconds) / _totalSeconds
      : 0.0;

  void loadDurations() {
    _focusMinutes = storageService.loadFocusMinutes();
    _shortBreakMinutes = storageService.loadShortBreakMinutes();
    _longBreakMinutes = storageService.loadLongBreakMinutes();
  }

  void _resetToCurrentPhase({bool resetToFirst = false}) {
    if (resetToFirst) {
      _currentPhase = PomodoroPhase.focus1;
    }
    int minutes;
    if (_currentPhase.isFocus) {
      minutes = _focusMinutes;
    } else if (_currentPhase == PomodoroPhase.longBreak) {
      minutes = _longBreakMinutes;
    } else {
      minutes = _shortBreakMinutes;
    }

    _totalSeconds = minutes * 60;
    _remainingSeconds = _totalSeconds;
    notifyListeners();
  }

  void startTimer() {
    if (_isRunning) return;

    _sessionResetDueToLeave = false;
    _showGraceBanner = false;
    _isRunning = true;
    _leftAt = null;

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingSeconds > 0) {
        _remainingSeconds--;
        notifyListeners();
      } else {
        _onPhaseFinished();
      }
    });

    notifyListeners();
  }

  void pauseTimer() {
    _timer?.cancel();
    _isRunning = false;
    _leftAt = null;
    notifyListeners();
  }

  void resetTimer() {
    _timer?.cancel();
    _isRunning = false;
    _sessionResetDueToLeave = false;
    _showGraceBanner = false;
    _leftAt = null;
    _resetToCurrentPhase();
  }

  void skipPhase() {
    _timer?.cancel();
    _isRunning = false;
    _sessionResetDueToLeave = false;
    _showGraceBanner = false;
    _leftAt = null;
    _currentPhase = _currentPhase.next;
    _resetToCurrentPhase();
  }

  void _onPhaseFinished() {
    _timer?.cancel();
    _isRunning = false;

    // Check linked habit
    if (_currentPhase.isFocus && _linkedHabitId != null) {
      storageService.toggleHabit(_linkedHabitId!);
    }

    notifyListeners();
  }

  void setNextPhase() {
    _currentPhase = _currentPhase.next;
    _resetToCurrentPhase();
  }

  void setLinkedHabitId(String? id) {
    _linkedHabitId = id;
    notifyListeners();
  }

  void toggleDimmedMode() {
    _isDimmedMode = !_isDimmedMode;
    notifyListeners();
  }

  void clearSessionResetFlag() {
    _sessionResetDueToLeave = false;
    _showGraceBanner = false;
    notifyListeners();
  }

  Future<void> updateDurations({
    required int focus,
    required int shortBreak,
    required int longBreak,
  }) async {
    _focusMinutes = focus;
    _shortBreakMinutes = shortBreak;
    _longBreakMinutes = longBreak;

    await storageService.saveFocusMinutes(focus);
    await storageService.saveShortBreakMinutes(shortBreak);
    await storageService.saveLongBreakMinutes(longBreak);

    if (!_isRunning) {
      _resetToCurrentPhase();
    }
    notifyListeners();
  }

  // --- Strict 5-Second Grace Exit Logic ---

  void _onBackgrounded() {
    if (_isRunning && _currentPhase.isFocus) {
      _leftAt = DateTime.now();
    }
  }

  void _onForegrounded() {
    if (_isRunning && _currentPhase.isFocus && _leftAt != null) {
      final elapsed = DateTime.now().difference(_leftAt!).inSeconds;
      _leftAt = null;

      if (elapsed >= 5) {
        // STRICT RESET: left for 5 seconds or more!
        // Completely RESET timer back to the beginning of the current session
        _timer?.cancel();
        _isRunning = false;
        _remainingSeconds = _totalSeconds;
        _sessionResetDueToLeave = true;
        _showGraceBanner = false;
        notifyListeners();
      } else {
        // Returned within 5 seconds grace period
        _returnedGraceSeconds = elapsed;
        _showGraceBanner = true;
        notifyListeners();
        // Hide grace banner after 3 seconds
        Future.delayed(const Duration(seconds: 3), () {
          _showGraceBanner = false;
          notifyListeners();
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _onBackgrounded();
    } else if (state == AppLifecycleState.resumed) {
      _onForegrounded();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _webVisibilityListener?.dispose();
    _timer?.cancel();
    super.dispose();
  }
}
