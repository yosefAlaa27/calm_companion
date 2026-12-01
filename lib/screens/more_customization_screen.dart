import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/habit.dart';
import '../services/sound/sound_service.dart';
import '../services/storage_service.dart';
import '../theme/colors.dart';
import '../theme/tokens.dart';
import '../widgets/phone_frame.dart';

class MoreCustomizationScreen extends StatefulWidget {
  final StorageService storageService;

  const MoreCustomizationScreen({
    super.key,
    required this.storageService,
  });

  @override
  State<MoreCustomizationScreen> createState() => _MoreCustomizationScreenState();
}

class _MoreCustomizationScreenState extends State<MoreCustomizationScreen> {
  late bool _extraJoy;
  late bool _completionSound;
  late bool _allDoneSound;
  late String _completedDisplayMode; // 'bottom', 'inline', 'custom'
  late String _sortMode; // 'period', 'custom'
  late List<Habit> _orderedHabits;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  void _loadSettings() {
    _extraJoy = widget.storageService.loadExtraJoy();
    _completionSound = widget.storageService.loadCompletionSound();
    _allDoneSound = widget.storageService.loadAllDoneSound();
    _completedDisplayMode = widget.storageService.loadCompletedHabitsDisplayMode();
    _sortMode = widget.storageService.loadHabitSortMode();

    final habits = widget.storageService.loadHabits();
    final customOrder = widget.storageService.loadCustomHabitOrder();
    habits.sort((a, b) {
      final ia = customOrder.indexOf(a.id);
      final ib = customOrder.indexOf(b.id);
      if (ia != -1 && ib != -1) return ia.compareTo(ib);
      if (ia != -1) return -1;
      if (ib != -1) return 1;
      return a.earliestPeriod.priority.compareTo(b.earliestPeriod.priority);
    });
    _orderedHabits = habits;
  }

  Future<void> _onReorderHabit(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex--;
    setState(() {
      final item = _orderedHabits.removeAt(oldIndex);
      _orderedHabits.insert(newIndex, item);
    });
    await widget.storageService.saveCustomHabitOrder(
      _orderedHabits.map((h) => h.id).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showCustomOrderList =
        _completedDisplayMode == 'custom' || _sortMode == 'custom';

    final content = Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('more_customization_title')),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          children: [
            // 1. Joy & Sounds Section
            _SectionHeader(title: l10n.translate('joy_sounds_section')),
            const SizedBox(height: 8),

            Container(
              decoration: BoxDecoration(
                color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                ),
              ),
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: MizanColors.starGold.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.auto_awesome_rounded,
                          color: MizanColors.starGold, size: 20),
                    ),
                    title: Text(
                      l10n.translate('extra_joy_title'),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('extra_joy_subtitle'),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                      ),
                    ),
                    value: _extraJoy,
                    activeTrackColor: MizanColors.primaryLavender,
                    onChanged: (val) async {
                      setState(() => _extraJoy = val);
                      await widget.storageService.saveExtraJoy(val);
                    },
                  ),
                  Divider(height: 1, color: isDark ? MizanColors.borderDark : MizanColors.borderLight),
                  SwitchListTile(
                    secondary: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: MizanColors.primaryLavender.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.music_note_rounded,
                          color: MizanColors.primaryLavender, size: 20),
                    ),
                    title: Text(
                      l10n.translate('completion_sound_title'),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('completion_sound_subtitle'),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                      ),
                    ),
                    value: _completionSound,
                    activeTrackColor: MizanColors.primaryLavender,
                    onChanged: (val) async {
                      setState(() => _completionSound = val);
                      await widget.storageService.saveCompletionSound(val);
                      if (val) {
                        SoundService().playHabitCompletionSound();
                      }
                    },
                  ),
                  Divider(height: 1, color: isDark ? MizanColors.borderDark : MizanColors.borderLight),
                  SwitchListTile(
                    secondary: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: MizanColors.oliveSagePrimary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.celebration_rounded,
                          color: MizanColors.oliveSagePrimary, size: 20),
                    ),
                    title: Text(
                      l10n.translate('all_done_sound_title'),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('all_done_sound_subtitle'),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                      ),
                    ),
                    value: _allDoneSound,
                    activeTrackColor: MizanColors.primaryLavender,
                    onChanged: (val) async {
                      setState(() => _allDoneSound = val);
                      await widget.storageService.saveAllDoneSound(val);
                      if (val) {
                        SoundService().playAllDoneSound();
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),

            // 2. Completed Habits Display Mode (Bottom, Inline, Custom)
            _SectionHeader(title: l10n.translate('completed_habits_display_title')),
            const SizedBox(height: 8),

            Container(
              decoration: BoxDecoration(
                color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                ),
              ),
              child: Column(
                children: [
                  RadioListTile<String>(
                    title: Text(
                      l10n.translate('completed_display_bottom'),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('completed_display_bottom_desc'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                      ),
                    ),
                    value: 'bottom',
                    groupValue: _completedDisplayMode,
                    activeColor: MizanColors.primaryLavender,
                    onChanged: (val) async {
                      if (val != null) {
                        setState(() => _completedDisplayMode = val);
                        await widget.storageService.saveCompletedHabitsDisplayMode(val);
                      }
                    },
                  ),
                  Divider(height: 1, color: isDark ? MizanColors.borderDark : MizanColors.borderLight),
                  RadioListTile<String>(
                    title: Text(
                      l10n.translate('completed_display_inline'),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('completed_display_inline_desc'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                      ),
                    ),
                    value: 'inline',
                    groupValue: _completedDisplayMode,
                    activeColor: MizanColors.primaryLavender,
                    onChanged: (val) async {
                      if (val != null) {
                        setState(() => _completedDisplayMode = val);
                        await widget.storageService.saveCompletedHabitsDisplayMode(val);
                      }
                    },
                  ),
                  Divider(height: 1, color: isDark ? MizanColors.borderDark : MizanColors.borderLight),
                  RadioListTile<String>(
                    title: Text(
                      l10n.translate('sort_by_custom'),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('completed_display_custom_desc'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                      ),
                    ),
                    value: 'custom',
                    groupValue: _completedDisplayMode,
                    activeColor: MizanColors.primaryLavender,
                    onChanged: (val) async {
                      if (val != null) {
                        setState(() => _completedDisplayMode = val);
                        await widget.storageService.saveCompletedHabitsDisplayMode(val);
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),

            // 3. Sort Habits By (By time of day, Custom)
            _SectionHeader(title: l10n.translate('sort_habits_title')),
            const SizedBox(height: 8),

            Container(
              decoration: BoxDecoration(
                color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                ),
              ),
              child: Column(
                children: [
                  RadioListTile<String>(
                    title: Text(
                      l10n.translate('sort_by_period'),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('sort_by_period_desc'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                      ),
                    ),
                    value: 'period',
                    groupValue: _sortMode,
                    activeColor: MizanColors.primaryLavender,
                    onChanged: (val) async {
                      if (val != null) {
                        setState(() => _sortMode = val);
                        await widget.storageService.saveHabitSortMode(val);
                      }
                    },
                  ),
                  Divider(height: 1, color: isDark ? MizanColors.borderDark : MizanColors.borderLight),
                  RadioListTile<String>(
                    title: Text(
                      l10n.translate('sort_by_custom'),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('sort_by_custom_desc'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                      ),
                    ),
                    value: 'custom',
                    groupValue: _sortMode,
                    activeColor: MizanColors.primaryLavender,
                    onChanged: (val) async {
                      if (val != null) {
                        setState(() => _sortMode = val);
                        await widget.storageService.saveHabitSortMode(val);
                      }
                    },
                  ),
                ],
              ),
            ),

            // 4. Custom Order Editor (ReorderableListView with explicit ≡ drag handle)
            if (showCustomOrderList && _orderedHabits.isNotEmpty) ...[
              const SizedBox(height: 22),
              _SectionHeader(title: l10n.translate('custom_order_section')),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                  ),
                ),
                child: ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: _orderedHabits.length,
                  onReorder: _onReorderHabit,
                  itemBuilder: (context, idx) {
                    final h = _orderedHabits[idx];
                    return ListTile(
                      key: ValueKey(h.id),
                      dense: true,
                      leading: Icon(h.icon, size: 18, color: Color(h.colorValue)),
                      title: Text(
                        h.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      trailing: ReorderableDragStartListener(
                        index: idx,
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(Icons.drag_handle_rounded, size: 22),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 22),
            _SectionHeader(title: l10n.translate('widget_preview_title')),
            const SizedBox(height: 4),
            Text(
              l10n.translate('widget_preview_subtitle'),
              style: TextStyle(
                fontSize: 11.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            _WidgetColorSelector(
              selectedColor: widget.storageService.loadWidgetColor(),
              onSelected: (key) async {
                await widget.storageService.saveWidgetColor(key);
                if (mounted) setState(() {});
              },
            ),
            const SizedBox(height: 12),
            _HomeWidgetPreviewCard(storageService: widget.storageService),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );

    return PhoneFrame(child: content);
  }
}

class _WidgetColorSelector extends StatelessWidget {
  final String selectedColor;
  final ValueChanged<String> onSelected;

  const _WidgetColorSelector({
    required this.selectedColor,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final options = [
      ('black', 'أسود', MizanTokens.widgetBlackBg),
      ('darkBlue', 'أزرق غامق', MizanTokens.widgetDarkBlueBg),
      ('lightBlue', 'أزرق فاتح', MizanTokens.widgetLightBlueBg),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'لون الويدجت',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: options.map((opt) {
                final (key, label, swatch) = opt;
                final selected = selectedColor == key;
                return ChoiceChip(
                  selected: selected,
                  avatar: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: swatch,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ),
                  label: Text(label),
                  onSelected: (_) => onSelected(key),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeWidgetPreviewCard extends StatefulWidget {
  final StorageService storageService;

  const _HomeWidgetPreviewCard({required this.storageService});

  @override
  State<_HomeWidgetPreviewCard> createState() => _HomeWidgetPreviewCardState();
}

class _HomeWidgetPreviewCardState extends State<_HomeWidgetPreviewCard> {
  HabitPeriod? _selectedPeriod;

  @override
  Widget build(BuildContext context) {
    final colorKey = widget.storageService.loadWidgetColor();
    final isLight = colorKey == 'lightBlue';
    final bgColor = switch (colorKey) {
      'darkBlue' => MizanTokens.widgetDarkBlueBg,
      'lightBlue' => MizanTokens.widgetLightBlueBg,
      _ => MizanTokens.widgetBlackBg,
    };
    final pillColor = switch (colorKey) {
      'darkBlue' => MizanTokens.widgetDarkBluePill,
      'lightBlue' => MizanTokens.widgetLightBluePill,
      _ => MizanTokens.widgetBlackPill,
    };
    final fgColor = isLight ? MizanTokens.widgetLightBlueText : MizanTokens.widgetWhite;
    final activePillBg = fgColor.withValues(alpha: 0.16);

    final today = DateTime.now();
    final startOfWeek = widget.storageService.loadStartOfWeek();
    final habits = widget.storageService
        .loadHabits()
        .where((h) => h.isScheduledFor(today, startOfWeek: startOfWeek))
        .where((h) => _selectedPeriod == null || h.periods.contains(_selectedPeriod))
        .toList();

    Widget periodButton(HabitPeriod period, IconData icon) {
      final active = _selectedPeriod == period;
      return InkWell(
        onTap: () {
          setState(() {
            _selectedPeriod = active ? null : period;
          });
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: active ? activePillBg : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            icon,
            size: 17,
            color: fgColor.withValues(alpha: active ? 1.0 : 0.45),
          ),
        ),
      );
    }

    return Center(
      child: Container(
        width: 240,
        height: 210,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(
          children: [
            Row(
              children: [
                periodButton(HabitPeriod.morning, Icons.wb_sunny_outlined),
                const SizedBox(width: 4),
                periodButton(HabitPeriod.afternoon, Icons.coffee_outlined),
                const SizedBox(width: 4),
                periodButton(HabitPeriod.evening, Icons.nightlight_outlined),
                const Spacer(),
                IconButton(
                  icon: Icon(
                    Icons.refresh_rounded,
                    size: 18,
                    color: fgColor.withValues(alpha: 0.72),
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  onPressed: () => setState(() {}),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: habits.isEmpty
                  ? Center(
                      child: Text(
                        'لا توجد عادات اليوم',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: fgColor.withValues(alpha: 0.6),
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: habits.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (ctx, idx) {
                        final h = habits[idx];
                        final done = h.isCompletedOn(today);
                        final streak = calculateHabitStreak(
                          h,
                          asOf: today,
                          startOfWeek: startOfWeek,
                        );
                        return Row(
                          children: [
                            Icon(
                              h.icon,
                              size: 17,
                              color: h.effectiveAccentColor(
                                isLight
                                    ? MizanTokens.widgetLightBlueText
                                    : Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                h.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: fgColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: pillColor,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '🔥 $streak',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: fgColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: () async {
                                await widget.storageService
                                    .toggleHabitForDate(h.id, today);
                                if (mounted) setState(() {});
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: done
                                      ? MizanTokens.widgetGreen
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: MizanTokens.widgetGreen,
                                    width: 2,
                                  ),
                                ),
                                child: done
                                    ? const Icon(
                                        Icons.check_rounded,
                                        size: 14,
                                        color: MizanTokens.widgetWhite,
                                      )
                                    : null,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender,
        ),
      ),
    );
  }
}
