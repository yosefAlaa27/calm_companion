import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../l10n/app_localizations.dart';
import '../models/habit.dart';
import '../services/focus_service.dart';
import '../services/storage_service.dart';
import '../theme/colors.dart';

class FocusTimerScreen extends StatefulWidget {
  final StorageService storageService;

  const FocusTimerScreen({super.key, required this.storageService});

  @override
  State<FocusTimerScreen> createState() => _FocusTimerScreenState();
}

class _FocusTimerScreenState extends State<FocusTimerScreen> {
  late FocusService _focusService;

  @override
  void initState() {
    super.initState();
    _focusService = FocusService.getInstance(widget.storageService);
  }

  void _showCustomizeDurationsDialog() {
    if (_focusService.isRunning) return;
    final l10n = AppLocalizations.of(context);
    final focusCtrl = TextEditingController(text: '${_focusService.focusMinutes}');
    final shortBreakCtrl = TextEditingController(text: '${_focusService.shortBreakMinutes}');
    final longBreakCtrl = TextEditingController(text: '${_focusService.longBreakMinutes}');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.translate('custom_durations_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: focusCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.translate('focus_minutes_label'),
                suffixText: l10n.translate('mins_suffix'),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: shortBreakCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.translate('short_break_minutes_label'),
                suffixText: l10n.translate('mins_suffix'),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: longBreakCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.translate('long_break_minutes_label'),
                suffixText: l10n.translate('mins_suffix'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.translate('cancel')),
          ),
          ElevatedButton(
            onPressed: () async {
              final f = int.tryParse(focusCtrl.text.trim()) ?? 25;
              final sb = int.tryParse(shortBreakCtrl.text.trim()) ?? 5;
              final lb = int.tryParse(longBreakCtrl.text.trim()) ?? 15;
              if (f > 0 && sb > 0 && lb > 0) {
                await _focusService.updateDurations(
                  focus: f,
                  shortBreak: sb,
                  longBreak: lb,
                );
              }
              if (ctx.mounted) {
                Navigator.of(ctx).pop();
              }
            },
            child: Text(l10n.translate('save')),
          ),
        ],
      ),
    );
  }

  String _formatTime(int totalSecs) {
    final mins = (totalSecs ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSecs % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  String _getPhaseTitle(PomodoroPhase phase, AppLocalizations l10n) {
    switch (phase) {
      case PomodoroPhase.focus1:
        return '${l10n.translate('phase_focus')} 1/4';
      case PomodoroPhase.shortBreak1:
        return '${l10n.translate('phase_short_break')} 1';
      case PomodoroPhase.focus2:
        return '${l10n.translate('phase_focus')} 2/4';
      case PomodoroPhase.shortBreak2:
        return '${l10n.translate('phase_short_break')} 2';
      case PomodoroPhase.focus3:
        return '${l10n.translate('phase_focus')} 3/4';
      case PomodoroPhase.shortBreak3:
        return '${l10n.translate('phase_short_break')} 3';
      case PomodoroPhase.focus4:
        return '${l10n.translate('phase_focus')} 4/4';
      case PomodoroPhase.longBreak:
        return l10n.translate('phase_long_break');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: _focusService,
      builder: (context, _) {
        final habits = widget.storageService.loadHabits();
        final Habit? linkedHabit = _focusService.linkedHabitId != null
            ? habits.firstWhere(
                (h) => h.id == _focusService.linkedHabitId,
                orElse: () => habits.first,
              )
            : null;

        final isDimmed = _focusService.isDimmedMode;
        final isRunning = _focusService.isRunning;
        final currentPhase = _focusService.currentPhase;

        return Scaffold(
          backgroundColor: isDimmed
              ? const Color(0xFF0A0D12)
              : (isDark ? MizanColors.darkBg : MizanColors.lightBg),
          appBar: AppBar(
            title: Text(l10n.translate('focus_title')),
            actions: [
              IconButton(
                icon: Icon(
                  isDimmed ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                  size: 20,
                ),
                tooltip: l10n.translate('dimmed_mode'),
                onPressed: _focusService.toggleDimmedMode,
              ),
              IconButton(
                icon: const Icon(Icons.tune_rounded, size: 20),
                tooltip: l10n.translate('custom_durations_title'),
                onPressed: _showCustomizeDurationsDialog,
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              children: [
                // 1. Strict 5-Second Grace Reset Alert Card
                if (_focusService.sessionResetDueToLeave) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: MizanColors.clayTerracotta.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: MizanColors.clayTerracotta, width: 1.2),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            color: MizanColors.clayTerracotta, size: 28),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.translate('session_failed_title'),
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: MizanColors.clayTerracotta,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                l10n.translate('session_failed_body'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: _focusService.clearSessionResetFlag,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // 2. Returned Within Grace Period Banner
                if (_focusService.showGraceBanner) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: MizanColors.oliveSagePrimary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: MizanColors.oliveSagePrimary),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline_rounded,
                            color: MizanColors.oliveSagePrimary, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.translate('returned_within_grace',
                                params: {'sec': '${_focusService.returnedGraceSeconds}'}),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: MizanColors.oliveSagePrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // 3. 4-Session Pomodoro Cycle Indicators
                Center(
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(4, (i) {
                          final sessionIndex = i + 1;
                          final isCurrent = currentPhase.sessionNumber == sessionIndex;
                          final isPast = currentPhase.sessionNumber > sessionIndex;

                          return Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            width: isCurrent ? 24 : 10,
                            height: 10,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(5),
                              color: isCurrent
                                  ? (isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender)
                                  : (isPast
                                      ? MizanColors.oliveSagePrimary
                                      : (isDark ? MizanColors.borderDark : MizanColors.borderLight)),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _getPhaseTitle(currentPhase, l10n),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: currentPhase.isFocus
                              ? (isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender)
                              : MizanColors.clayTerracotta,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 4. Opal-Style Countdown Ring
                Center(
                  child: SizedBox(
                    width: 240,
                    height: 240,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(240, 240),
                          painter: _OpalRingPainter(
                            progress: _focusService.progress,
                            isBreak: !currentPhase.isFocus,
                            isDark: isDark || isDimmed,
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _formatTime(_focusService.remainingSeconds),
                              style: GoogleFonts.cairo(
                                fontSize: 44,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -1,
                                color: (isDimmed || isDark)
                                    ? MizanColors.textPrimaryDark
                                    : MizanColors.textPrimaryLight,
                              ),
                            ),
                            if (linkedHabit != null) ...[
                              const SizedBox(height: 2),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Color(linkedHabit.colorValue).withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  linkedHabit.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(linkedHabit.colorValue),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),

                // 5. Linked Habit Selector
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark || isDimmed ? MizanColors.cardDark : MizanColors.cardLight,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark || isDimmed ? MizanColors.borderDark : MizanColors.borderLight,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.link_rounded,
                        size: 18,
                        color: isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String?>(
                            value: _focusService.linkedHabitId,
                            isExpanded: true,
                            hint: Text(
                              l10n.translate('link_habit_hint'),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                              ),
                            ),
                            items: [
                              DropdownMenuItem<String?>(
                                value: null,
                                child: Text(
                                  l10n.translate('unlinked_session'),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                              ...habits.map((h) => DropdownMenuItem<String?>(
                                    value: h.id,
                                    child: Text(
                                      h.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                  )),
                            ],
                            onChanged: (val) {
                              _focusService.setLinkedHabitId(val);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),

                // 6. Timer Actions (Reset, Start/Pause, and Skip Button)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Reset Button
                    IconButton.filledTonal(
                      iconSize: 22,
                      padding: const EdgeInsets.all(14),
                      icon: const Icon(Icons.refresh_rounded),
                      tooltip: l10n.translate('reset'),
                      onPressed: _focusService.resetTimer,
                    ),
                    const SizedBox(width: 14),

                    // Primary Play / Pause Button
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isRunning
                            ? MizanColors.clayTerracotta
                            : (isDark
                                ? MizanColors.primaryLavenderDark
                                : MizanColors.primaryLavender),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      icon: Icon(isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 26),
                      label: Text(
                        isRunning ? l10n.translate('pause') : l10n.translate('start_focus'),
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                      ),
                      onPressed: isRunning ? _focusService.pauseTimer : _focusService.startTimer,
                    ),
                    const SizedBox(width: 14),

                    // Skip Phase Button (تخطي)
                    IconButton.filledTonal(
                      iconSize: 22,
                      padding: const EdgeInsets.all(14),
                      icon: const Icon(Icons.skip_next_rounded),
                      tooltip: l10n.translate('skip_phase'),
                      onPressed: _focusService.skipPhase,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OpalRingPainter extends CustomPainter {
  final double progress;
  final bool isBreak;
  final bool isDark;

  _OpalRingPainter({
    required this.progress,
    required this.isBreak,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 20) / 2;

    final trackPaint = Paint()
      ..color = (isDark ? MizanColors.borderDark : MizanColors.borderLight).withValues(alpha: 0.7)
      ..strokeWidth = 12
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    final activeColor = isBreak
        ? (isDark ? MizanColors.clayTerracottaDark : MizanColors.clayTerracotta)
        : (isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender);

    final progressPaint = Paint()
      ..color = activeColor
      ..strokeWidth = 12
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final sweepAngle = 2 * math.pi * progress;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweepAngle,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _OpalRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.isBreak != isBreak ||
        oldDelegate.isDark != isDark;
  }
}
