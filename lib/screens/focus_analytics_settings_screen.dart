import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../l10n/app_localizations.dart';
import '../models/focus_session.dart';
import '../services/focus_controller.dart';
import '../services/storage_service.dart';
import '../theme/colors.dart';
import '../widgets/phone_frame.dart';

class FocusAnalyticsSettingsScreen extends StatefulWidget {
  final StorageService storageService;
  final FocusController focusController;

  const FocusAnalyticsSettingsScreen({
    super.key,
    required this.storageService,
    required this.focusController,
  });

  @override
  State<FocusAnalyticsSettingsScreen> createState() =>
      _FocusAnalyticsSettingsScreenState();
}

class _FocusAnalyticsSettingsScreenState
    extends State<FocusAnalyticsSettingsScreen> {
  String _period = 'day'; // 'day', 'week', 'month'
  int _periodOffset = 0;
  DateTime _calendarMonth = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selectedDay = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );

  late TextEditingController _focusMinCtrl;
  late TextEditingController _shortBreakCtrl;
  late TextEditingController _longBreakCtrl;
  late TextEditingController _sessionsBeforeLongCtrl;

  @override
  void initState() {
    super.initState();
    final s = widget.focusController.settings;
    _focusMinCtrl = TextEditingController(text: '${s.focusMin}');
    _shortBreakCtrl = TextEditingController(text: '${s.shortBreakMin}');
    _longBreakCtrl = TextEditingController(text: '${s.longBreakMin}');
    _sessionsBeforeLongCtrl =
        TextEditingController(text: '${s.sessionsBeforeLongBreak}');
  }

  @override
  void dispose() {
    _focusMinCtrl.dispose();
    _shortBreakCtrl.dispose();
    _longBreakCtrl.dispose();
    _sessionsBeforeLongCtrl.dispose();
    super.dispose();
  }

  List<FocusSession> _filterSessionsForPeriod(List<FocusSession> all) {
    final focusOnly = all.where((s) => s.phaseType == FocusPhaseType.focus);
    final now = DateTime.now();

    if (_period == 'day') {
      final target = DateTime(now.year, now.month, now.day)
          .add(Duration(days: _periodOffset));
      return focusOnly.where((s) {
        return s.startedAt.year == target.year &&
            s.startedAt.month == target.month &&
            s.startedAt.day == target.day;
      }).toList();
    } else if (_period == 'week') {
      final startOfWeek = DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: now.weekday % 7))
          .add(Duration(days: _periodOffset * 7));
      final endOfWeek = startOfWeek.add(const Duration(days: 7));
      return focusOnly.where((s) {
        return !s.startedAt.isBefore(startOfWeek) &&
            s.startedAt.isBefore(endOfWeek);
      }).toList();
    } else {
      final targetMonth = DateTime(now.year, now.month + _periodOffset, 1);
      return focusOnly.where((s) {
        return s.startedAt.year == targetMonth.year &&
            s.startedAt.month == targetMonth.month;
      }).toList();
    }
  }

  String _toLatinDigits(String input) {
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    final buf = StringBuffer();
    for (int i = 0; i < input.length; i++) {
      final idx = arabicIndic.indexOf(input[i]);
      buf.write(idx >= 0 ? '$idx' : input[i]);
    }
    return buf.toString();
  }

  String _formatDate(DateTime d, String localeCode, {bool monthOnly = false, bool short = false}) {
    final pattern = monthOnly
        ? 'MMMM y'
        : (short ? 'd MMM' : 'd MMMM y');
    return _toLatinDigits(DateFormat(pattern, localeCode).format(d));
  }

  String _periodTitle(String localeCode) {
    final now = DateTime.now();
    if (_period == 'day') {
      final d = DateTime(now.year, now.month, now.day)
          .add(Duration(days: _periodOffset));
      return _formatDate(d, localeCode);
    } else if (_period == 'week') {
      final start = DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: now.weekday % 7))
          .add(Duration(days: _periodOffset * 7));
      final end = start.add(const Duration(days: 6));
      return '${_formatDate(start, localeCode, short: true)} - ${_formatDate(end, localeCode, short: true)}';
    } else {
      final m = DateTime(now.year, now.month + _periodOffset, 1);
      return _formatDate(m, localeCode, monthOnly: true);
    }
  }

  Future<void> _saveDurations() async {
    final f = int.tryParse(_focusMinCtrl.text.trim()) ?? 25;
    final sb = int.tryParse(_shortBreakCtrl.text.trim()) ?? 5;
    final lb = int.tryParse(_longBreakCtrl.text.trim()) ?? 15;
    final cnt = int.tryParse(_sessionsBeforeLongCtrl.text.trim()) ?? 4;
    await widget.focusController.updateSettings(
      widget.focusController.settings.copyWith(
        focusMin: f.clamp(1, 180),
        shortBreakMin: sb.clamp(1, 60),
        longBreakMin: lb.clamp(1, 90),
        sessionsBeforeLongBreak: cnt.clamp(1, 10),
      ),
    );
    if (mounted) {
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.translate('focus_settings_saved'))),
      );
    }
  }

  Future<void> _showAddOrRenameCategoryDialog({
    String? existingId,
    String initialName = '',
  }) async {
    final l10n = AppLocalizations.of(context);
    final ctrl = TextEditingController(text: initialName);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          existingId == null
              ? l10n.translate('focus_add_category_title')
              : l10n.translate('focus_edit_category_title'),
        ),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            hintText: l10n.translate('focus_category_name_hint'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.translate('cancel')),
          ),
          ElevatedButton(
            onPressed: () async {
              if (existingId == null) {
                await widget.focusController.addCategory(ctrl.text);
              } else {
                await widget.focusController.renameCategory(existingId, ctrl.text);
              }
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: Text(l10n.translate('save')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final localeCode = l10n.locale.languageCode;
    final isAr = localeCode == 'ar';
    final prevIcon = isAr ? Symbols.chevron_right : Symbols.chevron_left;
    final nextIcon = isAr ? Symbols.chevron_left : Symbols.chevron_right;

    final content = Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('focus_analytics_settings')),
      ),
      body: AnimatedBuilder(
        animation: Listenable.merge([widget.storageService, widget.focusController]),
        builder: (context, _) {
          final allSessions = widget.storageService.loadFocusSessions();
          final periodSessions = _filterSessionsForPeriod(allSessions);
          final settings = widget.focusController.settings;
          final categories = widget.focusController.categories;

          // Per-category aggregation
          final Map<String, List<FocusSession>> byCategory = {};
          for (final s in periodSessions) {
            byCategory.putIfAbsent(s.categoryId, () => []).add(s);
          }

          // Selected day sessions for calendar
          final selectedDaySessions = allSessions.where((s) {
            return s.phaseType == FocusPhaseType.focus &&
                s.startedAt.year == _selectedDay.year &&
                s.startedAt.month == _selectedDay.month &&
                s.startedAt.day == _selectedDay.day;
          }).toList();

          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            children: [
              // TOP: Period Segmented Control (يوم / أسبوع / شهر) + Prev/Next
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SegmentedButton<String>(
                        segments: [
                          ButtonSegment(
                            value: 'day',
                            label: Text(l10n.translate('focus_period_day')),
                          ),
                          ButtonSegment(
                            value: 'week',
                            label: Text(l10n.translate('focus_period_week')),
                          ),
                          ButtonSegment(
                            value: 'month',
                            label: Text(l10n.translate('focus_period_month')),
                          ),
                        ],
                        selected: {_period},
                        onSelectionChanged: (val) {
                          setState(() {
                            _period = val.first;
                            _periodOffset = 0;
                          });
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: Icon(prevIcon),
                            onPressed: () => setState(() => _periodOffset--),
                          ),
                          Text(
                            _periodTitle(localeCode),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          IconButton(
                            icon: Icon(nextIcon),
                            onPressed: _periodOffset < 0
                                ? () => setState(() => _periodOffset++)
                                : null,
                          ),
                        ],
                      ),
                      const Divider(),
                      if (byCategory.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(l10n.translate('focus_no_sessions_period')),
                        )
                      else
                        ...byCategory.entries.map((entry) {
                          final catName = widget.storageService
                              .resolveCategoryName(entry.key, l10n: l10n);
                          final totalMins = entry.value.fold<int>(
                              0, (sum, s) => sum + (s.actualSec ~/ 60));
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Symbols.category, size: 18),
                            title: Text(catName,
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            trailing: Text(
                              l10n.translate(
                                'focus_cat_summary',
                                params: {
                                  'mins': '$totalMins',
                                  'count': '${entry.value.length}',
                                },
                              ),
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          );
                        }),
                      const Divider(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            AppLocalizations.of(context)
                                .translate('focus_interruptions'),
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? MizanColors.textMutedDark
                                  : MizanColors.textMutedLight,
                            ),
                          ),
                          Text(
                            '${widget.focusController.interruptionsCount}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: MizanColors.clayTerracotta,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // MIDDLE: Monthly Calendar
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: Icon(prevIcon),
                            onPressed: () => setState(() {
                              _calendarMonth = DateTime(
                                _calendarMonth.year,
                                _calendarMonth.month - 1,
                              );
                            }),
                          ),
                          Text(
                            _formatDate(_calendarMonth, localeCode, monthOnly: true),
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          IconButton(
                            icon: Icon(nextIcon),
                            onPressed: () => setState(() {
                              _calendarMonth = DateTime(
                                _calendarMonth.year,
                                _calendarMonth.month + 1,
                              );
                            }),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _buildCalendarGrid(allSessions, isDark),
                      const Divider(height: 20),
                      Text(
                        l10n.translate(
                          'focus_sessions_for_date',
                          params: {
                            'date': _formatDate(_selectedDay, localeCode),
                            'count': '${selectedDaySessions.length}',
                          },
                        ),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (selectedDaySessions.isEmpty)
                        Text(
                          l10n.translate('focus_no_sessions_day'),
                          style: const TextStyle(fontSize: 12),
                        )
                      else
                        ...selectedDaySessions.map((s) {
                          final catName = widget.storageService
                              .resolveCategoryName(s.categoryId, l10n: l10n);
                          final mins = (s.actualSec / 60).toStringAsFixed(1);
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(catName,
                                    style: const TextStyle(
                                        fontSize: 12.5, fontWeight: FontWeight.w600)),
                                Text(
                                  l10n.translate(
                                    'focus_session_mins',
                                    params: {'mins': mins},
                                  ),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // BOTTOM: Timer Durations, Auto-Transition, Sounds, Categories
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.translate('focus_timer_settings'),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _focusMinCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: l10n.translate('focus_duration_focus_label'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _shortBreakCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: l10n.translate('focus_duration_short_label'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _longBreakCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: l10n.translate('focus_duration_long_label'),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _sessionsBeforeLongCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: l10n.translate('focus_sessions_before_long'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton(
                            onPressed: _saveDurations,
                            child: Text(l10n.translate('save')),
                          ),
                        ],
                      ),
                      const Divider(height: 22),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          l10n.translate('focus_auto_transition'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          settings.autoTransition
                              ? l10n.translate('focus_auto_transition_on')
                              : l10n.translate('focus_auto_transition_off'),
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        value: settings.autoTransition,
                        onChanged: (val) {
                          widget.focusController.updateSettings(
                            settings.copyWith(autoTransition: val),
                          );
                        },
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          l10n.translate('focus_enable_sounds'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        value: settings.soundsEnabled,
                        onChanged: (val) {
                          widget.focusController.updateSettings(
                            settings.copyWith(soundsEnabled: val),
                          );
                        },
                      ),
                      const Divider(height: 22),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            l10n.translate('focus_categories_title'),
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                          TextButton.icon(
                            icon: const Icon(Symbols.add, size: 18),
                            label: Text(l10n.translate('focus_add_category')),
                            onPressed: () => _showAddOrRenameCategoryDialog(),
                          ),
                        ],
                      ),
                      ...categories.map((cat) {
                        final displayName = cat.localizedName(l10n);
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 8,
                            backgroundColor: Color(cat.colorValue),
                          ),
                          title: Text(displayName),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Symbols.edit, size: 18),
                                onPressed: () => _showAddOrRenameCategoryDialog(
                                  existingId: cat.id,
                                  initialName: displayName,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Symbols.delete, size: 18),
                                onPressed: categories.length > 1
                                    ? () => widget.focusController.deleteCategory(cat.id)
                                    : null,
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );

    return PhoneFrame(child: content);
  }

  Widget _buildCalendarGrid(List<FocusSession> allSessions, bool isDark) {
    final year = _calendarMonth.year;
    final month = _calendarMonth.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: List.generate(daysInMonth, (i) {
        final day = i + 1;
        final date = DateTime(year, month, day);
        final hasSession = allSessions.any((s) =>
            s.phaseType == FocusPhaseType.focus &&
            s.startedAt.year == year &&
            s.startedAt.month == month &&
            s.startedAt.day == day);
        final isSelected = _selectedDay.year == year &&
            _selectedDay.month == month &&
            _selectedDay.day == day;

        return InkWell(
          onTap: () => setState(() => _selectedDay = date),
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isSelected
                  ? Theme.of(context).colorScheme.primary
                  : (hasSession
                      ? MizanColors.oliveSagePrimary.withValues(alpha: 0.2)
                      : Colors.transparent),
              border: hasSession && !isSelected
                  ? Border.all(color: MizanColors.oliveSagePrimary, width: 1.3)
                  : null,
            ),
            child: Text(
              '$day',
              style: GoogleFonts.cairo(
                fontSize: 12,
                fontWeight: hasSession || isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? Colors.white
                    : (isDark ? MizanColors.textPrimaryDark : MizanColors.textPrimaryLight),
              ),
            ),
          ),
        );
      }),
    );
  }
}
