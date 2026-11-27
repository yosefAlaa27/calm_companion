import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../models/focus_session.dart';
import '../services/focus_controller.dart';
import '../services/storage_service.dart';
import '../theme/colors.dart';
import 'focus_analytics_settings_screen.dart';

class FocusTimerScreen extends StatelessWidget {
  final StorageService storageService;
  final FocusController focusController;

  const FocusTimerScreen({
    super.key,
    required this.storageService,
    required this.focusController,
  });

  String _phaseLabel(FocusController fc) {
    final total = fc.settings.sessionsBeforeLongBreak;
    switch (fc.phaseType) {
      case FocusPhaseType.focus:
        return 'جلسة تركيز ${fc.cycleIndex + 1}/$total';
      case FocusPhaseType.shortBreak:
        return 'استراحة قصيرة';
      case FocusPhaseType.longBreak:
        return 'استراحة طويلة';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: focusController,
      builder: (context, _) {
        final fc = focusController;
        final categories = fc.categories;
        final isBreak = fc.phaseType != FocusPhaseType.focus;

        return Scaffold(
          appBar: AppBar(
            title: const Text('مؤقت التركيز'),
            actions: [
              TextButton.icon(
                icon: const Icon(Symbols.analytics, size: 20),
                label: const Text('التحليلات والإعدادات'),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => FocusAnalyticsSettingsScreen(
                        storageService: storageService,
                        focusController: focusController,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              children: [
                // Cycle Indicators
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(fc.settings.sessionsBeforeLongBreak, (i) {
                    final isCurrent = fc.cycleIndex == i;
                    final isPast = fc.cycleIndex > i;
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: isCurrent ? 22 : 10,
                      height: 9,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        color: isCurrent
                            ? (isDark
                                ? MizanColors.primaryLavenderDark
                                : MizanColors.primaryLavender)
                            : (isPast
                                ? MizanColors.oliveSagePrimary
                                : (isDark ? MizanColors.borderDark : MizanColors.borderLight)),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    _phaseLabel(fc),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isBreak
                          ? MizanColors.clayTerracotta
                          : (isDark
                              ? MizanColors.primaryLavenderDark
                              : MizanColors.primaryLavender),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Countdown Ring
                Center(
                  child: SizedBox(
                    width: 230,
                    height: 230,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(230, 230),
                          painter: _FocusRingPainter(
                            progress: fc.progress,
                            isBreak: isBreak,
                            isOvertime: fc.isInOvertime,
                            isDark: isDark,
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              fc.formattedTime,
                              style: GoogleFonts.cairo(
                                fontSize: 42,
                                fontWeight: FontWeight.w700,
                                color: fc.isInOvertime
                                    ? MizanColors.clayTerracotta
                                    : (isDark
                                        ? MizanColors.textPrimaryDark
                                        : MizanColors.textPrimaryLight),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                              decoration: BoxDecoration(
                                color: (isDark
                                        ? MizanColors.primaryLavenderDark
                                        : MizanColors.primaryLavender)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                fc.selectedCategoryName,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? MizanColors.primaryLavenderDark
                                      : MizanColors.primaryLavender,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),

                // Category Selector
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: categories.map((cat) {
                    final selected = cat.id == fc.selectedCategoryId;
                    return ChoiceChip(
                      label: Text(cat.name),
                      selected: selected,
                      onSelected: (_) => fc.selectCategory(cat.id),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 24),

                // Controls: Reset, Center Action (ابدأ التركيز / إيقاف / انتقال للفترة التالية), Next
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(
                      iconSize: 22,
                      padding: const EdgeInsets.all(14),
                      icon: const Icon(Symbols.refresh),
                      tooltip: 'إعادة ضبط',
                      onPressed: fc.reset,
                    ),
                    const SizedBox(width: 14),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: fc.isInOvertime
                            ? MizanColors.oliveSagePrimary
                            : (fc.isRunning
                                ? MizanColors.clayTerracotta
                                : (isDark
                                    ? MizanColors.primaryLavenderDark
                                    : MizanColors.primaryLavender)),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      icon: Icon(
                        fc.isInOvertime
                            ? Symbols.skip_next
                            : (fc.isRunning ? Symbols.pause : Symbols.play_arrow),
                        size: 24,
                      ),
                      label: Text(
                        fc.isInOvertime
                            ? 'انتقال للفترة التالية'
                            : (fc.isRunning ? 'إيقاف' : 'ابدأ التركيز'),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      onPressed: () {
                        if (fc.isInOvertime) {
                          fc.advanceToNextPhase(autoStart: true);
                        } else if (fc.isRunning) {
                          fc.pause();
                        } else {
                          fc.start();
                        }
                      },
                    ),
                    const SizedBox(width: 14),
                    IconButton.filledTonal(
                      iconSize: 22,
                      padding: const EdgeInsets.all(14),
                      icon: const Icon(Symbols.skip_next),
                      tooltip: 'تخطي',
                      onPressed: () => fc.advanceToNextPhase(autoStart: false),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FocusRingPainter extends CustomPainter {
  final double progress;
  final bool isBreak;
  final bool isOvertime;
  final bool isDark;

  _FocusRingPainter({
    required this.progress,
    required this.isBreak,
    required this.isOvertime,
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

    final activeColor = isOvertime
        ? MizanColors.clayTerracotta
        : (isBreak
            ? MizanColors.oliveSagePrimary
            : (isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender));

    final progressPaint = Paint()
      ..color = activeColor
      ..strokeWidth = 12
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _FocusRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.isBreak != isBreak ||
        oldDelegate.isOvertime != isOvertime ||
        oldDelegate.isDark != isDark;
  }
}
