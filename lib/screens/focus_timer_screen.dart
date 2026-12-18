import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../l10n/app_localizations.dart';
import '../models/focus_session.dart';
import '../models/focus_settings.dart';
import '../services/focus_controller.dart';
import '../services/sound/focus_ambient_player.dart';
import '../services/storage_service.dart';
import '../theme/colors.dart';
import 'focus_analytics_settings_screen.dart';

class FocusTimerScreen extends StatelessWidget {
  final StorageService storageService;
  final FocusController focusController;
  final bool embedded;

  const FocusTimerScreen({
    super.key,
    required this.storageService,
    required this.focusController,
    this.embedded = false,
  });

  String _phaseLabel(AppLocalizations l10n, FocusController fc) {
    final total = fc.settings.sessionsBeforeLongBreak;
    switch (fc.phaseType) {
      case FocusPhaseType.focus:
        return l10n.translate(
          'focus_phase_session',
          params: {'current': '${fc.cycleIndex + 1}', 'total': '$total'},
        );
      case FocusPhaseType.shortBreak:
        return l10n.translate('focus_phase_short_break');
      case FocusPhaseType.longBreak:
        return l10n.translate('focus_phase_long_break');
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

  String _strictModeShortLabel(AppLocalizations l10n, FocusStrictMode mode) {
    switch (mode) {
      case FocusStrictMode.flexible:
        return l10n.translate('focus_mode_short_flexible');
      case FocusStrictMode.stayInApp:
        return l10n.translate('focus_mode_short_stay_in_app');
      case FocusStrictMode.faceDown:
        return l10n.translate('focus_mode_short_face_down');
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
    final reasonText = switch (fc.failedReason) {
      'left_app' => fc.failedAwaySec != null
          ? l10n.translate(
              'focus_failed_left_app_sec',
              params: {'sec': '${fc.failedAwaySec}'},
            )
          : l10n.translate('focus_failed_left_app'),
      'lifted' => l10n.translate('focus_failed_lifted'),
      'killed' => l10n.translate('focus_failed_killed'),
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
                  l10n.translate('focus_failed_title'),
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
                      l10n.translate('focus_start_new_session'),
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
          appBar: embedded
              ? null
              : AppBar(
                  title: Text(l10n.translate('focus_timer_title')),
                  actions: [
                    TextButton.icon(
                      icon: const Icon(Symbols.analytics, size: 20),
                      label: Text(l10n.translate('focus_analytics_settings')),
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
            top: !embedded,
            bottom: false,
            child: fc.isFailed
                ? _buildFailureScreen(context, fc, l10n, isDark)
                : ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 102),
              children: [
                // Single Compact Strict Mode Pill + Focus Sound Button in corner below title
                Row(
                  children: [
                    IconButton(
                      key: const Key('focus_sound_picker_btn'),
                      visualDensity: VisualDensity.compact,
                      tooltip: l10n.translate('focus_sounds_title'),
                      icon: Icon(
                        fc.settings.ambientSoundId != FocusAmbientCatalog.noneId
                            ? Icons.music_note_rounded
                            : Icons.music_note_outlined,
                        size: 21,
                        color: fc.settings.ambientSoundId !=
                                FocusAmbientCatalog.noneId
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      onPressed: () => _showFocusSoundSheet(context, fc, l10n),
                    ),
                    Expanded(
                      child: Center(
                        child: ActionChip(
                          avatar: Icon(
                            Icons.shield_outlined,
                            size: 16,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          label: Text(
                            '${_strictModeShortLabel(l10n, fc.settings.strictMode)} ▾',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          onPressed: () =>
                              _openStrictModeSheet(context, fc, l10n),
                        ),
                      ),
                    ),
                    const SizedBox(width: 40),
                  ],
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
                      color: Theme.of(context)
                          .colorScheme
                          .primary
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
                            ? Theme.of(context).colorScheme.primary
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
                    _phaseLabel(l10n, fc),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isBreak
                          ? MizanColors.clayTerracotta
                          : Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Countdown Ring
                Center(
                  child: SizedBox(
                    width: 208,
                    height: 208,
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
                            primaryColor: Theme.of(context).colorScheme.primary,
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
                                l10n,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primary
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
                                          ? l10n.translate('focus_category')
                                          : storageService.resolveCategoryName(
                                              fc.selectedCategoryId,
                                              l10n: l10n,
                                            ),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Theme.of(context).colorScheme.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 16,
                                      color: Theme.of(context).colorScheme.primary,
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
                      tooltip: l10n.translate('focus_reset'),
                      onPressed: fc.reset,
                    ),
                    const SizedBox(width: 14),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: fc.isInOvertime
                            ? MizanColors.oliveSagePrimary
                            : (fc.isRunning
                                ? MizanColors.clayTerracotta
                                : Theme.of(context).colorScheme.primary),
                        foregroundColor: fc.isInOvertime || fc.isRunning
                            ? Colors.white
                            : Theme.of(context).colorScheme.onPrimary,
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
                            ? l10n.translate('focus_next_phase')
                            : (fc.isRunning
                                ? l10n.translate('focus_pause')
                                : l10n.translate('focus_start')),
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
                      tooltip: l10n.translate('focus_skip'),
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
  final Color primaryColor;

  _FocusRingPainter({
    required this.progress,
    required this.isBreak,
    required this.isOvertime,
    required this.isDark,
    required this.primaryColor,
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
        : (isBreak ? MizanColors.oliveSagePrimary : primaryColor);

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
        oldDelegate.isDark != isDark ||
        oldDelegate.primaryColor != primaryColor;
  }
}

Future<void> _showCategoryPickerSheet(
  BuildContext context,
  FocusController fc,
  AppLocalizations l10n,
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
                  .where((c) =>
                      c.localizedName(l10n).toLowerCase().contains(queryLower) ||
                      c.name.toLowerCase().contains(queryLower))
                  .toList();
          final exactExists = categories.any(
            (c) =>
                c.localizedName(l10n).trim().toLowerCase() == queryLower ||
                c.name.trim().toLowerCase() == queryLower,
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
                  l10n.translate('focus_select_category'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: searchController,
                  decoration: InputDecoration(
                    hintText: l10n.translate('focus_search_category_hint'),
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
                      l10n.translate(
                        'focus_create_category',
                        params: {'name': query},
                      ),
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
                        title: Text(l10n.translate('focus_uncategorized')),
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
                          title: Text(cat.localizedName(l10n)),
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

Future<void> _showFocusSoundSheet(
  BuildContext context,
  FocusController fc,
  AppLocalizations l10n,
) async {
  final player = FocusAmbientPlayer.instance;
  player.refreshCachedIds();
  player.lastErrorKey.value = null;
  final scheme = Theme.of(context).colorScheme;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final selectedId = fc.settings.ambientSoundId;
        final volume = fc.settings.ambientVolume;
        return ValueListenableBuilder<Map<String, double>>(
          valueListenable: player.downloadProgress,
          builder: (ctx, progressMap, _) {
            return ValueListenableBuilder<Set<String>>(
              valueListenable: player.cachedIds,
              builder: (ctx, cachedSet, _) {
                return ValueListenableBuilder<String?>(
                  valueListenable: player.lastErrorKey,
                  builder: (ctx, errorKey, _) {
                    final previewingId = player.previewingId;
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: scheme.primary.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  Icons.spa_rounded,
                                  color: scheme.primary,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.translate('focus_sounds_title'),
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      l10n.translate('focus_sounds_subtitle'),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // Volume Control Card
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: scheme.outline),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  volume <= 0.01
                                      ? Icons.volume_off_rounded
                                      : Icons.volume_up_rounded,
                                  size: 19,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  l10n.translate('focus_sound_volume'),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Expanded(
                                  child: Slider(
                                    key: const Key('focus_sound_volume_slider'),
                                    value: volume,
                                    min: 0.0,
                                    max: 1.0,
                                    onChanged: (v) {
                                      player.setVolume(v);
                                      fc.updateSettings(
                                        fc.settings.copyWith(ambientVolume: v),
                                      );
                                      setSheetState(() {});
                                    },
                                  ),
                                ),
                                SizedBox(
                                  width: 34,
                                  child: Text(
                                    '${(volume * 100).round()}%',
                                    textAlign: TextAlign.end,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (errorKey != null) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.error.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                l10n.translate(errorKey),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 360),
                            child: ListView.separated(
                              shrinkWrap: true,
                              itemCount: FocusAmbientCatalog.all.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (ctx, index) {
                                final opt = FocusAmbientCatalog.all[index];
                                final isSelected = opt.id == selectedId;
                                final isPreviewing = previewingId == opt.id;
                                final dlProgress = progressMap[opt.id];
                                final isDownloading = dlProgress != null;
                                final isCached = cachedSet.contains(opt.id);
                                return InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () async {
                                    await fc.updateSettings(
                                      fc.settings
                                          .copyWith(ambientSoundId: opt.id),
                                    );
                                    if (opt.isPlayable && !isCached) {
                                      await player.ensureDownloaded(opt.id);
                                    }
                                    if (ctx.mounted) setSheetState(() {});
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? scheme.primary
                                              .withValues(alpha: 0.13)
                                          : scheme.surfaceContainer,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: isSelected
                                            ? scheme.primary
                                            : scheme.outline,
                                        width: isSelected ? 1.4 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 36,
                                          height: 36,
                                          decoration: BoxDecoration(
                                            color: opt.tint
                                                .withValues(alpha: 0.16),
                                            borderRadius:
                                                BorderRadius.circular(11),
                                          ),
                                          child: Icon(
                                            opt.icon,
                                            color: opt.tint,
                                            size: 20,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                l10n.translate(opt.l10nKey),
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: isSelected
                                                      ? FontWeight.w800
                                                      : FontWeight.w600,
                                                ),
                                              ),
                                              if (opt.isPlayable)
                                                Text(
                                                  isDownloading
                                                      ? '${l10n.translate('focus_sound_downloading')} ${(dlProgress * 100).round()}%'
                                                      : (isCached
                                                          ? l10n.translate(
                                                              'focus_sound_cached')
                                                          : l10n.translate(
                                                              'focus_sound_cloud')),
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (isDownloading)
                                          SizedBox(
                                            width: 24,
                                            height: 24,
                                            child: CircularProgressIndicator(
                                              value: dlProgress,
                                              strokeWidth: 2.5,
                                            ),
                                          )
                                        else if (opt.isPlayable)
                                          IconButton(
                                            key: Key(
                                                'focus_sound_preview_${opt.id}'),
                                            icon: Icon(
                                              isPreviewing
                                                  ? Icons.stop_circle_rounded
                                                  : (isCached
                                                      ? Icons
                                                          .play_circle_outline_rounded
                                                      : Icons
                                                          .cloud_download_outlined),
                                              color: isPreviewing
                                                  ? scheme.primary
                                                  : scheme.onSurfaceVariant,
                                            ),
                                            onPressed: () async {
                                              await player.togglePreview(
                                                opt.id,
                                                volume: volume,
                                              );
                                              if (ctx.mounted) {
                                                setSheetState(() {});
                                              }
                                            },
                                          ),
                                        if (isSelected)
                                          Icon(
                                            Icons.check_circle_rounded,
                                            size: 20,
                                            color: scheme.primary,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    ),
  );
  await player.stopPreview();
}
