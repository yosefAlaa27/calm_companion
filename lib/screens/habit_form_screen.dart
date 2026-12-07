import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/habit.dart';
import '../models/habit_icon_catalog.dart';
import '../services/notification_service.dart';
import '../services/permission_service.dart';
import '../theme/colors.dart';
import '../widgets/full_screen_alert_dialog.dart';
import '../widgets/habit_color_picker_dialog.dart';
import '../widgets/habit_icon_picker_dialog.dart';

class HabitFormScreen extends StatefulWidget {
  final Habit? habit;

  const HabitFormScreen({super.key, this.habit});

  @override
  State<HabitFormScreen> createState() => _HabitFormScreenState();
}

class _HabitFormScreenState extends State<HabitFormScreen> {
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
    final h = widget.habit;
    _titleController = TextEditingController(text: h?.title ?? '');
    _targetValueController =
        TextEditingController(text: h?.targetValue != null ? '${h!.targetValue}' : '10');
    _unitController = TextEditingController(text: h?.unit ?? 'pages');
    _subStepInputController = TextEditingController();

    _periods = h != null ? List.from(h.periods) : [HabitPeriod.morning];
    _frequencyType = h?.frequencyType ?? FrequencyType.daily;
    _timesPerWeek = h?.timesPerWeek ?? 3;
    _timesPerMonth = h?.timesPerMonth ?? 0;
    _repeatInterval = (h?.repeatInterval ?? 2).clamp(2, 365);
    _repeatIntervalController = TextEditingController(text: '$_repeatInterval');
    _startDate = h?.startDate ?? h?.targetDate ?? DateTime.now();
    _specificWeekdays = h != null ? List.from(h.specificWeekdays) : [1, 2, 3, 4, 5, 6, 7];
    _colorValue = h?.colorValue ?? 0xFF6F69AF;
    _iconCodePoint = h?.iconCodePoint ?? Icons.spa_rounded.codePoint;
    _iconKey = h?.iconKey ?? HabitIconCatalog.defaultIconKey;
    _accentColor = h?.accentColor;
    _hasAlert = h?.hasAlert ?? false;
    _isFullScreenAlarm = h?.isFullScreenAlarm ?? false;
    _alertTime = h != null
        ? TimeOfDay(hour: h.alertHour, minute: h.alertMinute)
        : const TimeOfDay(hour: 8, minute: 0);
    _isMeasurable = h?.isMeasurable ?? false;
    _subSteps = h != null ? List.from(h.subSteps) : [];
  }

  @override
  void dispose() {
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

  void _removeSubStep(int index) {
    setState(() {
      _subSteps.removeAt(index);
    });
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

  void _previewFullScreenAlert() {
    final dummyHabit = Habit(
      id: 'preview_alert',
      title: _titleController.text.trim().isNotEmpty
          ? _titleController.text.trim()
          : 'Mizan 360 Alert Preview',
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
        : 'تجربة منبّه العادة';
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

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    if (_periods.isEmpty) _periods = [HabitPeriod.morning];

    final targetVal = _isMeasurable
        ? int.tryParse(_targetValueController.text.trim()) ?? 10
        : null;
    final unitVal = _isMeasurable ? _unitController.text.trim() : null;

    final parsedInterval =
        (int.tryParse(_repeatIntervalController.text.trim()) ?? _repeatInterval)
            .clamp(2, 365);

    final habit = Habit(
      id: widget.habit?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: _titleController.text.trim(),
      targetDate: widget.habit?.targetDate ?? _startDate,
      periods: _periods,
      frequencyType: _frequencyType,
      timesPerWeek: _timesPerWeek,
      timesPerMonth: _timesPerMonth,
      repeatInterval: parsedInterval,
      startDate: _startDate,
      specificWeekdays: _specificWeekdays,
      colorValue: _accentColor ?? _colorValue,
      iconCodePoint: _iconCodePoint,
      iconKey: _iconKey,
      accentColor: _accentColor,
      emoji: widget.habit?.emoji ?? '✅',
      hasAlert: _hasAlert,
      isFullScreenAlarm: _isFullScreenAlarm,
      alertHour: _alertTime.hour,
      alertMinute: _alertTime.minute,
      isMeasurable: _isMeasurable,
      targetValue: targetVal,
      unit: unitVal,
      dailyProgress: widget.habit?.dailyProgress,
      completedDates: widget.habit?.completedDates,
      subSteps: _subSteps,
      createdAt: widget.habit?.createdAt,
    );

    Navigator.of(context).pop(habit);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColor = Color(_colorValue);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.habit == null ? l10n.translate('add_item') : l10n.translate('edit_habit')),
      ),
      body: Form(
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

            // Color & Icon Customization Row (Match Screenshot 1 & 2)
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
                            width: 30,
                            height: 30,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: activeColor.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              HabitIconCatalog.iconForKey(_iconKey),
                              size: 19,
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
                                  l10n.locale.languageCode == 'ar'
                                      ? 'اختر الأيقونة'
                                      : 'Choose Icon',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  l10n.locale.languageCode == 'ar'
                                      ? '50 أيقونة مصنّفة'
                                      : '50 grouped icons',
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

            // Time-of-Day Periods (Morning / Afternoon / Evening)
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

            // Repeat Habit Rules (كرر العادة - Match Screenshot)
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

            // Every X Days Details (2-365 stepper/field + startDate picker)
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
                            validator: (v) {
                              if (_frequencyType != FrequencyType.everyXDays) return null;
                              final parsed = int.tryParse((v ?? '').trim());
                              if (parsed == null || parsed < 2 || parsed > 365) {
                                return '2–365';
                              }
                              return null;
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

            // Weekly Details (Specific Days vs X Times Per Week)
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

            // Sub-habits / Sub-steps Section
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

            // Measurable Target Switch
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.translate('type_measurable'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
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
                      decoration: InputDecoration(labelText: l10n.translate('target_value')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _unitController,
                      decoration: InputDecoration(labelText: l10n.translate('target_unit')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            // Reminder Alert Switch & Time + Full Screen Preview
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.translate('reminder_alert_title'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              value: _hasAlert,
              onChanged: (v) async {
                setState(() => _hasAlert = v);
                if (v && context.mounted) {
                  await PermissionService.instance.requestWithExplanationIfNeeded(
                    context,
                    MizanPermission.notifications,
                  );
                  if (context.mounted) {
                    await PermissionService.instance.requestWithExplanationIfNeeded(
                      context,
                      MizanPermission.exactAlarms,
                    );
                  }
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
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  l10n.locale.languageCode == 'ar'
                      ? 'تنبيه بملء الشاشة'
                      : 'Full-screen alert',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  l10n.locale.languageCode == 'ar'
                      ? 'يظهر كمنبّه كامل حتى عند قفل الهاتف'
                      : 'Shows full-screen even on the lock screen',
                  style: const TextStyle(fontSize: 11.5),
                ),
                value: _isFullScreenAlarm,
                onChanged: (s) async {
                  setState(() => _isFullScreenAlarm = s);
                  if (s && context.mounted) {
                    await PermissionService.instance
                        .requestWithExplanationIfNeeded(
                      context,
                      MizanPermission.fullScreenIntent,
                    );
                    if (context.mounted) {
                      await PermissionService.instance
                          .requestWithExplanationIfNeeded(
                        context,
                        MizanPermission.overlayAccess,
                      );
                    }
                  }
                },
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

            // Save Button
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: activeColor),
              onPressed: _save,
              child: Text(l10n.translate('save')),
            ),
            const SizedBox(height: 24),
          ],
        ),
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
