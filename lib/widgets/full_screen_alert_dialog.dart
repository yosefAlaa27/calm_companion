import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../l10n/app_localizations.dart';
import '../models/habit.dart';
import '../services/sound/sound_service.dart';
import '../theme/colors.dart';

class FullScreenAlertDialog extends StatelessWidget {
  final Habit habit;
  final VoidCallback onComplete;
  final VoidCallback onSnooze;

  const FullScreenAlertDialog({
    super.key,
    required this.habit,
    required this.onComplete,
    required this.onSnooze,
  });

  static Future<void> show(
    BuildContext context, {
    required Habit habit,
    VoidCallback? onComplete,
    VoidCallback? onSnooze,
  }) {
    SoundService().playHabitCompletionSound();
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => FullScreenAlertDialog(
        habit: habit,
        onComplete: () {
          Navigator.of(ctx).pop();
          onComplete?.call();
        },
        onSnooze: () {
          Navigator.of(ctx).pop();
          onSnooze?.call();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final habitColor = Color(habit.colorValue);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F141D) : const Color(0xFFF6F7FA),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Top Indicator
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: habitColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: habitColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.alarm_rounded, size: 16, color: MizanColors.clayTerracotta),
                    const SizedBox(width: 6),
                    Text(
                      l10n.translate('full_screen_alert_badge'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: MizanColors.clayTerracotta,
                      ),
                    ),
                  ],
                ),
              ),

              // Middle Habit Visual & Title
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: habitColor.withValues(alpha: 0.18),
                      border: Border.all(color: habitColor, width: 2),
                    ),
                    child: Icon(habit.icon, size: 50, color: habitColor),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    habit.title,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.elMessiri(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      color: isDark ? MizanColors.textPrimaryDark : MizanColors.textPrimaryLight,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.translate('full_screen_alert_desc'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),

              // Bottom Actions: Complete & Snooze
              Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: habitColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: onComplete,
                      icon: const Icon(Icons.check_circle_rounded),
                      label: Text(
                        l10n.translate('mark_completed'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        side: BorderSide(
                          color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                        ),
                      ),
                      onPressed: onSnooze,
                      icon: const Icon(Icons.snooze_rounded),
                      label: Text(
                        l10n.translate('snooze_10m'),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
