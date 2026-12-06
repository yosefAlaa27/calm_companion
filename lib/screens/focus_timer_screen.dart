import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../l10n/app_localizations.dart';
import '../models/focus_session.dart';
import '../models/focus_settings.dart';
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

  Future<void> _onSelectStrictMode(
    BuildContext context,
    FocusController fc,
    FocusStrictMode mode,
  ) async {
    if (fc.settings.strictMode == mode) return;
    final l10n = AppLocalizations.of(context);
    if (fc.isFocusPhase &&
        (fc.hasStarted || fc.faceDownState != FaceDownState.idle)) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.translate('strict_mode_change_title')),
          content: Text(l10n.translate('strict_mode_change_body')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.translate('cancel')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.translate('confirm')),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await fc.changeStrictMode(mode);
  }

  String _strictModeTitle(AppLocalizations l10n, FocusStrictMode mode) {
    switch (mode) {
      case FocusStrictMode.flexible:
        return l10n.translate('strict_mode_flexible');
      case FocusStrictMode.stayInApp:
        return l10n.translate('strict_mode_stay_in_app');
      case FocusStrictMode.faceDown:
        return l10n.translate('strict_mode_face_down');
    }
  }

  String _strictModeDesc(AppLocalizations l10n, FocusStrictMode mode) {
    switch (mode) {
      case FocusStrictMode.flexible:
        return l10n.translate('strict_mode_flexible_desc');
      case FocusStrictMode.stayInApp:
        return l10n.translate('strict_mode_stay_in_app_desc');
      case FocusStrictMode.faceDown:
        return l10n.translate('strict_mode_face_down_desc');
    }
  }

  String _strictModeShortLabel(FocusStrictMode mode) {
    switch (mode) {
      case FocusStrictMode.flexible:
        return 'الوضع: مرن';
      case FocusStrictMode.stayInApp:
        return 'الوضع: صارم (التطبيق)';
      case FocusStrictMode.faceDown:
        return 'الوضع: صارم (قلب الهاتف)';
    }
  }

  Future<void> _openStrictModeSheet(
    BuildContext context,
    FocusController fc,
    AppLocalizations l10n,
  ) async {
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: FocusStrictMode.values.map((mode) {
            final selected = fc.settings.strictMode == mode;
            return ListTile(
              leading: Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: selected
                    ? Theme.of(sheetCtx).colorScheme.primary
                    : Theme.of(sheetCtx).colorScheme.onSurfaceVariant,
              ),
              title: Text(
                _strictModeTitle(l10n, mode),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              subtitle: Text(
                _strictModeDesc(l10n, mode),
                style: const TextStyle(fontSize: 12),
              ),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _onSelectStrictMode(context, fc, mode);
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildFailureScreen(
    BuildContext context,
    FocusController fc,
    AppLocalizations l10n,
    bool isDark,
  ) {
    final isAr = l10n.locale.languageCode == 'ar';
    final reasonText = switch (fc.failedReason) {
      'left_app' => isAr
          ? 'غادرت التطبيق لأكثر من 5 ثوانٍ${fc.failedAwaySec != null ? ' (${fc.failedAwaySec} ثانية)' : ''} أثناء وضع البقاء في التطبيق.'
          : 'You left the app for more than 5 seconds during Stay-in-App strict mode.',
      'lifted' => isAr
          ? 'تم رفع الهاتف لأكثر من 5 ثوانٍ أثناء وضع قلب الهاتف.'
          : 'Phone was lifted for more than 5 seconds during Face-Down strict mode.',
      'killed' => isAr
          ? 'تم إغلاق التطبيق أثناء جلسة التركيز الصارمة.'
          : 'The app was closed during a strict-mode focus session.',
      _ => fc.lastResetMessage ?? '',
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: MizanColors.clayTerracotta.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.cancel_outlined,
                    size: 40,
                    color: MizanColors.clayTerracotta,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  isAr ? 'فشلت جلسة التركيز' : 'Focus Session Failed',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  reasonText,
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark
                        ? MizanColors.textSecondaryDark
                        : MizanColors.textSecondaryLight,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: fc.dismissFailure,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(
                      isAr ? 'بدء جلسة جديدة' : 'Start New Session',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);

    return AnimatedBuilder(
      animation: focusController,
      builder: (context, _) {
        final fc = focusController;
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
            child: fc.isFailed
                ? _buildFailureScreen(context, fc, l10n, isDark)
                : ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 108),
              children: [
                // Single Compact Strict Mode Pill
                Center(
                  child: ActionChip(
                    avatar: Icon(
                      Icons.shield_outlined,
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    label: Text(
                      '${_strictModeShortLabel(fc.settings.strictMode)} ▾',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    onPressed: () => _openStrictModeSheet(context, fc, l10n),
                  ),
                ),
                if (fc.settings.strictMode == FocusStrictMode.flexible)
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.translate('keep_screen_on'),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    value: fc.settings.keepScreenOnInFlexible,
                    onChanged: (v) => fc.updateSettings(
                      fc.settings.copyWith(keepScreenOnInFlexible: v),
                    ),
                  ),
                if (fc.settings.strictMode == FocusStrictMode.faceDown &&
                    !fc.isAccelerometerSupported)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.translate('face_down_web_note'),
                          style: TextStyle(
                            fontSize: 11,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Switch(
                        value: fc.simulatedFaceDown,
                        onChanged: fc.setSimulatedFaceDown,
                      ),
                    ],
                  ),
                const SizedBox(height: 8),

                // Reset / Face-down status banners
                if (fc.lastResetMessage != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: MizanColors.clayTerracotta.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: MizanColors.clayTerracotta),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Symbols.warning,
                          size: 18,
                          color: MizanColors.clayTerracotta,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            fc.lastResetMessage!,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: fc.clearLastResetMessage,
                        ),
                      ],
                    ),
                  ),

                if (fc.isFocusPhase &&
                    fc.faceDownState == FaceDownState.waitingForFaceDown)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (isDark
                              ? MizanColors.primaryLavenderDark
                              : MizanColors.primaryLavender)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      l10n.translate('face_down_waiting'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),

                if (fc.isFocusPhase &&
                    fc.faceDownState == FaceDownState.warning)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: MizanColors.clayTerracotta.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: MizanColors.clayTerracotta),
                    ),
                    child: Text(
                      '${l10n.translate('face_down_warning')} ${fc.warningRemainingSec}s',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: MizanColors.clayTerracotta,
                      ),
                    ),
                  ),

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
                            InkWell(
                              key: const Key('focus_timer_category_pill'),
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _showCategoryPickerSheet(
                                context,
                                fc,
                                l10n.locale.languageCode == 'ar',
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: (isDark
                                          ? MizanColors.primaryLavenderDark
                                          : MizanColors.primaryLavender)
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      fc.selectedCategoryId.isEmpty ||
                                              fc.selectedCategoryId ==
                                                  'uncategorized'
                                          ? (l10n.locale.languageCode == 'ar'
                                              ? 'التصنيف'
                                              : 'Category')
                                          : fc.selectedCategoryName,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? MizanColors.primaryLavenderDark
                                            : MizanColors.primaryLavender,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 16,
                                      color: isDark
                                          ? MizanColors.primaryLavenderDark
                                          : MizanColors.primaryLavender,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 28),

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

Future<void> _showCategoryPickerSheet(
  BuildContext context,
  FocusController fc,
  bool isAr,
) async {
  final searchController = TextEditingController();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          final query = searchController.text.trim();
          final queryLower = query.toLowerCase();
          final categories = fc.categories;
          final filtered = queryLower.isEmpty
              ? categories
              : categories
                  .where((c) => c.name.toLowerCase().contains(queryLower))
                  .toList();
          final exactExists = categories.any(
            (c) => c.name.trim().toLowerCase() == queryLower,
          );

          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              4,
              16,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isAr ? 'اختر التصنيف' : 'Select Category',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: searchController,
                  decoration: InputDecoration(
                    hintText: isAr
                        ? 'ابحث أو اكتب اسماً لإنشاء تصنيف جديد...'
                        : 'Search or type a new category...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 10),
                if (query.isNotEmpty && !exactExists)
                  ListTile(
                    key: const Key('focus_create_category_action'),
                    leading: const Icon(Icons.add_circle_outline_rounded),
                    title: Text(
                      isAr
                          ? 'إنشاء تصنيف جديد: «$query»'
                          : 'Create new category: "$query"',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    onTap: () async {
                      final created = await fc.addCategory(query);
                      if (created != null) {
                        fc.selectCategory(created.id);
                      }
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      ListTile(
                        leading: const Icon(Icons.label_off_outlined),
                        title: Text(isAr ? 'غير مصنّف' : 'Uncategorized'),
                        trailing: fc.selectedCategoryId.isEmpty ||
                                fc.selectedCategoryId == 'uncategorized'
                            ? const Icon(Icons.check_rounded)
                            : null,
                        onTap: () {
                          fc.selectCategory('');
                          Navigator.of(ctx).pop();
                        },
                      ),
                      ...filtered.map((cat) {
                        final selected = cat.id == fc.selectedCategoryId;
                        return ListTile(
                          leading: Icon(
                            Icons.circle,
                            size: 12,
                            color: Color(cat.colorValue),
                          ),
                          title: Text(cat.name),
                          trailing: selected ? const Icon(Icons.check_rounded) : null,
                          onTap: () {
                            fc.selectCategory(cat.id);
                            Navigator.of(ctx).pop();
                          },
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
  searchController.dispose();
}
