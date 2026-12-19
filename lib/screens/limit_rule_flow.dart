import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/app_limit_rule.dart';
import '../models/app_usage_info.dart';
import '../services/website_blocker_helper.dart';
import '../widgets/limit_rule_widgets.dart';

/// Curvy/soft flow to create or edit an [AppLimitRule] for one app or a group of apps.
class LimitRuleFlowScreen extends StatefulWidget {
  final AppUsageInfo app;
  final AppLimitRule? existingRule;
  final List<AppUsageInfo>? groupApps;

  const LimitRuleFlowScreen({
    super.key,
    required this.app,
    this.existingRule,
    this.groupApps,
  });

  @override
  State<LimitRuleFlowScreen> createState() => _LimitRuleFlowScreenState();
}

class _LimitRuleFlowScreenState extends State<LimitRuleFlowScreen> {
  int _step = 0; // 0: Method picker, 1: Configure rule
  late LimitMethod _method;

  // Time Limit
  late int _limitHours;
  late int _limitMinutes;
  late LimitPeriod _period;

  // Launch Limit
  late int _allowedLaunches;

  // Wait Timer
  late int _useMinutes;
  late int _waitMinutes;

  // Mindful Pause
  late int _pauseSeconds;
  late int _sessionMinutes;
  late int _sessionsPerDay;

  // Shared schedule
  late Set<int> _activeDays;
  late bool _fullDay;
  late List<TimeIntervalRange> _intervals;

  // Quick Block
  bool _quickUseDuration = true;
  int _quickDays = 0;
  int _quickHours = 0;
  int _quickMinutes = 10;
  late TimeOfDay _quickEndTime;

  // Motivational text
  late TextEditingController _motivationalController;
  bool _motivationalInitialized = false;

  // Phase 2: Multi-app shared counter (default ON for groups)
  late bool _sharedGroupCounter;

  bool get _isGroupMode =>
      widget.groupApps != null && widget.groupApps!.length > 1;

  @override
  void initState() {
    super.initState();
    final r = widget.existingRule;
    // Always start on Step 0 (Choose Restriction Method) for both new rules and edits
    // so users can keep or switch to any restriction method cleanly.
    _step = 0;
    _method = r?.method ?? LimitMethod.useLimit;

    final totalMins = r?.allowedMinutes ?? 30;
    _limitHours = (totalMins ~/ 60).clamp(0, 23);
    _limitMinutes = (totalMins % 60).clamp(0, 59);
    _period = r?.period ?? LimitPeriod.day;

    _allowedLaunches = (r?.allowedLaunches ?? 20).clamp(1, 200);

    _useMinutes = (r?.useMinutes ?? 30).clamp(1, 180);
    _waitMinutes = (r?.waitMinutes ?? 30).clamp(1, 180);

    _pauseSeconds = (r?.pauseSeconds ?? 5).clamp(1, 120);
    _sessionMinutes = (r?.sessionMinutes ?? 5).clamp(1, 120);
    _sessionsPerDay = (r?.sessionsPerDay ?? 10).clamp(1, 50);

    _activeDays = Set<int>.from(r?.activeDays ?? const {1, 2, 3, 4, 5, 6, 7});
    _fullDay = r?.fullDay ?? (_method != LimitMethod.specificIntervals);
    _intervals = List<TimeIntervalRange>.from(r?.intervals ?? const []);

    final defaultEnd = DateTime.now().add(const Duration(minutes: 15));
    _quickEndTime = TimeOfDay(hour: defaultEnd.hour, minute: defaultEnd.minute);

    _motivationalController = TextEditingController(
      text: r?.motivationalText ?? '',
    );
    _motivationalController.addListener(() {
      if (mounted) setState(() {});
    });

    _sharedGroupCounter = r?.sharedGroupCounter ?? _isGroupMode;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_motivationalInitialized) {
      _motivationalInitialized = true;
      if (_motivationalController.text.trim().isEmpty) {
        final l10n = AppLocalizations.of(context);
        _motivationalController.text =
            l10n.translate('limit_motivational_default');
      }
    }
  }

  @override
  void dispose() {
    _motivationalController.dispose();
    super.dispose();
  }

  void _selectMethod(LimitMethod method) {
    final switchingMethod =
        widget.existingRule == null || widget.existingRule!.method != method;
    setState(() {
      _method = method;
      if (switchingMethod) {
        if (method == LimitMethod.specificIntervals) {
          _fullDay = false;
        } else {
          _fullDay = true;
          _intervals = const [];
        }
      }
      _step = 1;
    });
  }

  void _save() {
    final l10n = AppLocalizations.of(context);

    if (_method != LimitMethod.quickBlock && !_fullDay && _intervals.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.translate('limit_interval_required'))),
      );
      return;
    }

    int computedMinutes = _limitHours * 60 + _limitMinutes;
    if (_method == LimitMethod.useLimit && computedMinutes < 1) {
      computedMinutes = 1;
    }
    if (_method == LimitMethod.useLimit &&
        _period == LimitPeriod.hour &&
        computedMinutes > 60) {
      computedMinutes = 60;
    }

    int quickEndMs = 0;
    if (_method == LimitMethod.quickBlock) {
      final now = DateTime.now();
      if (_quickUseDuration) {
        final totalMins = _quickDays * 1440 + _quickHours * 60 + _quickMinutes;
        if (totalMins <= 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.translate('limit_quick_duration_required')),
            ),
          );
          return;
        }
        quickEndMs = now.add(Duration(minutes: totalMins)).millisecondsSinceEpoch;
      } else {
        var target = DateTime(
          now.year,
          now.month,
          now.day,
          _quickEndTime.hour,
          _quickEndTime.minute,
        );
        if (!target.isAfter(now)) {
          target = target.add(const Duration(days: 1));
        }
        quickEndMs = target.millisecondsSinceEpoch;
      }
    }

    final motivational = _motivationalController.text.trim();
    final String? groupId = _isGroupMode
        ? (widget.existingRule?.groupId ??
            'grp_${DateTime.now().millisecondsSinceEpoch}')
        : widget.existingRule?.groupId;

    final bool useShared = _isGroupMode &&
        (_method == LimitMethod.useLimit || _method == LimitMethod.launchCount) &&
        _sharedGroupCounter;

    final bool switchedMethod =
        widget.existingRule != null && widget.existingRule!.method != _method;

    // Clear all obsolete fields belonging to other restriction methods so edited
    // rules never retain stale parameters when switching method types.
    final rule = AppLimitRule(
      packageName: widget.app.packageName,
      method: _method,
      allowedMinutes: _method == LimitMethod.useLimit ? computedMinutes : 0,
      allowedLaunches: _method == LimitMethod.launchCount ? _allowedLaunches : 0,
      period: (_method == LimitMethod.useLimit || _method == LimitMethod.launchCount)
          ? _period
          : LimitPeriod.day,
      useMinutes: _method == LimitMethod.waitTimer ? _useMinutes : 0,
      waitMinutes: _method == LimitMethod.waitTimer ? _waitMinutes : 0,
      pauseSeconds: _method == LimitMethod.mindfulPause ? _pauseSeconds : 5,
      sessionMinutes: _method == LimitMethod.mindfulPause ? _sessionMinutes : 5,
      sessionsPerDay: _method == LimitMethod.mindfulPause ? _sessionsPerDay : 10,
      activeDays: _method == LimitMethod.quickBlock
          ? const {1, 2, 3, 4, 5, 6, 7}
          : (_activeDays.isEmpty ? {1, 2, 3, 4, 5, 6, 7} : _activeDays),
      enabled: switchedMethod ? true : (widget.existingRule?.enabled ?? true),
      fullDay: _method == LimitMethod.quickBlock ? true : _fullDay,
      intervals: _method == LimitMethod.quickBlock ? const [] : _intervals,
      quickBlockEndMs: _method == LimitMethod.quickBlock ? quickEndMs : 0,
      motivationalText: motivational.isEmpty
          ? l10n.translate('limit_motivational_default')
          : motivational,
      groupId: groupId,
      groupNumber: widget.existingRule?.groupNumber ?? 0,
      sharedGroupCounter: useShared,
      pausedUntilMs: switchedMethod ? 0 : (widget.existingRule?.pausedUntilMs ?? 0),
    );

    Navigator.of(context).pop(rule);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;

    final isWebsiteGroup = _isGroupMode &&
        widget.groupApps!.every((a) => isWebsiteRuleKey(a.packageName));
    final headerTitle = _isGroupMode
        ? l10n.translate(
            isWebsiteGroup ? 'limit_multi_apply_websites' : 'limit_multi_apply',
            params: {'count': '${widget.groupApps!.length}'},
          )
        : widget.app.appName;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          headerTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (_step > 0) {
              setState(() => _step = 0);
            } else {
              Navigator.of(context).pop();
            }
          },
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: List.generate(2, (i) {
                  final active = i <= _step;
                  return Expanded(
                    child: Container(
                      height: 5,
                      margin: EdgeInsetsDirectional.only(end: i == 0 ? 6 : 0),
                      decoration: BoxDecoration(
                        color: active
                            ? scheme.primary
                            : scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: _step == 0
                      ? _buildMethodStep(l10n, scheme)
                      : _buildConfigStep(l10n, isAr, scheme),
                ),
              ),
              if (_step == 1) ...[
                const SizedBox(height: 12),
                FilledButton(
                  key: const Key('rule_flow_primary_btn'),
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                  onPressed: _save,
                  child: Text(
                    l10n.translate('limit_save_rule'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMethodStep(AppLocalizations l10n, ColorScheme scheme) {
    final options = [
      (
        LimitMethod.useLimit,
        Icons.timer_outlined,
        l10n.translate('limit_method_time_title'),
        l10n.translate('limit_method_time_desc'),
        scheme.primary,
      ),
      (
        LimitMethod.launchCount,
        Icons.touch_app_outlined,
        l10n.translate('limit_method_launch_title'),
        l10n.translate('limit_method_launch_desc'),
        scheme.secondary,
      ),
      (
        LimitMethod.specificIntervals,
        Icons.date_range_rounded,
        l10n.translate('limit_method_intervals_title'),
        l10n.translate('limit_method_intervals_desc'),
        scheme.primary,
      ),
      (
        LimitMethod.quickBlock,
        Icons.av_timer_rounded,
        l10n.translate('limit_method_quick_title'),
        l10n.translate('limit_method_quick_desc'),
        scheme.tertiary,
      ),
      (
        LimitMethod.mindfulPause,
        Icons.spa_rounded,
        l10n.translate('limit_method_pause_title'),
        l10n.translate('limit_method_pause_desc'),
        scheme.secondary,
      ),
      (
        LimitMethod.waitTimer,
        Icons.hourglass_bottom_rounded,
        l10n.translate('limit_method_wait_title'),
        l10n.translate('limit_method_wait_desc'),
        scheme.tertiary,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.translate('limit_choose_method'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 14),
        ...options.map((opt) {
          final selected = _method == opt.$1;
          final accent = opt.$5;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              key: Key('method_card_${opt.$1.name}'),
              borderRadius: BorderRadius.circular(26),
              onTap: () => _selectMethod(opt.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: selected
                      ? accent.withValues(alpha: 0.14)
                      : scheme.surfaceContainerHighest.withValues(alpha: 0.42),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: selected
                        ? accent
                        : scheme.outlineVariant.withValues(alpha: 0.35),
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(opt.$2, color: accent),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            opt.$3,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            opt.$4,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? Icons.chevron_left_rounded
                          : Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildConfigStep(
    AppLocalizations l10n,
    bool isAr,
    ColorScheme scheme,
  ) {
    final defaultMotivational = l10n.translate('limit_motivational_default');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_isGroupMode &&
            (_method == LimitMethod.useLimit ||
                _method == LimitMethod.launchCount)) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: scheme.primary.withValues(alpha: 0.3),
              ),
            ),
            child: SwitchListTile(
              key: const Key('rule_shared_counter_switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                l10n.translate('limit_shared_counter_title'),
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                l10n.translate('limit_shared_counter_desc'),
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              value: _sharedGroupCounter,
              onChanged: (v) => setState(() => _sharedGroupCounter = v),
            ),
          ),
          const SizedBox(height: 16),
        ],

        if (_method == LimitMethod.quickBlock) ...[
          _buildQuickBlockSection(l10n, scheme),
        ] else ...[
          RuleWeekdaySelector(
            activeDays: _activeDays,
            onChanged: (days) => setState(() => _activeDays = days),
          ),
          const SizedBox(height: 16),
          RuleIntervalsSection(
            fullDay: _fullDay,
            intervals: _intervals,
            onFullDayChanged: (v) => setState(() => _fullDay = v),
            onIntervalsChanged: (list) => setState(() => _intervals = list),
          ),
        ],

        if (_method == LimitMethod.useLimit) ...[
          const SizedBox(height: 16),
          _buildPeriodSelector(l10n),
          const SizedBox(height: 14),
          RuleSectionCard(
            title: l10n.translate('limit_section_spent'),
            child: RuleWheelPickerRow(
              columns: _period == LimitPeriod.hour
                  ? [
                      WheelSpec(
                        min: 1,
                        max: 60,
                        value: (_limitHours * 60 + _limitMinutes).clamp(1, 60),
                        unit: l10n.translate('limit_unit_min'),
                        onChanged: (v) => setState(() {
                          _limitHours = 0;
                          _limitMinutes = v;
                        }),
                      ),
                    ]
                  : [
                      WheelSpec(
                        min: 0,
                        max: 23,
                        value: _limitHours,
                        unit: l10n.translate('limit_unit_hr'),
                        onChanged: (v) => setState(() => _limitHours = v),
                      ),
                      WheelSpec(
                        min: 0,
                        max: 59,
                        value: _limitMinutes,
                        unit: l10n.translate('limit_unit_min'),
                        onChanged: (v) => setState(() => _limitMinutes = v),
                      ),
                    ],
            ),
          ),
        ] else if (_method == LimitMethod.launchCount) ...[
          const SizedBox(height: 16),
          _buildPeriodSelector(l10n),
          const SizedBox(height: 14),
          RuleSectionCard(
            title: l10n.translate('limit_section_exceeded'),
            child: RuleWheelPickerRow(
              columns: [
                WheelSpec(
                  min: 1,
                  max: 200,
                  value: _allowedLaunches,
                  unit: l10n.translate('limit_unit_launches'),
                  onChanged: (v) => setState(() => _allowedLaunches = v),
                ),
              ],
            ),
          ),
        ] else if (_method == LimitMethod.waitTimer) ...[
          const SizedBox(height: 16),
          RuleSectionCard(
            title: l10n.translate('limit_wait_use_section'),
            child: RuleWheelPickerRow(
              height: 156,
              columns: [
                WheelSpec(
                  min: 1,
                  max: 180,
                  value: _useMinutes,
                  unit: l10n.translate('limit_unit_min'),
                  onChanged: (v) => setState(() => _useMinutes = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          RuleSectionCard(
            title: l10n.translate('limit_wait_break_section'),
            child: RuleWheelPickerRow(
              height: 156,
              columns: [
                WheelSpec(
                  min: 1,
                  max: 180,
                  value: _waitMinutes,
                  unit: l10n.translate('limit_unit_min'),
                  onChanged: (v) => setState(() => _waitMinutes = v),
                ),
              ],
            ),
          ),
        ] else if (_method == LimitMethod.mindfulPause) ...[
          const SizedBox(height: 16),
          RuleSectionCard(
            title: l10n.translate('limit_pause_delay_section'),
            child: RuleWheelPickerRow(
              height: 156,
              columns: [
                WheelSpec(
                  min: 1,
                  max: 120,
                  value: _pauseSeconds,
                  unit: l10n.translate('limit_unit_sec'),
                  onChanged: (v) => setState(() => _pauseSeconds = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          RuleSectionCard(
            title: l10n.translate('limit_session_section'),
            child: RuleWheelPickerRow(
              height: 156,
              columns: [
                WheelSpec(
                  min: 1,
                  max: 120,
                  value: _sessionMinutes,
                  unit: l10n.translate('limit_unit_min'),
                  onChanged: (v) => setState(() => _sessionMinutes = v),
                ),
                WheelSpec(
                  min: 1,
                  max: 50,
                  value: _sessionsPerDay,
                  unit: l10n.translate('limit_unit_sessions'),
                  onChanged: (v) => setState(() => _sessionsPerDay = v),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 16),
        RuleMotivationalTextCard(
          controller: _motivationalController,
          defaultText: defaultMotivational,
          onReset: () {
            setState(() {
              _motivationalController.text = defaultMotivational;
            });
          },
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildQuickBlockSection(AppLocalizations l10n, ColorScheme scheme) {
    return RuleSectionCard(
      title: l10n.translate('limit_section_for'),
      child: Column(
        children: [
          SegmentedButton<bool>(
            key: const Key('quick_block_mode_toggle'),
            segments: [
              ButtonSegment<bool>(
                value: true,
                label: Text(l10n.translate('limit_duration_tab')),
              ),
              ButtonSegment<bool>(
                value: false,
                label: Text(l10n.translate('limit_end_time_tab')),
              ),
            ],
            selected: {_quickUseDuration},
            onSelectionChanged: (s) =>
                setState(() => _quickUseDuration = s.first),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Text(
                  l10n.translate('limit_starts_label'),
                  style: TextStyle(
                    fontSize: 13.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Text(
                  l10n.translate('limit_starts_now'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_quickUseDuration)
            RuleWheelPickerRow(
              columns: [
                WheelSpec(
                  min: 0,
                  max: 30,
                  value: _quickDays,
                  unit: l10n.translate('limit_unit_day'),
                  onChanged: (v) => setState(() => _quickDays = v),
                ),
                WheelSpec(
                  min: 0,
                  max: 23,
                  value: _quickHours,
                  unit: l10n.translate('limit_unit_hr'),
                  onChanged: (v) => setState(() => _quickHours = v),
                ),
                WheelSpec(
                  min: 0,
                  max: 59,
                  value: _quickMinutes,
                  unit: l10n.translate('limit_unit_min'),
                  onChanged: (v) => setState(() => _quickMinutes = v),
                ),
              ],
            )
          else
            InkWell(
              key: const Key('quick_block_end_time_btn'),
              borderRadius: BorderRadius.circular(18),
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: _quickEndTime,
                );
                if (picked != null) {
                  setState(() => _quickEndTime = picked);
                }
              },
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.access_time_rounded, color: scheme.primary),
                    const SizedBox(width: 10),
                    Text(
                      '${l10n.translate('limit_end_time_label')}: ${_quickEndTime.format(context)}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPeriodSelector(AppLocalizations l10n) {
    return Row(
      children: [
        Expanded(
          child: ChoiceChip(
            shape: const StadiumBorder(),
            label: Center(child: Text(l10n.translate('limit_hourly'))),
            selected: _period == LimitPeriod.hour,
            onSelected: (_) => setState(() {
              _period = LimitPeriod.hour;
              final total = _limitHours * 60 + _limitMinutes;
              if (_method == LimitMethod.useLimit && total > 60) {
                _limitHours = 0;
                _limitMinutes = 15;
              }
            }),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ChoiceChip(
            shape: const StadiumBorder(),
            label: Center(child: Text(l10n.translate('limit_daily'))),
            selected: _period == LimitPeriod.day,
            onSelected: (_) => setState(() => _period = LimitPeriod.day),
          ),
        ),
      ],
    );
  }
}
