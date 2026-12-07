import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../l10n/app_localizations.dart';
import '../models/habit.dart';
import '../models/habit_icon_catalog.dart';
import '../services/notification_service.dart';
import '../services/permission_service.dart';
import '../theme/colors.dart';
import '../widgets/full_screen_alert_dialog.dart';
import '../widgets/habit_color_picker_dialog.dart';
import '../widgets/habit_icon_picker_dialog.dart';

class HabitDetailScreen extends StatefulWidget {
  final Habit habit;

  const HabitDetailScreen({super.key, required this.habit});

  @override
  State<HabitDetailScreen> createState() => _HabitDetailScreenState();
}

class _HabitDetailScreenState extends State<HabitDetailScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late Habit _currentHabit;
  late DateTime _selectedMonth;

  final _formKey = GlobalKey<FormState>();
  late TextEditingController _titleController;
  late TextEditingController _targetValueController;
  late TextEditingController _unitController;
  late TextEditingController _subStepInputController;
  late TextEditingController _repeatIntervalController;

  late List<HabitPeriod> _periods;
  late FrequencyType _frequencyType;
  late int _timesPerWeek;
  late int _timesPerMonth;
  late int _repeatInterval;
  late DateTime _startDate;
  late List<int> _specificWeekdays;
  late int _colorValue;
  late int _iconCodePoint;
  late String _iconKey;
  int? _accentColor;
  late bool _hasAlert;
  late bool _isFullScreenAlarm;
  late TimeOfDay _alertTime;
  late bool _isMeasurable;
  late List<SubStep> _subSteps;

  @override
  void initState() {
    super.initState();
    _currentHabit = widget.habit;
    _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
    _tabController = TabController(length: 2, vsync: this);

    _initForm();
  }

  void _initForm() {
    _titleController = TextEditingController(text: _currentHabit.title);
    _targetValueController = TextEditingController(
        text: _currentHabit.targetValue != null ? '${_currentHabit.targetValue}' : '10');
    _unitController = TextEditingController(text: _currentHabit.unit ?? 'pages');
    _subStepInputController = TextEditingController();

    _periods = List.from(_currentHabit.periods);
    _frequencyType = _currentHabit.frequencyType;
    _timesPerWeek = _currentHabit.timesPerWeek;
    _timesPerMonth = _currentHabit.timesPerMonth;
    _repeatInterval = _currentHabit.repeatInterval.clamp(2, 365);
    _repeatIntervalController = TextEditingController(text: '$_repeatInterval');
    _startDate = _currentHabit.startDate ?? _currentHabit.targetDate;
    _specificWeekdays = List.from(_currentHabit.specificWeekdays);
    _colorValue = _currentHabit.colorValue;
    _iconCodePoint = _currentHabit.iconCodePoint;
    _iconKey = _currentHabit.iconKey;
    _accentColor = _currentHabit.accentColor;
    _hasAlert = _currentHabit.hasAlert;
    _isFullScreenAlarm = _currentHabit.isFullScreenAlarm;
    _alertTime = TimeOfDay(hour: _currentHabit.alertHour, minute: _currentHabit.alertMinute);
    _isMeasurable = _currentHabit.isMeasurable;
    _subSteps = List.from(_currentHabit.subSteps);
  }

  Future<void> _openColorPicker() async {
    final picked = await HabitColorPickerDialog.show(context, _colorValue);
    if (picked != null) {
      setState(() {
        _colorValue = picked;
        _accentColor = picked;
      });
    }
  }

  Future<void> _openIconPicker() async {
    final picked = await HabitOutlineIconPickerDialog.show(
      context,
      currentIconKey: _iconKey,
      accentColor: _accentColor,
    );
    if (picked != null) {
      setState(() => _iconKey = picked);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _titleController.dispose();
    _targetValueController.dispose();
    _unitController.dispose();
    _subStepInputController.dispose();
    _repeatIntervalController.dispose();
    super.dispose();
  }

  void _addSubStep() {
    final text = _subStepInputController.text.trim();
    if (text.isNotEmpty) {
      setState(() {
        _subSteps.add(SubStep(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          title: text,
        ));
        _subStepInputController.clear();
      });
    }
  }

  void _removeSubStep(int idx) {
    setState(() => _subSteps.removeAt(idx));
  }

  Future<void> _pickAlertTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _alertTime,
    );
    if (picked != null) {
      setState(() => _alertTime = picked);
    }
  }

  void _previewFullScreenAlert() {
    final dummyHabit = _currentHabit.copyWith(
      title: _titleController.text.trim().isNotEmpty
          ? _titleController.text.trim()
          : _currentHabit.title,
      colorValue: _colorValue,
      iconCodePoint: _iconCodePoint,
      iconKey: _iconKey,
      accentColor: _accentColor,
    );
    FullScreenAlertDialog.show(
      context,
      habit: dummyHabit,
      onComplete: () {},
      onSnooze: () {},
    );
  }

  Future<void> _scheduleTestAlarm10s() async {
    await PermissionService.instance.requestWithExplanationIfNeeded(
      context,
      MizanPermission.notifications,
    );
    if (mounted) {
      await PermissionService.instance.requestWithExplanationIfNeeded(
        context,
        MizanPermission.exactAlarms,
      );
    }
    if (mounted) {
      await PermissionService.instance.requestWithExplanationIfNeeded(
        context,
        MizanPermission.fullScreenIntent,
      );
    }
    final title = _titleController.text.trim().isNotEmpty
        ? _titleController.text.trim()
        : _currentHabit.title;
    await NotificationService.instance.scheduleTestHabitAlarm(
      title: title,
      iconKey: _iconKey,
      accentColor: _accentColor ?? _colorValue,
      seconds: 10,
    );
    if (!mounted) return;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isAr
              ? 'تم ضبط منبّه تجريبي بعد 10 ثوانٍ — يمكنك قفل الشاشة الآن للاختبار.'
              : 'Test alarm scheduled in 10 seconds — lock your phone to test.',
        ),
      ),
    );
  }

  void _saveChanges() {
    if (!_formKey.currentState!.validate()) return;
    if (_periods.isEmpty) _periods = [HabitPeriod.morning];

    final parsedInterval =
        (int.tryParse(_repeatIntervalController.text.trim()) ?? _repeatInterval)
            .clamp(2, 365);

    final updated = _currentHabit.copyWith(
      title: _titleController.text.trim(),
      periods: _periods,
      frequencyType: _frequencyType,
      timesPerWeek: _timesPerWeek,
      timesPerMonth: _timesPerMonth,
      repeatInterval: parsedInterval,
      startDate: _startDate,
      specificWeekdays: _specificWeekdays,
      colorValue: _colorValue,
      iconCodePoint: _iconCodePoint,
      iconKey: _iconKey,
      accentColor: _accentColor,
      hasAlert: _hasAlert,
      isFullScreenAlarm: _isFullScreenAlarm,
      alertHour: _alertTime.hour,
      alertMinute: _alertTime.minute,
      isMeasurable: _isMeasurable,
      targetValue: _isMeasurable
          ? int.tryParse(_targetValueController.text.trim()) ?? 10
          : null,
      unit: _isMeasurable ? _unitController.text.trim() : null,
      subSteps: _subSteps,
    );

    Navigator.of(context).pop(updated);
  }

  void _delete() async {
    final l10n = AppLocalizations.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.translate('delete_confirm_title')),
        content: Text(l10n.translate('delete_confirm_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.translate('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: MizanColors.clayTerracotta,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.translate('delete')),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      Navigator.of(context).pop('delete');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(_currentHabit.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, color: MizanColors.clayTerracotta),
            tooltip: l10n.translate('delete'),
            onPressed: _delete,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Color(_colorValue),
          labelColor: isDark ? MizanColors.textPrimaryDark : MizanColors.textPrimaryLight,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700),
          tabs: [
            Tab(text: l10n.translate('tab_analytics'), icon: const Icon(Icons.bar_chart_rounded)),
            Tab(text: l10n.translate('tab_edit_habit'), icon: const Icon(Icons.tune_rounded)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildAnalyticsTab(l10n, isDark),
          _buildEditTab(l10n, isDark),
        ],
      ),
    );
  }

  Widget _buildAnalyticsTab(AppLocalizations l10n, bool isDark) {
    final rate = _currentHabit.completionRateForMonth(_selectedMonth.year, _selectedMonth.month);
    final ratePercent = (rate * 100).toInt();
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final monthName = DateFormat.yMMMM(isArabic ? 'ar' : 'en').format(_selectedMonth);
    final habitColor = Color(_currentHabit.colorValue);

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        // Summary Cards
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.translate('monthly_rate'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$ratePercent%',
                      style: GoogleFonts.cairo(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: habitColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.translate('total_completions'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_currentHabit.totalCompletions}',
                      style: GoogleFonts.cairo(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: isDark ? MizanColors.textPrimaryDark : MizanColors.textPrimaryLight,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Monthly Calendar Grid Container
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () {
                      setState(() {
                        _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
                      });
                    },
                  ),
                  Text(
                    monthName,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: () {
                      setState(() {
                        _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
                      });
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  l10n.translate('day_mon_short'),
                  l10n.translate('day_tue_short'),
                  l10n.translate('day_wed_short'),
                  l10n.translate('day_thu_short'),
                  l10n.translate('day_fri_short'),
                  l10n.translate('day_sat_short'),
                  l10n.translate('day_sun_short'),
                ].map((d) => SizedBox(
                  width: 34,
                  child: Text(
                    d,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                    ),
                  ),
                )).toList(),
              ),
              const SizedBox(height: 8),

              _buildCalendarDaysGrid(habitColor, isDark),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Consistency Legend
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(shape: BoxShape.circle, color: habitColor),
            ),
            const SizedBox(width: 6),
            Text(l10n.translate('legend_completed'), style: const TextStyle(fontSize: 11.5)),
            const SizedBox(width: 16),
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: MizanColors.clayTerracotta, width: 1.5),
              ),
            ),
            const SizedBox(width: 6),
            Text(l10n.translate('legend_missed'), style: const TextStyle(fontSize: 11.5)),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildCalendarDaysGrid(Color habitColor, bool isDark) {
    final year = _selectedMonth.year;
    final month = _selectedMonth.month;
    final firstDayOfMonth = DateTime(year, month, 1);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final startWeekday = firstDayOfMonth.weekday;
    final now = DateTime.now();

    final List<Widget> dayWidgets = [];

    for (int i = 1; i < startWeekday; i++) {
      dayWidgets.add(const SizedBox(width: 34, height: 34));
    }

    for (int day = 1; day <= daysInMonth; day++) {
      final date = DateTime(year, month, day);
      final isFuture = date.isAfter(now);
      final isScheduled = _currentHabit.isScheduledFor(date);
      final isDone = _currentHabit.isCompletedOn(date);
      final isMissed = isScheduled && !isDone && !isFuture;

      dayWidgets.add(
        Container(
          width: 34,
          height: 34,
          margin: const EdgeInsets.symmetric(vertical: 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDone
                ? habitColor
                : (isMissed
                    ? MizanColors.clayTerracotta.withValues(alpha: 0.12)
                    : Colors.transparent),
            border: isMissed
                ? Border.all(color: MizanColors.clayTerracotta.withValues(alpha: 0.5), width: 1.2)
                : null,
          ),
          child: isDone
              ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
              : Text(
                  '$day',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isMissed ? FontWeight.w700 : FontWeight.w500,
                    color: isFuture
                        ? (isDark ? MizanColors.borderDark : MizanColors.borderLight)
                        : (isMissed
                            ? MizanColors.clayTerracotta
                            : (isDark ? MizanColors.textPrimaryDark : MizanColors.textPrimaryLight)),
                  ),
                ),
        ),
      );
    }

    return Wrap(
      spacing: 4,
      runSpacing: 2,
      alignment: WrapAlignment.start,
      children: dayWidgets,
    );
  }

  Widget _buildEditTab(AppLocalizations l10n, bool isDark) {
    final activeColor = Color(_colorValue);

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        children: [
          // Title
          Text(
            l10n.translate('field_title'),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _titleController,
            decoration: InputDecoration(
              hintText: l10n.translate('field_title_hint'),
            ),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter a title' : null,
          ),
          const SizedBox(height: 18),

          // Color & Icon Customization Row
          Row(
            children: [
              // Color Picker Button
              Expanded(
                child: InkWell(
                  onTap: _openColorPicker,
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: activeColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.translate('custom_color'),
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                l10n.translate('pick_16_colors'),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.palette_outlined, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Icon Picker Button
              Expanded(
                child: InkWell(
                  onTap: _openIconPicker,
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: activeColor.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            HabitIconCatalog.iconForKey(_iconKey),
                            size: 18,
                            color: _accentColor != null
                                ? Color(_accentColor!)
                                : Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.translate('pick_icon'),
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                l10n.translate('search_50_icons'),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.grid_view_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Periods
          Text(
            l10n.translate('time_of_day_periods'),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _buildPeriodChip(HabitPeriod.morning, l10n.translate('period_morning'), Icons.wb_sunny_outlined, activeColor),
              const SizedBox(width: 6),
              _buildPeriodChip(HabitPeriod.afternoon, l10n.translate('period_afternoon'), Icons.wb_twilight_outlined, activeColor),
              const SizedBox(width: 6),
              _buildPeriodChip(HabitPeriod.evening, l10n.translate('period_evening'), Icons.nights_stay_outlined, activeColor),
            ],
          ),
          const SizedBox(height: 18),

          // Repeat Habit Rules (كرر العادة)
          Text(
            l10n.translate('frequency_title'),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: Text(l10n.translate('freq_daily')),
                selected: _frequencyType == FrequencyType.daily,
                onSelected: (s) => setState(() => _frequencyType = FrequencyType.daily),
              ),
              ChoiceChip(
                label: Text(l10n.translate('freq_weekly')),
                selected: _frequencyType == FrequencyType.weeklyDays || _frequencyType == FrequencyType.weeklyTimes,
                onSelected: (s) => setState(() => _frequencyType = FrequencyType.weeklyDays),
              ),
              ChoiceChip(
                label: Text(l10n.translate('freq_every_x_days')),
                selected: _frequencyType == FrequencyType.everyXDays,
                onSelected: (s) => setState(() => _frequencyType = FrequencyType.everyXDays),
              ),
              ChoiceChip(
                label: Text(l10n.translate('freq_once')),
                selected: _frequencyType == FrequencyType.once,
                onSelected: (s) => setState(() => _frequencyType = FrequencyType.once),
              ),
            ],
          ),

          if (_frequencyType == FrequencyType.everyXDays) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.translate('every_x_days_label'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton.filledTonal(
                        icon: const Icon(Icons.remove_rounded, size: 18),
                        onPressed: _repeatInterval > 2
                            ? () {
                                setState(() {
                                  _repeatInterval--;
                                  _repeatIntervalController.text = '$_repeatInterval';
                                });
                              }
                            : null,
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 72,
                        child: TextFormField(
                          controller: _repeatIntervalController,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          onChanged: (v) {
                            final parsed = int.tryParse(v);
                            if (parsed != null) {
                              _repeatInterval = parsed.clamp(2, 365);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        icon: const Icon(Icons.add_rounded, size: 18),
                        onPressed: _repeatInterval < 365
                            ? () {
                                setState(() {
                                  _repeatInterval++;
                                  _repeatIntervalController.text = '$_repeatInterval';
                                });
                              }
                            : null,
                      ),
                      const SizedBox(width: 8),
                      Text(l10n.translate('every_x_days_unit')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text(
                      '${l10n.translate('start_date_label')}: ${Habit.formatDateKey(_startDate)}',
                    ),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _startDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setState(() => _startDate = picked);
                      }
                    },
                  ),
                ],
              ),
            ),
          ],

          // Weekly Details
          if (_frequencyType == FrequencyType.weeklyDays || _frequencyType == FrequencyType.weeklyTimes) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ChoiceChip(
                        label: Text(l10n.translate('freq_specific_days')),
                        selected: _frequencyType == FrequencyType.weeklyDays,
                        onSelected: (s) => setState(() => _frequencyType = FrequencyType.weeklyDays),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(l10n.translate('freq_times_week')),
                        selected: _frequencyType == FrequencyType.weeklyTimes,
                        onSelected: (s) => setState(() => _frequencyType = FrequencyType.weeklyTimes),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  if (_frequencyType == FrequencyType.weeklyDays) ...[
                    Text(
                      l10n.translate('select_weekdays_hint'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 4,
                      children: List.generate(7, (i) {
                        final weekday = i + 1;
                        final dayNames = [
                          l10n.translate('day_mon_short'),
                          l10n.translate('day_tue_short'),
                          l10n.translate('day_wed_short'),
                          l10n.translate('day_thu_short'),
                          l10n.translate('day_fri_short'),
                          l10n.translate('day_sat_short'),
                          l10n.translate('day_sun_short'),
                        ];
                        final isSelected = _specificWeekdays.contains(weekday);
                        return FilterChip(
                          label: Text(dayNames[i]),
                          selected: isSelected,
                          onSelected: (val) {
                            setState(() {
                              if (val) {
                                _specificWeekdays.add(weekday);
                              } else if (_specificWeekdays.length > 1) {
                                _specificWeekdays.remove(weekday);
                              }
                            });
                          },
                        );
                      }),
                    ),
                  ] else ...[
                    // X Times per week (1 | 2 | 3 | 4 | 5 | 6)
                    Text(
                      l10n.translate('times_per_week_title'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: List.generate(6, (i) {
                        final times = i + 1;
                        final isSelected = _timesPerWeek == times;

                        return InkWell(
                          onTap: () => setState(() => _timesPerWeek = times),
                          borderRadius: BorderRadius.circular(10),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: isSelected ? activeColor : (isDark ? MizanColors.darkBg : MizanColors.lightBg),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected ? activeColor : (isDark ? MizanColors.borderDark : MizanColors.borderLight),
                              ),
                            ),
                            child: Center(
                              child: Text(
                                '$times',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: isSelected ? Colors.white : (isDark ? MizanColors.textPrimaryDark : MizanColors.textPrimaryLight),
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.translate('weekly_quota_note'),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontStyle: FontStyle.italic,
                        color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),

          // Sub-habits / Sub-steps
          Text(
            l10n.translate('substeps_title'),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _subStepInputController,
                  decoration: InputDecoration(
                    hintText: l10n.translate('substep_hint'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  onSubmitted: (_) => _addSubStep(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                icon: const Icon(Icons.add_rounded, size: 20),
                onPressed: _addSubStep,
              ),
            ],
          ),
          if (_subSteps.isNotEmpty) ...[
            const SizedBox(height: 8),
            ..._subSteps.asMap().entries.map((entry) {
              final idx = entry.key;
              final step = entry.value;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    const Icon(Icons.subdirectory_arrow_right_rounded, size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(step.title, style: const TextStyle(fontSize: 13)),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 16),
                      onPressed: () => _removeSubStep(idx),
                    ),
                  ],
                ),
              );
            }),
          ],
          const SizedBox(height: 18),

          // Measurable Target / Goal Switch
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              l10n.translate('type_measurable'),
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
            value: _isMeasurable,
            onChanged: (v) => setState(() => _isMeasurable = v),
          ),
          if (_isMeasurable) ...[
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _targetValueController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: l10n.translate('target_value'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _unitController,
                    decoration: InputDecoration(
                      labelText: l10n.translate('target_unit'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],

          // Reminder Alert Switch & Time + Standard vs Full Screen Alarm
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              l10n.translate('reminder_alert_title'),
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
            value: _hasAlert,
            onChanged: (v) async {
              setState(() => _hasAlert = v);
              if (v) {
                if (!mounted) return;
                await PermissionService.instance.requestWithExplanationIfNeeded(
                  context,
                  MizanPermission.notifications,
                );
                if (!mounted) return;
                await PermissionService.instance.requestWithExplanationIfNeeded(
                  context,
                  MizanPermission.exactAlarms,
                );
              }
            },
          ),
          if (_hasAlert) ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.access_time_rounded, size: 16),
                    label: Text(_alertTime.format(context)),
                    onPressed: _pickAlertTime,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: Text(
                      _isFullScreenAlarm
                          ? l10n.translate('alert_alarm')
                          : l10n.translate('alert_notification'),
                    ),
                    selected: _isFullScreenAlarm,
                    onSelected: (s) => setState(() => _isFullScreenAlarm = s),
                  ),
                ),
              ],
            ),
            if (_isFullScreenAlarm) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    onPressed: _previewFullScreenAlert,
                    icon: const Icon(Icons.visibility_rounded, size: 16),
                    label: Text(l10n.translate('preview_fullscreen_alert')),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    onPressed: _scheduleTestAlarm10s,
                    icon: const Icon(Icons.alarm_on_rounded, size: 16),
                    label: Text(
                      l10n.locale.languageCode == 'ar'
                          ? 'تجربة المنبّه (10 ثوانٍ)'
                          : 'Test alarm (10s)',
                    ),
                  ),
                ],
              ),
            ],
          ],
          const SizedBox(height: 28),

          // Save Changes Button
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: activeColor),
            onPressed: _saveChanges,
            child: Text(l10n.translate('save')),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildPeriodChip(HabitPeriod period, String label, IconData icon, Color activeColor) {
    final isSelected = _periods.contains(period);

    return Expanded(
      child: FilterChip(
        avatar: Icon(icon, size: 14, color: isSelected ? Colors.white : activeColor),
        label: Text(label),
        selected: isSelected,
        selectedColor: activeColor,
        checkmarkColor: Colors.white,
        labelStyle: TextStyle(
          fontSize: 11,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          color: isSelected ? Colors.white : null,
        ),
        onSelected: (val) {
          setState(() {
            if (val) {
              if (!_periods.contains(period)) _periods.add(period);
            } else {
              if (_periods.length > 1) {
                _periods.remove(period);
              }
            }
          });
        },
      ),
    );
  }
}
