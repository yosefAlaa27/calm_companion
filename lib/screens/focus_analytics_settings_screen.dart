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

  String _periodTitle() {
    final now = DateTime.now();
    if (_period == 'day') {
      final d = DateTime(now.year, now.month, now.day)
          .add(Duration(days: _periodOffset));
      return DateFormat.yMMMd('ar').format(d);
    } else if (_period == 'week') {
      final start = DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: now.weekday % 7))
          .add(Duration(days: _periodOffset * 7));
      final end = start.add(const Duration(days: 6));
      return '${DateFormat.MMMd('ar').format(start)} - ${DateFormat.MMMd('ar').format(end)}';
    } else {
      final m = DateTime(now.year, now.month + _periodOffset, 1);
      return DateFormat.yMMMM('ar').format(m);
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ إعدادات المؤقت')),
      );
    }
  }

  Future<void> _showAddOrRenameCategoryDialog({
    String? existingId,
    String initialName = '',
  }) async {
    final ctrl = TextEditingController(text: initialName);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existingId == null ? 'إضافة تصنيف' : 'تعديل التصنيف'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'اسم التصنيف...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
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
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final content = Scaffold(
      appBar: AppBar(
        title: const Text('التحليلات والإعدادات'),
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
                        segments: const [
                          ButtonSegment(value: 'day', label: Text('يوم')),
                          ButtonSegment(value: 'week', label: Text('أسبوع')),
                          ButtonSegment(value: 'month', label: Text('شهر')),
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
                            icon: const Icon(Symbols.chevron_left),
                            onPressed: () => setState(() => _periodOffset--),
                          ),
                          Text(
                            _periodTitle(),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Symbols.chevron_right),
                            onPressed: _periodOffset < 0
                                ? () => setState(() => _periodOffset++)
                                : null,
                          ),
                        ],
                      ),
                      const Divider(),
                      if (byCategory.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('لا توجد جلسات تركيز في هذه الفترة.'),
                        )
                      else
                        ...byCategory.entries.map((entry) {
                          final catName =
                              widget.storageService.resolveCategoryName(entry.key);
                          final totalMins = entry.value.fold<int>(
                              0, (sum, s) => sum + (s.actualSec ~/ 60));
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Symbols.category, size: 18),
                            title: Text(catName,
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            trailing: Text(
                              '$totalMins د • ${entry.value.length} جلسات',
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
                            icon: const Icon(Symbols.chevron_left),
                            onPressed: () => setState(() {
                              _calendarMonth = DateTime(
                                _calendarMonth.year,
                                _calendarMonth.month - 1,
                              );
                            }),
                          ),
                          Text(
                            DateFormat.yMMMM('ar').format(_calendarMonth),
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Symbols.chevron_right),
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
                        'جلسات ${DateFormat.yMMMd('ar').format(_selectedDay)} (${selectedDaySessions.length})',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (selectedDaySessions.isEmpty)
                        const Text('لا توجد جلسات في هذا اليوم.',
                            style: TextStyle(fontSize: 12))
                      else
                        ...selectedDaySessions.map((s) {
                          final catName =
                              widget.storageService.resolveCategoryName(s.categoryId);
                          final mins = (s.actualSec / 60).toStringAsFixed(1);
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(catName,
                                    style: const TextStyle(
                                        fontSize: 12.5, fontWeight: FontWeight.w600)),
                                Text('$mins دقيقة',
                                    style: const TextStyle(fontSize: 12.5)),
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
                      const Text(
                        'إعدادات المؤقت',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _focusMinCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'التركيز (د)'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _shortBreakCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'قصيرة (د)'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _longBreakCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'طويلة (د)'),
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
                              decoration: const InputDecoration(
                                labelText: 'عدد الجلسات قبل الاستراحة الطويلة',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton(
                            onPressed: _saveDurations,
                            child: const Text('حفظ'),
                          ),
                        ],
                      ),
                      const Divider(height: 22),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('انتقال تلقائي',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          settings.autoTransition
                              ? 'انتقال تلقائي للفترة التالية عند الصفر'
                              : 'متابعة العدّ بعد الصفر (+00:01...)',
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
                        title: const Text('تفعيل الأصوات',
                            style: TextStyle(fontWeight: FontWeight.w600)),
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
                          const Text(
                            'تصنيفات التركيز',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                          TextButton.icon(
                            icon: const Icon(Symbols.add, size: 18),
                            label: const Text('إضافة'),
                            onPressed: () => _showAddOrRenameCategoryDialog(),
                          ),
                        ],
                      ),
                      ...categories.map((cat) {
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 8,
                            backgroundColor: Color(cat.colorValue),
                          ),
                          title: Text(cat.name),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Symbols.edit, size: 18),
                                onPressed: () => _showAddOrRenameCategoryDialog(
                                  existingId: cat.id,
                                  initialName: cat.name,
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
                  ? (isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender)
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
