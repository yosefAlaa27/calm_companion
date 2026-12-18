import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/focus_category.dart';
import '../models/focus_session.dart';
import '../models/focus_settings.dart';
import 'focus_strictness_drivers.dart';
import 'notification_service.dart';
import 'sound/focus_ambient_player.dart';
import 'sound/sound_service.dart';
import 'storage_service.dart';

typedef ClockNow = DateTime Function();
typedef SoundCallback = Future<void> Function();
typedef NotifyCallback = Future<void> Function({
  required String title,
  required String body,
});
typedef ScheduleFocusEndCallback = Future<void> Function({
  required String title,
  required String body,
  required DateTime scheduledAt,
});
typedef VoidAsyncCallback = Future<void> Function();

enum FaceDownState {
  idle,
  waitingForFaceDown,
  running,
  warning,
}

class FocusController extends ChangeNotifier with WidgetsBindingObserver {
  static const double faceDownZThreshold = -8.5;
  static const Duration faceDownHoldDuration = Duration(seconds: 1);
  static const Duration faceUpDebounceDuration = Duration(milliseconds: 300);
  static const Duration leaveGraceDuration = Duration(seconds: 5);
  static const MethodChannel _focusChannel =
      MethodChannel('com.calmdaily.mizan/focus');

  final StorageService storageService;
  final ClockNow _now;
  final SoundCallback _playChime;
  final NotifyCallback _notifyComplete;
  final ScheduleFocusEndCallback _scheduleFocusEnd;
  final VoidAsyncCallback _cancelFocusEnd;
  final NotifyCallback _showStayInAppWarning;
  final VoidAsyncCallback _cancelStayInAppWarning;
  final AccelerometerSource _accelerometer;
  final WakelockDriver _wakelock;
  final HapticBeepDriver _hapticBeep;

  Timer? _ticker;
  Timer? _faceDownDebounceTimer;
  Timer? _faceUpDebounceTimer;
  Timer? _warningTimer;
  StreamSubscription<AccelerometerSample>? _accelSub;

  late FocusSettings _settings;
  late List<FocusCategory> _categories;
  String _selectedCategoryId = 'cat_study';

  FocusPhaseType _phaseType = FocusPhaseType.focus;
  int _cycleIndex = 0; // 0..(sessionsBeforeLongBreak - 1)
  int _plannedSec = 25 * 60;

  bool _isRunning = false;
  DateTime? _startedAt;
  DateTime? _pausedAt;
  DateTime? _leftAt;
  int _accumulatedPausedMs = 0;
  bool _zeroAlertPlayed = false;

  FaceDownState _faceDownState = FaceDownState.idle;
  DateTime? _faceDownSince;
  DateTime? _faceUpSince;
  int _warningRemainingSec = 5;
  bool _simulatedFaceDown = false;
  String? _lastResetMessage;
  String? _failedReason;
  int? _failedAwaySec;

  FocusController(
    this.storageService, {
    ClockNow? clock,
    SoundCallback? playChime,
    NotifyCallback? notifyComplete,
    ScheduleFocusEndCallback? scheduleFocusEnd,
    VoidAsyncCallback? cancelFocusEnd,
    NotifyCallback? showStayInAppWarning,
    VoidAsyncCallback? cancelStayInAppWarning,
    AccelerometerSource? accelerometer,
    WakelockDriver? wakelock,
    HapticBeepDriver? hapticBeep,
  })  : _now = clock ?? DateTime.now,
        _playChime =
            playChime ?? (() => SoundService().playHabitCompletionSound()),
        _notifyComplete = notifyComplete ??
            NotificationService.instance.showTimerCompleteNotification,
        _scheduleFocusEnd = scheduleFocusEnd ??
            NotificationService.instance.scheduleFocusEndNotification,
        _cancelFocusEnd = cancelFocusEnd ??
            NotificationService.instance.cancelFocusEndNotification,
        _showStayInAppWarning = showStayInAppWarning ??
            NotificationService.instance.showStayInAppWarningNotification,
        _cancelStayInAppWarning = cancelStayInAppWarning ??
            NotificationService.instance.cancelStayInAppWarningNotification,
        _accelerometer = accelerometer ?? SensorsPlusAccelerometerSource(),
        _wakelock = wakelock ?? WakelockPlusDriver(),
        _hapticBeep = hapticBeep ?? PlatformHapticBeepDriver() {
    WidgetsBinding.instance.addObserver(this);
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
      _plannedSec =
          (saved['plannedSec'] as num?)?.toInt() ?? _plannedForPhase(_phaseType);
      _isRunning = saved['isRunning'] as bool? ?? false;
      _accumulatedPausedMs =
          (saved['accumulatedPausedMs'] as num?)?.toInt() ?? 0;
      _zeroAlertPlayed = saved['zeroAlertPlayed'] as bool? ?? false;

      final startedMs = (saved['startedAtMs'] as num?)?.toInt();
      final pausedMs = (saved['pausedAtMs'] as num?)?.toInt();
      final leftAtMs = (saved['leftAtMs'] as num?)?.toInt();
      _startedAt = startedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(startedMs)
          : null;
      _pausedAt = pausedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(pausedMs)
          : null;
      _leftAt = leftAtMs != null
          ? DateTime.fromMillisecondsSinceEpoch(leftAtMs)
          : null;

      if (_isRunning && _leftAt != null && isStrictModeActive) {
        final away = _now().difference(_leftAt!);
        _leftAt = null;
        if (away > leaveGraceDuration) {
          _resetDueToInterruption(
            reason: 'left_app',
            awaySeconds: away.inSeconds,
          );
          return;
        }
      }

      if (_isRunning && isStrictModeActive) {
        // App was killed/swiped away while a strict-mode focus session was active
        _resetDueToInterruption(reason: 'killed');
        return;
      }

      if (_isRunning && _startedAt != null) {
        if (_phaseType == FocusPhaseType.focus &&
            _settings.strictMode == FocusStrictMode.faceDown) {
          _faceDownState = FaceDownState.running;
          _subscribeAccelerometer();
        }
        _startTicker();
        _syncWakelock();
        _nativeStartService();
        _evaluateTick();
      }
    } else {
      _plannedSec = _plannedForPhase(_phaseType);
    }
    _checkNativeFailureOnResumeOrLaunch();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _faceDownDebounceTimer?.cancel();
    _faceUpDebounceTimer?.cancel();
    _warningTimer?.cancel();
    _accelSub?.cancel();
    FocusAmbientPlayer.instance.stopLoop();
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

  bool get isFocusPhase => _phaseType == FocusPhaseType.focus;
  bool get isStrictModeActive =>
      isFocusPhase &&
      (_settings.strictMode == FocusStrictMode.stayInApp ||
          _settings.strictMode == FocusStrictMode.faceDown);

  FaceDownState get faceDownState => _faceDownState;
  int get warningRemainingSec => _warningRemainingSec;
  bool get isAccelerometerSupported => _accelerometer.isSupported;
  bool get simulatedFaceDown => _simulatedFaceDown;
  String? get lastResetMessage => _lastResetMessage;
  bool get isFailed => _failedReason != null;
  String? get failedReason => _failedReason;
  int? get failedAwaySec => _failedAwaySec;

  void dismissFailure() {
    if (_failedReason != null || _lastResetMessage != null) {
      _failedReason = null;
      _failedAwaySec = null;
      _lastResetMessage = null;
      notifyListeners();
    }
  }

  int get interruptionsCount =>
      storageService.loadFocusInterruptions().length;

  int interruptionsByReason(String reason) => storageService
      .loadFocusInterruptions()
      .where((e) => e['reason'] == reason)
      .length;

  void clearLastResetMessage() {
    if (_lastResetMessage != null) {
      _lastResetMessage = null;
      notifyListeners();
    }
  }

  int get elapsedSec {
    if (_startedAt == null) return 0;
    final refTime = _isRunning ? _now() : (_pausedAt ?? _now());
    final totalMs =
        refTime.difference(_startedAt!).inMilliseconds - _accumulatedPausedMs;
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

  // --- App Lifecycle (Stay-in-app) ---

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      // Ignore notification shade, permission dialogs, etc.
      return;
    }

    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      if (_isRunning && isStrictModeActive) {
        _leftAt = _now();
        _persistRunningState();
        _nativeScheduleLeaveCheck(leaveGraceDuration);
        final isEn = storageService.loadLocale().languageCode == 'en';
        _showStayInAppWarning(
          title: isEn ? 'Focus warning' : 'تنبيه التركيز',
          body: isEn
              ? 'Return to the app within 5 seconds or the session will fail'
              : 'ارجع للتطبيق خلال 5 ثوانٍ وإلا ستفشل الجلسة',
        );
      }
      return;
    }

    if (state == AppLifecycleState.resumed) {
      _cancelStayInAppWarning();
      _nativeCancelLeaveCheck();
      _checkNativeFailureOnResumeOrLaunch();
      if (_leftAt != null) {
        final away = _now().difference(_leftAt!);
        _leftAt = null;
        if (_isRunning && isStrictModeActive && away > leaveGraceDuration) {
          _resetDueToInterruption(
            reason: 'left_app',
            awaySeconds: away.inSeconds,
          );
          return;
        }
        _persistRunningState();
      }
    }
  }

  // --- Controls ---

  void start() {
    if (_isRunning) return;
    _lastResetMessage = null;
    _failedReason = null;
    _failedAwaySec = null;

    if (isFocusPhase && _settings.strictMode == FocusStrictMode.faceDown) {
      if (_faceDownState == FaceDownState.idle) {
        _faceDownState = FaceDownState.waitingForFaceDown;
        _faceDownSince = null;
        _faceUpSince = null;
        _subscribeAccelerometer();
        _syncWakelock();
        _nativeStartService();
        if (_simulatedFaceDown) {
          _processAccelerometerSample(const AccelerometerSample(0, 0, -9.8));
        }
        notifyListeners();
        return;
      }
    }

    _startTimerInternal();
  }

  void _startTimerInternal() {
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
    if (isFocusPhase && _settings.strictMode == FocusStrictMode.faceDown) {
      _faceDownState = FaceDownState.running;
    }
    _startTicker();
    _syncWakelock();
    _nativeStartService();
    _scheduleFlexibleEndIfNeeded();
    _persistRunningState();
    notifyListeners();
  }

  void pause() {
    if (!_isRunning && _faceDownState == FaceDownState.idle) return;
    _isRunning = false;
    _pausedAt = _now();
    _ticker?.cancel();
    _warningTimer?.cancel();
    _faceDownDebounceTimer?.cancel();
    _faceUpDebounceTimer?.cancel();
    _accelSub?.cancel();
    _accelSub = null;
    if (_faceDownState != FaceDownState.idle) {
      _faceDownState = FaceDownState.idle;
    }
    _cancelFocusEnd();
    _nativeStopService();
    _syncWakelock();
    _persistRunningState();
    notifyListeners();
  }

  void reset() {
    _ticker?.cancel();
    _warningTimer?.cancel();
    _faceDownDebounceTimer?.cancel();
    _faceUpDebounceTimer?.cancel();
    _accelSub?.cancel();
    _accelSub = null;
    _isRunning = false;
    _startedAt = null;
    _pausedAt = null;
    _leftAt = null;
    _accumulatedPausedMs = 0;
    _zeroAlertPlayed = false;
    _faceDownState = FaceDownState.idle;
    _faceDownSince = null;
    _faceUpSince = null;
    _warningRemainingSec = 5;
    _plannedSec = _plannedForPhase(_phaseType);
    _cancelFocusEnd();
    _cancelStayInAppWarning();
    _nativeStopService();
    _syncWakelock();
    storageService.clearFocusRunningState();
    notifyListeners();
  }

  void _resetDueToInterruption({
    required String reason,
    int? awaySeconds,
  }) {
    final keepWaiting = reason == 'lifted' &&
        isFocusPhase &&
        _settings.strictMode == FocusStrictMode.faceDown;

    _ticker?.cancel();
    _warningTimer?.cancel();
    _faceDownDebounceTimer?.cancel();
    _faceUpDebounceTimer?.cancel();
    _isRunning = false;
    _startedAt = null;
    _pausedAt = null;
    _leftAt = null;
    _accumulatedPausedMs = 0;
    _zeroAlertPlayed = false;
    _faceDownSince = null;
    _faceUpSince = null;
    _warningRemainingSec = 5;
    _plannedSec = _plannedForPhase(_phaseType);
    _cancelFocusEnd();
    _cancelStayInAppWarning();

    if (keepWaiting) {
      _faceDownState = FaceDownState.waitingForFaceDown;
    } else {
      _accelSub?.cancel();
      _accelSub = null;
      _faceDownState = FaceDownState.idle;
    }

    _failedReason = reason;
    _failedAwaySec = awaySeconds;
    if (reason == 'left_app' && awaySeconds != null) {
      _lastResetMessage =
          'فشلت الجلسة لأنك غادرت التطبيق $awaySeconds ثانية';
    } else if (reason == 'lifted') {
      _lastResetMessage = 'فشلت الجلسة لأنك رفعت الهاتف لأكثر من 5 ثوانٍ';
    } else if (reason == 'killed') {
      _lastResetMessage = 'فشلت الجلسة لأنه تم إغلاق التطبيق أثناء الوضع الصارم';
    }

    _nativeStopService();
    storageService.clearFocusRunningState();
    storageService.recordFocusInterruption(reason);
    _syncWakelock();
    notifyListeners();
  }

  Future<void> advanceToNextPhase({bool autoStart = true}) async {
    await _logCurrentSessionIfEligible();
    _moveToNextPhaseInternal();
    _warningTimer?.cancel();
    _faceDownDebounceTimer?.cancel();
    _faceUpDebounceTimer?.cancel();
    _faceDownState = FaceDownState.idle;
    _accelSub?.cancel();
    _accelSub = null;
    _leftAt = null;

    if (autoStart) {
      if (isFocusPhase && _settings.strictMode == FocusStrictMode.faceDown) {
        _isRunning = false;
        _startedAt = null;
        _pausedAt = null;
        _accumulatedPausedMs = 0;
        _zeroAlertPlayed = false;
        _ticker?.cancel();
        _faceDownState = FaceDownState.waitingForFaceDown;
        _subscribeAccelerometer();
        await storageService.clearFocusRunningState();
      } else {
        _startedAt = _now();
        _pausedAt = null;
        _accumulatedPausedMs = 0;
        _zeroAlertPlayed = false;
        _isRunning = true;
        _startTicker();
        _scheduleFlexibleEndIfNeeded();
        await _persistRunningState();
      }
    } else {
      _isRunning = false;
      _startedAt = null;
      _pausedAt = null;
      _accumulatedPausedMs = 0;
      _zeroAlertPlayed = false;
      _ticker?.cancel();
      _cancelFocusEnd();
      await storageService.clearFocusRunningState();
    }
    _syncWakelock();
    notifyListeners();
  }

  void selectCategory(String categoryId) {
    _selectedCategoryId = categoryId;
    _persistRunningState();
    notifyListeners();
  }

  Future<void> changeStrictMode(FocusStrictMode mode) async {
    if (_settings.strictMode == mode) return;
    if (isFocusPhase && (hasStarted || _faceDownState != FaceDownState.idle)) {
      reset();
    }
    await updateSettings(_settings.copyWith(strictMode: mode));
  }

  Future<void> updateSettings(FocusSettings newSettings) async {
    _settings = newSettings;
    await storageService.saveFocusSettings(newSettings);
    if (_startedAt == null) {
      _plannedSec = _plannedForPhase(_phaseType);
    }
    _syncWakelock();
    notifyListeners();
  }

  // --- Face-Down Sensor State Machine ---

  void setSimulatedFaceDown(bool faceDown) {
    _simulatedFaceDown = faceDown;
    if (isFocusPhase &&
        _settings.strictMode == FocusStrictMode.faceDown &&
        _faceDownState != FaceDownState.idle) {
      _processAccelerometerSample(
        AccelerometerSample(0, 0, faceDown ? -9.8 : 9.8),
      );
    } else {
      notifyListeners();
    }
  }

  void _subscribeAccelerometer() {
    _accelSub?.cancel();
    if (!_accelerometer.isSupported) return;
    _accelSub = _accelerometer.stream.listen(_processAccelerometerSample);
  }

  void _processAccelerometerSample(AccelerometerSample sample) {
    if (!isFocusPhase || _settings.strictMode != FocusStrictMode.faceDown) {
      return;
    }

    final isFaceDown = sample.z < faceDownZThreshold;

    if (_faceDownState == FaceDownState.waitingForFaceDown) {
      if (isFaceDown) {
        _faceUpSince = null;
        _faceDownSince ??= _now();
        final held = _now().difference(_faceDownSince!);
        if (held >= faceDownHoldDuration) {
          _faceDownDebounceTimer?.cancel();
          _startTimerInternal();
        } else {
          _faceDownDebounceTimer?.cancel();
          _faceDownDebounceTimer = Timer(
            faceDownHoldDuration - held,
            () {
              if (_faceDownState == FaceDownState.waitingForFaceDown &&
                  _faceDownSince != null) {
                _startTimerInternal();
              }
            },
          );
        }
      } else {
        _faceDownSince = null;
        _faceDownDebounceTimer?.cancel();
      }
      return;
    }

    if (_faceDownState == FaceDownState.running) {
      if (!isFaceDown) {
        _faceUpSince ??= _now();
        final liftedFor = _now().difference(_faceUpSince!);
        if (liftedFor >= faceUpDebounceDuration) {
          _faceUpDebounceTimer?.cancel();
          _enterFaceDownWarning();
        } else {
          _faceUpDebounceTimer?.cancel();
          _faceUpDebounceTimer = Timer(
            faceUpDebounceDuration - liftedFor,
            () {
              if (_faceDownState == FaceDownState.running &&
                  _faceUpSince != null) {
                _enterFaceDownWarning();
              }
            },
          );
        }
      } else {
        _faceUpSince = null;
        _faceUpDebounceTimer?.cancel();
      }
      return;
    }

    if (_faceDownState == FaceDownState.warning) {
      if (isFaceDown) {
        _warningTimer?.cancel();
        _faceUpSince = null;
        _warningRemainingSec = 5;
        _faceDownState = FaceDownState.running;
        notifyListeners();
      }
    }
  }

  void _enterFaceDownWarning() {
    _faceDownState = FaceDownState.warning;
    _warningRemainingSec = 5;
    _hapticBeep.vibrateWarning();
    _hapticBeep.playWarningBeep();
    notifyListeners();

    _warningTimer?.cancel();
    _warningTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_faceDownState != FaceDownState.warning) {
        _warningTimer?.cancel();
        return;
      }
      _warningRemainingSec--;
      if (_warningRemainingSec <= 0) {
        _warningTimer?.cancel();
        _resetDueToInterruption(reason: 'lifted');
      } else {
        _hapticBeep.vibrateWarning();
        _hapticBeep.playWarningBeep();
        notifyListeners();
      }
    });
  }

  void _syncWakelock() {
    final shouldKeepOn = (_isRunning &&
            _settings.strictMode == FocusStrictMode.flexible &&
            _settings.keepScreenOnInFlexible) ||
        (isFocusPhase &&
            _settings.strictMode == FocusStrictMode.faceDown &&
            _faceDownState != FaceDownState.idle);
    _wakelock.setEnabled(shouldKeepOn);
    _syncAmbientSound();
  }

  void _syncAmbientSound() {
    final shouldPlay = _isRunning &&
        !isFailed &&
        _settings.ambientSoundId != FocusAmbientCatalog.noneId;
    if (shouldPlay) {
      FocusAmbientPlayer.instance.playLoop(
        _settings.ambientSoundId,
        volume: _settings.ambientVolume,
      );
    } else {
      FocusAmbientPlayer.instance.stopLoop();
    }
  }

  void _scheduleFlexibleEndIfNeeded() {
    if (_settings.strictMode != FocusStrictMode.flexible) return;
    if (isInOvertime || remainingSec <= 0) return;
    final isEn = storageService.loadLocale().languageCode == 'en';
    _scheduleFocusEnd(
      title: _phaseType == FocusPhaseType.focus
          ? (isEn ? 'Focus session complete' : 'انتهت جلسة التركيز')
          : (isEn ? 'Break complete' : 'انتهت الاستراحة'),
      body: isEn
          ? 'Mizan 360 • Ready for the next phase'
          : 'ميزان 360 • حان وقت الانتقال للفترة التالية',
      scheduledAt: _now().add(Duration(seconds: remainingSec)),
    );
  }

  // --- Category CRUD ---

  Future<FocusCategory?> addCategory(String name, {int colorValue = 0xFF5B4BDB}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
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
    return newCat;
  }

  Future<void> renameCategory(String id, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final list = _categories
        .map((c) => c.id == id ? c.copyWith(name: trimmed, clearDefaultKey: true) : c)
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
          categoryId:
              _selectedCategoryId.isEmpty ? 'uncategorized' : _selectedCategoryId,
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
    final isEn = storageService.loadLocale().languageCode == 'en';
    _notifyComplete(
      title: _phaseType == FocusPhaseType.focus
          ? (isEn ? 'Focus session complete' : 'انتهت جلسة التركيز')
          : (isEn ? 'Break complete' : 'انتهت الاستراحة'),
      body: isEn
          ? 'Mizan 360 • Ready for the next phase'
          : 'ميزان 360 • حان وقت الانتقال للفترة التالية',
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
      'leftAtMs': _leftAt?.millisecondsSinceEpoch,
      'accumulatedPausedMs': _accumulatedPausedMs,
      'zeroAlertPlayed': _zeroAlertPlayed,
    });
  }

  bool get _isAndroidNative =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> _nativeStartService() async {
    if (!_isAndroidNative) return;
    try {
      await _focusChannel.invokeMethod('startFocusService', {
        'strictMode': _settings.strictMode.name,
        'phaseTitle': selectedCategoryName,
      });
    } catch (_) {}
  }

  Future<void> _nativeStopService() async {
    if (!_isAndroidNative) return;
    try {
      await _focusChannel.invokeMethod('stopFocusService');
    } catch (_) {}
  }

  Future<void> _nativeScheduleLeaveCheck(Duration delay) async {
    if (!_isAndroidNative) return;
    try {
      await _focusChannel.invokeMethod('scheduleLeaveCheck', {
        'delayMs': delay.inMilliseconds,
      });
    } catch (_) {}
  }

  Future<void> _nativeCancelLeaveCheck() async {
    if (!_isAndroidNative) return;
    try {
      await _focusChannel.invokeMethod('cancelLeaveCheck');
    } catch (_) {}
  }

  Future<void> _checkNativeFailureOnResumeOrLaunch() async {
    if (!_isAndroidNative) return;
    try {
      final res =
          await _focusChannel.invokeMapMethod<String, dynamic>('consumeNativeFocusFailure');
      if (res != null && res['failed'] == true && _isRunning && isStrictModeActive) {
        final reason = (res['reason'] as String?)?.isNotEmpty == true
            ? res['reason'] as String
            : 'left_app';
        _resetDueToInterruption(reason: reason);
      }
    } catch (_) {}
  }
}
