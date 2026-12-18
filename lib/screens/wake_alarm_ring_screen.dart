import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../l10n/app_localizations.dart';
import '../models/alarm_mission.dart';
import '../models/wake_alarm.dart';
import '../services/wake_alarm_service.dart';
import '../theme/colors.dart';
import '../widgets/phone_frame.dart';

/// Interactive alarm ring screen implementing the exact flow:
/// 1. Ringing state: alarm audio plays immediately (zero vibration) + prominent
///    "Start Mission" ("ابدأ المهمة") button.
/// 2. Pressing "Start Mission" immediately mutes/pauses the audio and enters
///    the mission UI.
/// 3. A smooth white horizontal 10-second countdown bar depletes across the
///    very top of the mission screen.
/// 4. Completing any step/sub-task immediately resets the 10-second bar to full.
/// 5. If the 10-second bar hits zero before the step finishes, the alarm sound
///    resumes continuously until the entire mission is completed.
/// 6. Completing all missions stops the alarm completely (keeping Wake-Up Check
///    active if configured).
class WakeAlarmRingScreen extends StatefulWidget {
  final WakeAlarm alarm;
  final bool startInWakeUpCheck;

  const WakeAlarmRingScreen({
    super.key,
    required this.alarm,
    this.startInWakeUpCheck = false,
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
  int _missionIndex = 0;

  bool _inWakeUpCheck = false;
  int _wakeCheckRemainingSec = 60;
  Timer? _wakeCheckTimer;

  late final AnimationController _barCtrl;

  // Math state (strictly 2 two-digit add/sub problems)
  late List<TwoDigitMathProblem> _mathProblems;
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

  // Motion missions (Shake / Step / Squat)
  int _motionCount = 0;
  bool _sensorSupported = false;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  int _lastMotionPeakMs = 0;
  bool _squatDown = false;

  // QR/Barcode exact match verification
  final TextEditingController _qrCtrl = TextEditingController();
  String? _qrError;

  @override
  void initState() {
    super.initState();
    _inWakeUpCheck = widget.startInWakeUpCheck;
    _mathProblems = MathMissionEngine.generatePair();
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

    if (_inWakeUpCheck) {
      _startWakeUpCheckMode();
    } else {
      _startRingingAudio();
    }
  }

  @override
  void dispose() {
    _wakeCheckTimer?.cancel();
    _accelSub?.cancel();
    _barCtrl.dispose();
    _typingCtrl.dispose();
    _qrCtrl.dispose();
    WakeAlarmService.instance.stopPreview();
    super.dispose();
  }

  AlarmMission? get _currentMission =>
      _missionIndex < widget.alarm.missions.length
          ? widget.alarm.missions[_missionIndex]
          : null;

  void _startRingingAudio({bool gentle = false}) {
    _alarmSoundPlaying = true;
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
    _squatDown = false;

    final m = _currentMission;
    if (m == null) return;

    switch (m.type) {
      case AlarmMissionType.math:
        _mathProblems = MathMissionEngine.generatePair();
        _mathSolved = 0;
      case AlarmMissionType.findColorTiles:
        _colorRoundsDone = 0;
        _colorFound.clear();
        _colorRound = ColorTilesPuzzleGenerator.generateRound();
      case AlarmMissionType.shake:
      case AlarmMissionType.step:
      case AlarmMissionType.squat:
        _startMotionListener(m);
      case AlarmMissionType.typing:
      case AlarmMissionType.qrBarcode:
        break;
    }
  }

  void _startMotionListener(AlarmMission mission) {
    if (!_sensorSupported) return;
    try {
      _accelSub = accelerometerEventStream().listen((e) {
        if (!mounted || !_missionStarted) return;
        final mag = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
        final net = (mag - 9.81).abs();
        final nowMs = DateTime.now().millisecondsSinceEpoch;

        if (mission.type == AlarmMissionType.shake) {
          final threshold = switch (mission.sensitivity) {
            'low' => 14.0,
            'high' => 7.5,
            _ => 10.5,
          };
          if (net > threshold && nowMs - _lastMotionPeakMs > 220) {
            _lastMotionPeakMs = nowMs;
            _incrementMotion(mission.targetCount);
          }
        } else if (mission.type == AlarmMissionType.step) {
          if (net > 3.2 && nowMs - _lastMotionPeakMs > 340) {
            _lastMotionPeakMs = nowMs;
            _incrementMotion(mission.targetCount);
          }
        } else if (mission.type == AlarmMissionType.squat) {
          if (e.y < 6.5 && !_squatDown) {
            _squatDown = true;
          } else if (e.y > 11.2 && _squatDown && nowMs - _lastMotionPeakMs > 500) {
            _squatDown = false;
            _lastMotionPeakMs = nowMs;
            _incrementMotion(mission.targetCount);
          }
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
      // Reset 10-second bar on each step/rep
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

  void _onAllMissionsFinished() {
    if (widget.alarm.wakeUpCheckEnabled && !_inWakeUpCheck) {
      _startWakeUpCheckMode();
    } else {
      _muteAlarmAudio();
      Navigator.of(context).pop(true);
    }
  }

  void _startWakeUpCheckMode() {
    setState(() {
      _inWakeUpCheck = true;
      _wakeCheckRemainingSec = widget.alarm.wakeUpCheckTimeoutSeconds;
    });
    _startRingingAudio(gentle: true);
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
      setState(() {
        _mathError = l10n.translate('mission_wrong_answer');
        _mathInput = '';
        _mathProblems[_mathSolved] = MathMissionEngine.generateOne();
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

  void _submitQr(AlarmMission mission, AppLocalizations l10n) {
    if (QrBarcodeMatcher.matchesExact(_qrCtrl.text, mission.targetLabel)) {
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
        _colorError = AppLocalizations.of(context)
            .translate('mission_color_wrong');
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

    return PhoneFrame(
      child: Scaffold(
      backgroundColor: MizanColors.alarmBgPureDark,
      body: SafeArea(
        child: Column(
          children: [
            // Crisp white 10-second depleting countdown bar at the VERY TOP
            if (_missionStarted && !_inWakeUpCheck && _currentMission != null)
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
                        ? _buildRingingEntryView(timeStr, l10n, scheme)
                        : _currentMission == null
                            ? _buildSimpleDismissView(timeStr, l10n)
                            : _buildMissionBody(_currentMission!, l10n, scheme),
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
    ColorScheme scheme,
  ) {
    return Column(
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: IconButton(
            icon: const Icon(Icons.close_rounded, color: Colors.white70),
            onPressed: () {
              _muteAlarmAudio();
              Navigator.of(context).pop(false);
            },
          ),
        ),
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
        const SizedBox(height: 8),
        Text(
          widget.alarm.label.isNotEmpty
              ? widget.alarm.label
              : l10n.translate('alarms_title'),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Colors.white70,
          ),
          textAlign: TextAlign.center,
        ),
        const Spacer(),
        SizedBox(
          width: double.infinity,
          height: 58,
          child: FilledButton(
            key: const Key('start_mission_btn'),
            onPressed: _currentMission == null
                ? _onAllMissionsFinished
                : _onStartMissionPressed,
            style: FilledButton.styleFrom(
              backgroundColor: MizanColors.alarmSubmitAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: Text(
              _currentMission == null
                  ? l10n.translate('alarms_mission_done')
                  : l10n.translate('mission_start_btn'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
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
          color: MizanColors.cardDark,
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
                onPressed: () {
                  _wakeCheckTimer?.cancel();
                  _muteAlarmAudio();
                  Navigator.of(context).pop(true);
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
                onPressed: () {
                  _wakeCheckTimer?.cancel();
                  _muteAlarmAudio();
                  Navigator.of(context).pop(false);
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
        ? Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              l10n.translate('mission_alarm_resumed'),
              key: const Key('mission_timeout_banner'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: MizanColors.alarmAmberAccent,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        : const SizedBox.shrink();

    final header = Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(mission.type.icon, color: mission.type.tileColor, size: 19),
          const SizedBox(width: 8),
          Text(
            '${l10n.translate(mission.type.l10nKey)} (${_missionIndex + 1}/${widget.alarm.missions.length})',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Colors.white70,
            ),
          ),
        ],
      ),
    );

    return switch (mission.type) {
      // Math Mission Screen matching Screenshot 2 exactly
      AlarmMissionType.math => Column(
          children: [
            timeoutBanner,
            const Spacer(flex: 1),
            Text(
              _mathProblems[_mathSolved].expression,
              key: const Key('math_mission_expression'),
              style: const TextStyle(
                fontSize: 48,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            // Large rounded-rectangle answer display box with crisp blue border
            Container(
              key: const Key('math_answer_box'),
              width: 240,
              height: 70,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: MizanColors.alarmMathBoxFill,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: MizanColors.alarmMathBoxBorder,
                  width: 2.5,
                ),
              ),
              child: Text(
                _mathInput,
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '${_mathSolved + 1} / ${MathMissionEngine.requiredProblems}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.65),
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            if (_mathError != null) ...[
              const SizedBox(height: 8),
              Text(
                _mathError!,
                style: const TextStyle(
                  color: MizanColors.alarmErrorSoft,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const Spacer(flex: 2),
            _buildCustomMathKeypad(l10n),
          ],
        ),

      AlarmMissionType.typing => Column(
          children: [
            timeoutBanner,
            header,
            const Spacer(flex: 1),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: MizanColors.cardDark,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: mission.type.tileColor.withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                mission.targetPhrase,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('typing_mission_input'),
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
                  constraints: const BoxConstraints(maxWidth: 260, maxHeight: 260),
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

      AlarmMissionType.shake ||
      AlarmMissionType.step ||
      AlarmMissionType.squat =>
        Column(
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

      // QR/Barcode exact match verification
      AlarmMissionType.qrBarcode => Column(
          children: [
            timeoutBanner,
            header,
            const Spacer(),
            Icon(Icons.qr_code_scanner_rounded,
                size: 56, color: mission.type.tileColor),
            const SizedBox(height: 14),
            Text(
              l10n.translate('mission_qr_scan_prompt'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 14.5),
            ),
            const SizedBox(height: 16),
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
              style: const TextStyle(color: Colors.white, fontSize: 16),
              decoration: InputDecoration(
                filled: true,
                fillColor: MizanColors.cardDark,
                hintText: l10n.translate('mission_qr_enter_hint'),
                hintStyle: const TextStyle(color: Colors.white54),
                errorText: _qrError,
              ),
              onSubmitted: (_) => _submitQr(mission, l10n),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                key: const Key('qr_verify_btn'),
                onPressed: () => _submitQr(mission, l10n),
                style: FilledButton.styleFrom(
                  backgroundColor: MizanColors.alarmSubmitAccent,
                ),
                child: Text(
                  l10n.translate('mission_verify_complete'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const Spacer(),
          ],
        ),
    };
  }

  /// Custom built-in numeric keypad matching Reference Screenshot 2:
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
