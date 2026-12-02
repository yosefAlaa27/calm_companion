import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/habit.dart';
import '../services/notification_action_handler.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import '../theme/colors.dart';

/// Full-screen habit reminder alert shown when a full-screen habit alarm fires.
/// Displays the habit icon, name, and 3 large action buttons:
/// "تمّت ✓", "ذكّرني بعد 15 دقيقة", and "تخطّي اليوم".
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

  Future<void> _markDone() async {
    if (_processing) return;
    setState(() => _processing = true);
    if (!widget.habit.isCompletedOn(widget.occurrenceDate)) {
      final updated = widget.habit.toggleForDate(widget.occurrenceDate);
      await widget.storageService.saveHabit(updated);
    }
    await NotificationService.instance.cancelById(
      deterministicNotificationId(widget.habit.id),
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _snooze15() async {
    if (_processing) return;
    setState(() => _processing = true);
    final snoozeAt = DateTime.now().add(const Duration(minutes: 15));
    await NotificationService.instance.scheduleOneShotReminder(
      id: deterministicNotificationId(widget.habit.id, suffix: 'snooze'),
      title: habitNotificationTitle(widget.habit),
      body: habitNotificationBody(),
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

  Future<void> _skipToday() async {
    if (_processing) return;
    setState(() => _processing = true);
    await NotificationService.instance.cancelById(
      deterministicNotificationId(widget.habit.id),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
                habitNotificationTitle(widget.habit),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                habitNotificationBody(seed: widget.habit.id.hashCode),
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
                  label: const Text(
                    'تمّت ✓',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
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
                  onPressed: _processing ? null : _snooze15,
                  icon: const Icon(Icons.snooze_rounded),
                  label: const Text(
                    'ذكّرني بعد 15 دقيقة',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: TextButton(
                  onPressed: _processing ? null : _skipToday,
                  child: Text(
                    'تخطّي اليوم',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? MizanColors.textMutedDark
                          : MizanColors.textMutedLight,
                    ),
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
