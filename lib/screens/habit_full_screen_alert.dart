import 'dart:convert';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/habit.dart';
import '../services/notification_action_handler.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import '../theme/colors.dart';

/// Full-screen habit reminder alert shown when a full-screen habit alarm fires.
/// Sound-only (no vibration) with two localized actions: Mark as done & Remind later.
class HabitFullScreenAlert extends StatefulWidget {
  final Habit habit;
  final DateTime occurrenceDate;
  final StorageService storageService;

  const HabitFullScreenAlert({
    super.key,
    required this.habit,
    required this.occurrenceDate,
    required this.storageService,
  });

  @override
  State<HabitFullScreenAlert> createState() => _HabitFullScreenAlertState();
}

class _HabitFullScreenAlertState extends State<HabitFullScreenAlert> {
  bool _processing = false;
  AudioPlayer? _alarmPlayer;

  @override
  void initState() {
    super.initState();
    _startAlarmAudio();
  }

  Future<void> _startAlarmAudio() async {
    if (kIsWeb) return;
    try {
      final player = AudioPlayer();
      _alarmPlayer = player;
      await player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: true,
            stayAwake: true,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.alarm,
            audioFocus: AndroidAudioFocus.gainTransient,
          ),
        ),
      );
      await player.setReleaseMode(ReleaseMode.loop);
      await player.play(AssetSource('sounds/chime.wav'));
    } catch (_) {}
  }

  Future<void> _stopAlarmAudio() async {
    try {
      await _alarmPlayer?.stop();
      await _alarmPlayer?.dispose();
      _alarmPlayer = null;
    } catch (_) {}
  }

  @override
  void dispose() {
    _stopAlarmAudio();
    super.dispose();
  }

  Future<void> _markDone() async {
    if (_processing) return;
    setState(() => _processing = true);
    await _stopAlarmAudio();
    if (!widget.habit.isCompletedOn(widget.occurrenceDate)) {
      final updated = widget.habit.toggleForDate(widget.occurrenceDate);
      await widget.storageService.saveHabit(updated);
    }
    await NotificationService.instance.cancelById(
      deterministicNotificationId(widget.habit.id),
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _snooze() async {
    if (_processing) return;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final localeCode = isAr ? 'ar' : 'en';
    final snoozeMinutes = widget.storageService.loadSnoozeMinutes();
    setState(() => _processing = true);
    await _stopAlarmAudio();
    final snoozeAt = computeSnoozeTime(DateTime.now(), snoozeMinutes);
    await NotificationService.instance.scheduleOneShotReminder(
      id: deterministicNotificationId(widget.habit.id, suffix: 'snooze'),
      title: habitNotificationTitle(widget.habit, localeCode: localeCode),
      body: habitNotificationBody(localeCode: localeCode),
      scheduledTime: snoozeAt,
      payload: jsonEncode({
        'habitId': widget.habit.id,
        'date': Habit.formatDateKey(widget.occurrenceDate),
        'isAlarm': widget.habit.isFullScreenAlarm,
      }),
      isAlarm: widget.habit.isFullScreenAlarm,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final localeCode = l10n.locale.languageCode;
    final accent = Color(widget.habit.colorValue);

    return Scaffold(
      backgroundColor: isDark ? MizanColors.darkBg : MizanColors.lightBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(),
              Container(
                width: 96,
                height: 96,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.16),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.45),
                    width: 2,
                  ),
                ),
                child: Icon(
                  widget.habit.icon,
                  size: 46,
                  color: widget.habit.effectiveAccentColor(
                    Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                habitNotificationTitle(widget.habit, localeCode: localeCode),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                habitNotificationBody(
                  seed: widget.habit.id.hashCode,
                  localeCode: localeCode,
                ),
                style: TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  color: isDark
                      ? MizanColors.textSecondaryDark
                      : MizanColors.textSecondaryLight,
                ),
                textAlign: TextAlign.center,
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: MizanColors.oliveSagePrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _processing ? null : _markDone,
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  label: Text(
                    localeCode == 'en' ? 'Mark as done' : 'تمّت ✓',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _processing ? null : _snooze,
                  icon: const Icon(Icons.snooze_rounded),
                  label: Text(
                    formatSnoozeActionLabel(
                      widget.storageService.loadSnoozeMinutes(),
                      localeCode: localeCode,
                      longForm: true,
                    ),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
