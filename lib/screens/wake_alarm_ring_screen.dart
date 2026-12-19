import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../l10n/app_localizations.dart';
import '../models/alarm_mission.dart';
import '../models/wake_alarm.dart';
import '../services/alarm_wallpaper_storage.dart';
import '../services/wake_alarm_service.dart';
import '../theme/colors.dart';
import '../widgets/phone_frame.dart';
import '../widgets/qr_barcode_scanner_sheet.dart';

/// Unified alarm ring screen used by BOTH real Android wake-up alarms AND Preview.
///
/// Exact flow when missions are assigned:
/// 1. Ringing state: alarm audio plays immediately (zero vibration). NO Snooze
///    button and NO direct Stop/Dismiss bypass — only the time, optional custom
///    wallpaper background, optional label, and "Start Mission" button.
/// 2. Pressing "Start Mission" immediately pauses/mutes the alarm sound and
///    enters the mission UI.
/// 3. A smooth white horizontal 10-second countdown bar depletes at the very top.
/// 4. Completing any step/sub-task immediately resets the 10-second bar to full.
/// 5. If the 10-second bar hits zero before the step finishes, the alarm sound
///    resumes continuously until ALL assigned missions are completed.
/// 6. Completing all missions stops the alarm completely (and schedules Wake-Up
///    Check if enabled).
class WakeAlarmRingScreen extends StatefulWidget {
  final WakeAlarm alarm;
  final bool startInWakeUpCheck;
  final bool isPreview;
  final String? rawAlarmJson;
  final int notifId;

  const WakeAlarmRingScreen({
    super.key,
    required this.alarm,
    this.startInWakeUpCheck = false,
    this.isPreview = true,
    this.rawAlarmJson,
    this.notifId = 9500,
  });

  @override
  State<WakeAlarmRingScreen> createState() => _WakeAlarmRingScreenState();
}

class _WakeAlarmRingScreenState extends State<WakeAlarmRingScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _stepCountdownDuration = Duration(seconds: 10);

  bool _missionStarted = false;
  bool _alarmSoundPlaying = false;
  bool _stepTimedOut = false;
  bool _completedRealRing = false;
  int _missionIndex = 0;

  bool _inWakeUpCheck = false;
  int _wakeCheckRemainingSec = 60;
  Timer? _wakeCheckTimer;
  Timer? _clockTimer;

  late final AnimationController _barCtrl;

  // Math state (strictly 2 addition-only problems with configured difficulty)
  late List<AdditionMathProblem> _mathProblems;
  int _mathSolved = 0;
  String _mathInput = '';
  String? _mathError;

  // Typing state
  final TextEditingController _typingCtrl = TextEditingController();
  String? _typingError;

  // Find Color Tiles state
  late ColorTilesRound _colorRound;
  int _colorRoundsDone = 0;
  final Set<int> _colorFound = {};
  String? _colorError;

  // Shake mission state
  int _motionCount = 0;
  bool _sensorSupported = false;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  int _lastMotionPeakMs = 0;

  // QR/Barcode exact match verification
  final TextEditingController _qrCtrl = TextEditingController();
  String? _qrError;

  String get _effectiveAlarmJson =>
      widget.rawAlarmJson ?? jsonEncode(widget.alarm.toJson());

  bool get _hasMissions => widget.alarm.missions.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _inWakeUpCheck = widget.startInWakeUpCheck;
    _mathProblems = MathMissionEngine.generatePair(
      difficulty: _initialMathDifficulty(),
    );
    _colorRound = ColorTilesPuzzleGenerator.generateRound();
    _sensorSupported = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);

    _barCtrl = AnimationController(
      vsync: this,
      duration: _stepCountdownDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed &&
            _missionStarted &&
            !_inWakeUpCheck &&
            mounted) {
          _onStepCountdownTimeout();
        }
      });

    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });

    if (_inWakeUpCheck) {
      _startWakeUpCheckMode();
    } else if (widget.isPreview) {
      _startRingingAudio();
    } else {
      // Real alarm: native WakeAlarmService is already playing STREAM_ALARM audio.
      _alarmSoundPlaying = true;
    }
  }

  MathDifficulty _initialMathDifficulty() {
    for (final m in widget.alarm.missions) {
      if (m.type == AlarmMissionType.math) return m.mathDifficulty;
    }
    return MathDifficulty.normal;
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _wakeCheckTimer?.cancel();
    _accelSub?.cancel();
    _barCtrl.dispose();
    _typingCtrl.dispose();
    _qrCtrl.dispose();
    if (widget.isPreview) {
      WakeAlarmService.instance.stopPreview();
    }
    super.dispose();
  }

  AlarmMission? get _currentMission =>
      _missionIndex < widget.alarm.missions.length
          ? widget.alarm.missions[_missionIndex]
          : null;

  void _startRingingAudio({bool gentle = false}) {
    _alarmSoundPlaying = true;
    if (!widget.isPreview) {
      WakeAlarmService.instance.resumeRealRingAudio();
      return;
    }
    WakeAlarmService.instance.startPreview(
      soundType: widget.alarm.soundType,
      soundId: widget.alarm.soundId,
      soundUri: widget.alarm.soundUri,
      volumePercent: gentle ? 25 : widget.alarm.volumePercent,
      wakeStyle: gentle ? WakeUpStyle.gentle : widget.alarm.wakeStyle,
      gentleRampSeconds: gentle ? 30 : widget.alarm.gentleRampSeconds,
      duration: const Duration(minutes: 10),
    );
  }

  void _muteAlarmAudio() {
    _alarmSoundPlaying = false;
    if (!widget.isPreview) {
      WakeAlarmService.instance.pauseRealRingAudio();
      return;
    }
    WakeAlarmService.instance.stopPreview();
  }

  void _onStartMissionPressed() {
    _muteAlarmAudio();
    setState(() {
      _missionStarted = true;
      _stepTimedOut = false;
    });
    _prepareCurrentMission();
    _resetStepBar();
  }

  void _resetStepBar() {
    _stepTimedOut = false;
    if (_alarmSoundPlaying) {
      _muteAlarmAudio();
    }
    _barCtrl.stop();
    _barCtrl.value = 1.0;
    _barCtrl.reverse(from: 1.0);
  }

  void _onStepCountdownTimeout() {
    if (_stepTimedOut) return;
    setState(() => _stepTimedOut = true);
    if (!_alarmSoundPlaying) {
      _startRingingAudio();
    }
  }

  void _prepareCurrentMission() {
    _accelSub?.cancel();
    _accelSub = null;
    _mathError = null;
    _typingError = null;
    _qrError = null;
    _colorError = null;
    _mathInput = '';
    _typingCtrl.clear();
    _qrCtrl.clear();
    _motionCount = 0;

    final m = _currentMission;
    if (m == null) return;

    switch (m.type) {
      case AlarmMissionType.math:
        _mathProblems = MathMissionEngine.generatePair(
          difficulty: m.mathDifficulty,
        );
        _mathSolved = 0;
      case AlarmMissionType.findColorTiles:
        _colorRoundsDone = 0;
        _colorFound.clear();
        _colorRound = ColorTilesPuzzleGenerator.generateRound();
      case AlarmMissionType.shake:
        _startShakeListener(m);
      case AlarmMissionType.typing:
      case AlarmMissionType.qrBarcode:
        break;
    }
  }

  void _startShakeListener(AlarmMission mission) {
    if (!_sensorSupported) return;
    try {
      _accelSub = accelerometerEventStream().listen((e) {
        if (!mounted || !_missionStarted) return;
        final mag = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
        final net = (mag - 9.81).abs();
        final nowMs = DateTime.now().millisecondsSinceEpoch;

        final threshold = switch (mission.sensitivity) {
          'low' => 14.0,
          'high' => 7.5,
          _ => 10.5,
        };
        if (net > threshold && nowMs - _lastMotionPeakMs > 220) {
          _lastMotionPeakMs = nowMs;
          _incrementMotion(mission.targetCount);
        }
      });
    } catch (_) {
      setState(() => _sensorSupported = false);
    }
  }

  void _incrementMotion(int target) {
    setState(() => _motionCount++);
    if (_motionCount >= target) {
      _completeCurrentMission();
    } else {
      // Reset 10-second bar on each shake rep
      _resetStepBar();
    }
  }

  void _completeCurrentMission() {
    _accelSub?.cancel();
    _accelSub = null;
    if (_missionIndex + 1 < widget.alarm.missions.length) {
      setState(() {
        _missionIndex++;
        _prepareCurrentMission();
      });
      _resetStepBar();
    } else {
      _barCtrl.stop();
      _muteAlarmAudio();
      _onAllMissionsFinished();
    }
  }

  Future<void> _onAllMissionsFinished() async {
    if (widget.isPreview) {
      if (widget.alarm.wakeUpCheckEnabled && !_inWakeUpCheck) {
        _startWakeUpCheckMode();
      } else {
        _muteAlarmAudio();
        if (mounted) Navigator.of(context).pop(true);
      }
      return;
    }

    // Real alarm: stop native WakeAlarmService + audio completely.
    // WakeAlarmService.ACTION_DISMISS automatically schedules Wake-Up Check
    // after the configured delay if wakeUpCheckEnabled is true.
    if (_completedRealRing) return;
    _completedRealRing = true;
    await WakeAlarmService.instance.completeRealRing(
      alarmJson: _effectiveAlarmJson,
      notifId: widget.notifId,
      isWakeUpCheck: widget.startInWakeUpCheck,
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _onSnoozeNoMissions() async {
    if (_hasMissions || _inWakeUpCheck || !widget.alarm.snoozeEnabled) return;
    if (!widget.isPreview) {
      _completedRealRing = true;
      await WakeAlarmService.instance.snoozeRealRing(
        alarmJson: _effectiveAlarmJson,
        notifId: widget.notifId,
      );
    } else {
      _muteAlarmAudio();
    }
    if (mounted) Navigator.of(context).pop(false);
  }

  void _startWakeUpCheckMode() {
    setState(() {
      _inWakeUpCheck = true;
      _wakeCheckRemainingSec = widget.alarm.wakeUpCheckTimeoutSeconds;
    });
    if (widget.isPreview) {
      _startRingingAudio(gentle: true);
    }
    _wakeCheckTimer?.cancel();
    _wakeCheckTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _wakeCheckRemainingSec--);
      if (_wakeCheckRemainingSec <= 0) {
        t.cancel();
        setState(() {
          _inWakeUpCheck = false;
          _missionStarted = false;
          _missionIndex = 0;
        });
        _startRingingAudio();
      }
    });
  }

  void _submitMath(AppLocalizations l10n) {
    final problem = _mathProblems[_mathSolved];
    final parsed = int.tryParse(_mathInput.trim());
    if (parsed == problem.answer) {
      if (_mathSolved + 1 >= MathMissionEngine.requiredProblems) {
        _completeCurrentMission();
      } else {
        setState(() {
          _mathSolved++;
          _mathInput = '';
          _mathError = null;
        });
        // Reset 10-second bar immediately on solving problem 1 of 2
        _resetStepBar();
      }
    } else {
      final diff = _currentMission?.mathDifficulty ?? MathDifficulty.normal;
      setState(() {
        _mathError = l10n.translate('mission_wrong_answer');
        _mathInput = '';
        _mathProblems[_mathSolved] =
            MathMissionEngine.generateOne(difficulty: diff);
      });
    }
  }

  void _submitTyping(AlarmMission mission, AppLocalizations l10n) {
    if (TypingMissionNormalizer.matches(_typingCtrl.text, mission.targetPhrase)) {
      _completeCurrentMission();
    } else {
      setState(() => _typingError = l10n.translate('mission_wrong_typing'));
    }
  }

  void _verifyQrValue(String scanned, AlarmMission mission, AppLocalizations l10n) {
    if (QrBarcodeMatcher.matchesExact(scanned, mission.targetLabel)) {
      _completeCurrentMission();
    } else {
      setState(() => _qrError = l10n.translate('mission_qr_mismatch'));
    }
  }

  void _tapColorTile(int index, AlarmMission mission) {
    if (_colorRound.targetIndices.contains(index)) {
      setState(() {
        _colorError = null;
        _colorFound.add(index);
      });
      if (_colorFound.length == _colorRound.targetIndices.length) {
        if (_colorRoundsDone + 1 >= mission.rounds) {
          _completeCurrentMission();
        } else {
          setState(() {
            _colorRoundsDone++;
            _colorFound.clear();
            _colorRound = ColorTilesPuzzleGenerator.generateRound();
          });
          // Reset 10-second bar on completing a color-tile round
          _resetStepBar();
        }
      } else {
        _resetStepBar();
      }
    } else {
      setState(() {
        _colorFound.clear();
        _colorError =
            AppLocalizations.of(context).translate('mission_color_wrong');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.locale.languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final timeStr = formatAlarmTime(now.hour, now.minute, isAr: isAr);
    final wallpaperProvider =
        AlarmWallpaperStorage.imageProviderFor(widget.alarm.wallpaperPath);
    final showLockScreenWallpaper =
        wallpaperProvider != null && !_missionStarted && !_inWakeUpCheck;

    return PopScope(
      canPop: widget.isPreview,
      child: PhoneFrame(
        child: Scaffold(
          backgroundColor: MizanColors.alarmBgPureDark,
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (showLockScreenWallpaper) ...[
                Image(
                  key: const Key('alarm_ring_wallpaper_image'),
                  image: wallpaperProvider,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.28, 0.68, 1.0],
                      colors: [
                        Colors.black.withValues(alpha: 0.28),
                        Colors.transparent,
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.36),
                      ],
                    ),
                  ),
                ),
              ],
              SafeArea(
                child: Column(
                  children: [
                    // Crisp white 10-second depleting countdown bar at the VERY TOP
                    if (_missionStarted &&
                        !_inWakeUpCheck &&
                        _currentMission != null)
                      AnimatedBuilder(
                        animation: _barCtrl,
                        builder: (context, _) {
                          return Container(
                            key: const Key('mission_10s_progress_bar'),
                            width: double.infinity,
                            height: 5,
                            color: Colors.white.withValues(alpha: 0.14),
                            alignment: AlignmentDirectional.centerStart,
                            child: FractionallySizedBox(
                              widthFactor: _barCtrl.value.clamp(0.0, 1.0),
                              child: Container(
                                height: 5,
                                color: Colors.white,
                              ),
                            ),
                          );
                        },
                      ),

                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
                        child: _inWakeUpCheck
                            ? _buildWakeUpCheckView(l10n, scheme)
                            : !_missionStarted
                                ? _buildRingingEntryView(
                                    timeStr,
                                    l10n,
                                    scheme,
                                    hasCustomWallpaper: showLockScreenWallpaper,
                                  )
                                : _currentMission == null
                                    ? _buildSimpleDismissView(timeStr, l10n)
                                    : _buildMissionBody(
                                        _currentMission!, l10n, scheme),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRingingEntryView(
    String timeStr,
    AppLocalizations l10n,
    ColorScheme scheme, {
    required bool hasCustomWallpaper,
  }) {
    final hasLabel = widget.alarm.label.trim().isNotEmpty;
    final showSnooze =
        !_hasMissions && !_inWakeUpCheck && widget.alarm.snoozeEnabled;

    const lockTextShadows = [
      Shadow(
        color: Colors.black54,
        blurRadius: 18,
        offset: Offset(0, 2),
      ),
    ];

    return Column(
      children: [
        if (widget.isPreview)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: IconButton(
              key: const Key('preview_ring_close_btn'),
              style: hasCustomWallpaper
                  ? IconButton.styleFrom(
                      backgroundColor: Colors.black.withValues(alpha: 0.35),
                    )
                  : null,
              icon: const Icon(Icons.close_rounded, color: Colors.white),
              onPressed: () {
                _muteAlarmAudio();
                Navigator.of(context).pop(false);
              },
            ),
          )
        else
          const SizedBox(height: 16),
        if (hasCustomWallpaper) ...[
          const SizedBox(height: 36),
          Text(
            timeStr,
            style: const TextStyle(
              fontSize: 66,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: -1.5,
              shadows: lockTextShadows,
            ),
          ),
          if (hasLabel) ...[
            const SizedBox(height: 8),
            Text(
              widget.alarm.label.trim(),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                shadows: lockTextShadows,
              ),
              textAlign: TextAlign.center,
            ),
          ],
          const Spacer(),
        ] else ...[
          const Spacer(),
          Container(
            width: 82,
            height: 82,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: MizanColors.alarmCyanAccent.withValues(alpha: 0.16),
              border: Border.all(
                color: MizanColors.alarmCyanAccent.withValues(alpha: 0.5),
                width: 2,
              ),
            ),
            child: const Icon(
              Icons.alarm_rounded,
              size: 42,
              color: MizanColors.alarmCyanAccent,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            timeStr,
            style: const TextStyle(
              fontSize: 54,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -1,
            ),
          ),
          if (hasLabel) ...[
            const SizedBox(height: 8),
            Text(
              widget.alarm.label.trim(),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: Colors.white70,
              ),
              textAlign: TextAlign.center,
            ),
          ],
          const Spacer(),
        ],
        SizedBox(
          width: double.infinity,
          height: 58,
          child: FilledButton(
            key: const Key('start_mission_btn'),
            onPressed: _hasMissions
                ? _onStartMissionPressed
                : _onAllMissionsFinished,
            style: FilledButton.styleFrom(
              backgroundColor: MizanColors.alarmSubmitAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: Text(
              _hasMissions
                  ? l10n.translate('mission_start_btn')
                  : l10n.translate('alarms_mission_done'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        // Snooze is ONLY shown when NO missions are assigned.
        if (showSnooze) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton(
              key: const Key('ring_snooze_btn'),
              onPressed: _onSnoozeNoMissions,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Text(
                '${l10n.translate('alarms_snooze_section')} (${widget.alarm.snoozeDurationMinutes} ${l10n.translate('unit_min_short')})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSimpleDismissView(String timeStr, AppLocalizations l10n) {
    return Center(
      child: FilledButton(
        onPressed: _onAllMissionsFinished,
        child: Text(l10n.translate('alarms_mission_done')),
      ),
    );
  }

  Widget _buildWakeUpCheckView(AppLocalizations l10n, ColorScheme scheme) {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: MizanColors.cardDark.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: MizanColors.alarmCyanAccent.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.verified_user_rounded,
              size: 48,
              color: MizanColors.alarmCyanAccent,
            ),
            const SizedBox(height: 14),
            Text(
              l10n.translate('alarms_wakeup_check_prompt'),
              key: const Key('wakeup_check_prompt_text'),
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              '$_wakeCheckRemainingSec ${l10n.translate('unit_sec_short')}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: MizanColors.alarmCyanAccent,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                key: const Key('wakeup_check_fully_dismiss_btn'),
                onPressed: () async {
                  _wakeCheckTimer?.cancel();
                  if (!widget.isPreview) {
                    _completedRealRing = true;
                    await WakeAlarmService.instance.completeRealRing(
                      alarmJson: _effectiveAlarmJson,
                      notifId: widget.notifId,
                      isWakeUpCheck: true,
                    );
                  } else {
                    _muteAlarmAudio();
                  }
                  if (mounted) Navigator.of(context).pop(true);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: MizanColors.alarmSubmitAccent,
                ),
                child: Text(
                  l10n.translate('alarms_wakeup_check_fully_dismiss'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                key: const Key('wakeup_check_keep_active_btn'),
                onPressed: () async {
                  _wakeCheckTimer?.cancel();
                  if (!widget.isPreview) {
                    _completedRealRing = true;
                    await WakeAlarmService.instance.keepWakeUpCheckActive(
                      alarmJson: _effectiveAlarmJson,
                      notifId: widget.notifId,
                    );
                  } else {
                    _muteAlarmAudio();
                  }
                  if (mounted) Navigator.of(context).pop(false);
                },
                child: Text(
                  l10n.translate('alarms_wakeup_check_keep_active'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMissionBody(
    AlarmMission mission,
    AppLocalizations l10n,
    ColorScheme scheme,
  ) {
    final timeoutBanner = _stepTimedOut
        ? Container(
            key: const Key('mission_timeout_banner'),
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: MizanColors.alarmSubmitAccent.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: MizanColors.alarmSubmitAccent.withValues(alpha: 0.7),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.volume_up_rounded,
                  color: MizanColors.alarmSubmitAccent,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    l10n.translate('mission_timeout_resumed'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          )
        : const SizedBox.shrink();

    final header = Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.alarm.missions.length > 1)
            Text(
              '${_missionIndex + 1}/${widget.alarm.missions.length}  •  ',
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          Text(
            l10n.translate(mission.type.l10nKey),
            style: TextStyle(
              color: mission.type.tileColor,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );

    return switch (mission.type) {
      // Math Mission Screen Layout:
      // Large bold white addition-only equation + blue-bordered answer box + custom numeric keypad
      AlarmMissionType.math => Column(
          children: [
            timeoutBanner,
            header,
            Text(
              '${_mathSolved + 1} / ${MathMissionEngine.requiredProblems}',
              key: const Key('math_problem_progress'),
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(flex: 2),
            Directionality(
              textDirection: TextDirection.ltr,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _mathProblems[_mathSolved].expression,
                  key: const Key('math_equation_text'),
                  style: const TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              key: const Key('math_answer_box'),
              width: 240,
              height: 70,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: MizanColors.alarmMathBoxFill,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: _mathError != null
                      ? MizanColors.alarmSubmitAccent
                      : MizanColors.alarmMathBoxBorder,
                  width: 2.2,
                ),
              ),
              child: Text(
                _mathInput,
                key: const Key('math_answer_text'),
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 20,
              child: _mathError != null
                  ? Text(
                      _mathError!,
                      style: const TextStyle(
                        color: MizanColors.alarmErrorSoft,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  : null,
            ),
            const Spacer(flex: 2),
            _buildCustomMathKeypad(l10n),
          ],
        ),

      AlarmMissionType.typing => Column(
          children: [
            timeoutBanner,
            header,
            const Spacer(),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: MizanColors.cardDark.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: mission.type.tileColor.withValues(alpha: 0.45),
                ),
              ),
              child: Text(
                mission.targetPhrase,
                key: const Key('typing_target_phrase'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 18),
            TextField(
              key: const Key('typing_answer_field'),
              controller: _typingCtrl,
              enableSuggestions: false,
              autocorrect: false,
              enableInteractiveSelection: false,
              onChanged: (_) {
                if (_typingError != null) {
                  setState(() => _typingError = null);
                }
              },
              style: const TextStyle(color: Colors.white, fontSize: 16),
              decoration: InputDecoration(
                filled: true,
                fillColor: MizanColors.cardDark,
                hintText: l10n.translate('mission_typing_hint'),
                hintStyle: const TextStyle(color: Colors.white54),
              ),
              onSubmitted: (_) => _submitTyping(mission, l10n),
            ),
            if (_typingError != null) ...[
              const SizedBox(height: 8),
              Text(
                _typingError!,
                style: const TextStyle(
                  color: MizanColors.alarmErrorSoft,
                  fontSize: 13.5,
                ),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: () => _submitTyping(mission, l10n),
                style: FilledButton.styleFrom(
                  backgroundColor: MizanColors.alarmSubmitAccent,
                ),
                child: Text(
                  l10n.translate('alarms_mission_done'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const Spacer(flex: 2),
          ],
        ),

      AlarmMissionType.findColorTiles => Column(
          children: [
            timeoutBanner,
            header,
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${l10n.translate('mission_tap_color_prompt')} (${_colorRoundsDone + 1}/${mission.rounds})',
                  style: const TextStyle(color: Colors.white70, fontSize: 14.5),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: _colorRound.targetColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_colorError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _colorError!,
                  style: const TextStyle(
                    color: MizanColors.alarmErrorSoft,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxWidth: 260, maxHeight: 260),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: GridView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: _colorRound.gridSize,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: _colorRound.tileColors.length,
                      itemBuilder: (ctx, idx) {
                        final found = _colorFound.contains(idx);
                        return GestureDetector(
                          key: Key('color_tile_$idx'),
                          onTap: () => _tapColorTile(idx, mission),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            decoration: BoxDecoration(
                              color: found
                                  ? _colorRound.tileColors[idx]
                                      .withValues(alpha: 0.35)
                                  : _colorRound.tileColors[idx],
                              borderRadius: BorderRadius.circular(18),
                              border: found
                                  ? Border.all(color: Colors.white, width: 2.5)
                                  : null,
                            ),
                            child: found
                                ? const Icon(Icons.check_rounded,
                                    color: Colors.white, size: 30)
                                : null,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),

      AlarmMissionType.shake => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            timeoutBanner,
            header,
            const Spacer(),
            Text(
              '$_motionCount / ${mission.targetCount}',
              style: TextStyle(
                fontSize: 54,
                fontWeight: FontWeight.w800,
                color: mission.type.tileColor,
              ),
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: (_motionCount / mission.targetCount).clamp(0.0, 1.0),
              minHeight: 12,
              borderRadius: BorderRadius.circular(8),
              color: mission.type.tileColor,
              backgroundColor: Colors.white.withValues(alpha: 0.14),
            ),
            if (!_sensorSupported) ...[
              const SizedBox(height: 22),
              Text(
                l10n.translate('mission_sensor_unavailable'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 13.5),
              ),
              const SizedBox(height: 14),
              FilledButton.tonal(
                key: const Key('motion_fallback_count_btn'),
                onPressed: () => _incrementMotion(mission.targetCount),
                child: Text(l10n.translate('mission_tap_to_count')),
              ),
            ],
            const Spacer(),
          ],
        ),

      // QR/Barcode exact match verification (live camera scanner on mobile + exact match)
      AlarmMissionType.qrBarcode => SingleChildScrollView(
          child: Column(
            children: [
              timeoutBanner,
              header,
              const SizedBox(height: 8),
              Text(
                l10n.translate('mission_qr_scan_prompt'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
              const SizedBox(height: 12),
              InlineQrScannerBox(
                onCodeDetected: (code) => _verifyQrValue(code, mission, l10n),
              ),
              if (_qrError != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: MizanColors.alarmSubmitAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: MizanColors.alarmSubmitAccent.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Text(
                    _qrError!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: MizanColors.alarmErrorSoft,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                key: const Key('qr_scan_input'),
                controller: _qrCtrl,
                enableSuggestions: false,
                autocorrect: false,
                onChanged: (_) {
                  if (_qrError != null) {
                    setState(() => _qrError = null);
                  }
                },
                style: const TextStyle(color: Colors.white, fontSize: 15),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: MizanColors.cardDark,
                  hintText: l10n.translate('mission_qr_enter_hint'),
                  hintStyle: const TextStyle(color: Colors.white54),
                ),
                onSubmitted: (_) => _verifyQrValue(_qrCtrl.text, mission, l10n),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  key: const Key('qr_verify_btn'),
                  onPressed: () => _verifyQrValue(_qrCtrl.text, mission, l10n),
                  style: FilledButton.styleFrom(
                    backgroundColor: MizanColors.alarmSubmitAccent,
                  ),
                  child: Text(
                    l10n.translate('mission_verify_complete'),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
    };
  }

  /// Custom built-in numeric keypad:
  /// Row 1: 7 8 9
  /// Row 2: 4 5 6
  /// Row 3: 1 2 3
  /// Row 4: Backspace | 0 | Checkmark ✓
  Widget _buildCustomMathKeypad(AppLocalizations l10n) {
    Widget digitBtn(String d) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: SizedBox(
            height: 56,
            child: Material(
              color: MizanColors.alarmKeypadButton,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: Key('math_key_$d'),
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  if (_mathInput.length < 4) {
                    setState(() {
                      _mathInput += d;
                      _mathError = null;
                    });
                  }
                },
                child: Center(
                  child: Text(
                    d,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          Row(children: [digitBtn('7'), digitBtn('8'), digitBtn('9')]),
          const SizedBox(height: 8),
          Row(children: [digitBtn('4'), digitBtn('5'), digitBtn('6')]),
          const SizedBox(height: 8),
          Row(children: [digitBtn('1'), digitBtn('2'), digitBtn('3')]),
          const SizedBox(height: 8),
          Row(
            children: [
              // Backspace
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: SizedBox(
                    height: 56,
                    child: Material(
                      color: MizanColors.alarmKeypadBackspace,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        key: const Key('math_key_backspace'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          if (_mathInput.isNotEmpty) {
                            setState(() {
                              _mathInput = _mathInput.substring(
                                0,
                                _mathInput.length - 1,
                              );
                              _mathError = null;
                            });
                          }
                        },
                        child: const Center(
                          child: Icon(
                            Icons.backspace_outlined,
                            color: Colors.white,
                            size: 23,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              digitBtn('0'),
              // Bold Checkmark submit button
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: SizedBox(
                    height: 56,
                    child: Material(
                      color: MizanColors.alarmSubmitAccent,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        key: const Key('math_key_submit'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _submitMath(l10n),
                        child: const Center(
                          child: Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
