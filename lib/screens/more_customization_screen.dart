import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/sound/sound_service.dart';
import '../services/storage_service.dart';
import '../theme/colors.dart';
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
  late String _completedDisplayMode; // 'bottom', 'hide', 'inline'
  late String _sortMode; // 'period', 'color', 'title'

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
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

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
            // 1. Joy & Sounds Section (فرحة وأصوات)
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
                  // Extra Joy Confetti Toggle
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
                  Divider(
                    height: 1,
                    color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                  ),

                  // Completion Sound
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
                  Divider(
                    height: 1,
                    color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                  ),

                  // All-Done Sound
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

            // 2. Completed Habits Display Mode (كيفية إظهار العادات المنجزة)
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
                  Divider(
                    height: 1,
                    color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                  ),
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
                  Divider(
                    height: 1,
                    color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                  ),
                  RadioListTile<String>(
                    title: Text(
                      l10n.translate('completed_display_hide'),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('completed_display_hide_desc'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                      ),
                    ),
                    value: 'hide',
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

            // 3. Sort Habits By (ترتيب العادات حسب)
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
                  Divider(
                    height: 1,
                    color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                  ),
                  RadioListTile<String>(
                    title: Text(
                      l10n.translate('sort_by_color'),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('sort_by_color_desc'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                      ),
                    ),
                    value: 'color',
                    groupValue: _sortMode,
                    activeColor: MizanColors.primaryLavender,
                    onChanged: (val) async {
                      if (val != null) {
                        setState(() => _sortMode = val);
                        await widget.storageService.saveHabitSortMode(val);
                      }
                    },
                  ),
                  Divider(
                    height: 1,
                    color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                  ),
                  RadioListTile<String>(
                    title: Text(
                      l10n.translate('sort_by_title'),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('sort_by_title_desc'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                      ),
                    ),
                    value: 'title',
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
            const SizedBox(height: 24),
          ],
        ),
      ),
    );

    return PhoneFrame(child: content);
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
