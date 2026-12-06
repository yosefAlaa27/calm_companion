import 'package:flutter/material.dart';
import '../models/app_limit_rule.dart';
import '../models/app_usage_info.dart';

/// Multi-step curvy/soft flow to create or edit an [AppLimitRule] for an app.
class LimitRuleFlowScreen extends StatefulWidget {
  final AppUsageInfo app;
  final AppLimitRule? existingRule;

  const LimitRuleFlowScreen({
    super.key,
    required this.app,
    this.existingRule,
  });

  @override
  State<LimitRuleFlowScreen> createState() => _LimitRuleFlowScreenState();
}

class _LimitRuleFlowScreenState extends State<LimitRuleFlowScreen> {
  int _step = 0; // 0: Method, 1: Parameters, 2: Active Days
  late LimitMethod _method;
  late int _allowedMinutes;
  late int _allowedLaunches;
  late LimitPeriod _period;
  late int _useMinutes;
  late int _waitMinutes;
  late int _pauseSeconds;
  late int _sessionMinutes;
  late int _sessionsPerDay;
  late Set<int> _activeDays;
  late TextEditingController _customPauseController;

  @override
  void initState() {
    super.initState();
    final r = widget.existingRule;
    // When editing, start directly on parameters step (user can tap Back to change method)
    _step = r != null ? 1 : 0;
    _method = r?.method ?? LimitMethod.useLimit;
    _allowedMinutes = r?.allowedMinutes ?? 30;
    _allowedLaunches = r?.allowedLaunches ?? 5;
    _period = r?.period ?? LimitPeriod.day;
    _useMinutes = r?.useMinutes ?? 30;
    _waitMinutes = r?.waitMinutes ?? 30;
    _pauseSeconds = r?.pauseSeconds ?? 5;
    _sessionMinutes = r?.sessionMinutes ?? 10;
    _sessionsPerDay = r?.sessionsPerDay ?? 10;
    _activeDays = Set<int>.from(r?.activeDays ?? const {1, 2, 3, 4, 5, 6, 7});
    _customPauseController = TextEditingController(
      text: _pauseSeconds > 10 ? '$_pauseSeconds' : '',
    );
  }

  @override
  void dispose() {
    _customPauseController.dispose();
    super.dispose();
  }

  void _save() {
    final rule = AppLimitRule(
      packageName: widget.app.packageName,
      method: _method,
      allowedMinutes: _allowedMinutes,
      allowedLaunches: _allowedLaunches,
      period: _period,
      useMinutes: _useMinutes,
      waitMinutes: _waitMinutes,
      pauseSeconds: _pauseSeconds,
      sessionMinutes: _sessionMinutes,
      sessionsPerDay: _sessionsPerDay,
      activeDays: _activeDays.isEmpty ? {1, 2, 3, 4, 5, 6, 7} : _activeDays,
      enabled: widget.existingRule?.enabled ?? true,
    );
    Navigator.of(context).pop(rule);
  }

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.app.appName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (_step > 0) {
              setState(() => _step--);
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
              // Step indicator pills
              Row(
                children: List.generate(3, (i) {
                  final active = i <= _step;
                  return Expanded(
                    child: Container(
                      height: 5,
                      margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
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
              const SizedBox(height: 18),
              Expanded(
                child: SingleChildScrollView(
                  child: _step == 0
                      ? _buildMethodStep(isAr, scheme)
                      : _step == 1
                          ? _buildConfigStep(isAr, scheme)
                          : _buildDaysStep(isAr, scheme),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('rule_flow_primary_btn'),
                style: FilledButton.styleFrom(
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
                onPressed: () {
                  if (_step < 2) {
                    setState(() => _step++);
                  } else {
                    _save();
                  }
                },
                child: Text(
                  _step < 2
                      ? (isAr ? 'التالي' : 'Next')
                      : (isAr ? 'حفظ القاعدة' : 'Save Rule'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMethodStep(bool isAr, ColorScheme scheme) {
    final options = [
      (
        LimitMethod.useLimit,
        Icons.timer_outlined,
        isAr ? 'حد الاستخدام' : 'Use Limit',
        isAr
            ? 'قفل التطبيق تلقائياً بعد قضاء وقت محدد يومياً أو ساعياً.'
            : 'Lock the app after a daily or hourly time limit is reached.',
      ),
      (
        LimitMethod.launchCount,
        Icons.touch_app_outlined,
        isAr ? 'عدد الفتحات' : 'Number of Launches',
        isAr
            ? 'تقييد عدد مرات فتح التطبيق في الساعة أو اليوم.'
            : 'Restrict how many times the app can be opened per hour or day.',
      ),
      (
        LimitMethod.waitTimer,
        Icons.hourglass_bottom_rounded,
        isAr ? 'مؤقت الانتظار' : 'Wait Timer',
        isAr
            ? 'استخدام لمدة محددة ثم قفل إجباري لفترة انتظار قبل السماح مجدداً.'
            : 'Use for N minutes, then wait M minutes before using again.',
      ),
      (
        LimitMethod.mindfulPause,
        Icons.spa_rounded,
        isAr ? 'وقفة تأمل' : 'Mindful Pause',
        isAr
            ? 'عد تنازلي هادئ عند كل دخول مع عدد جلسات يومي محدد.'
            : 'Calming countdown on entry with limited daily sessions.',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isAr ? 'اختر طريقة التقييد' : 'Choose Protection Method',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 14),
        ...options.map((opt) {
          final selected = _method == opt.$1;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              key: Key('method_card_${opt.$1.name}'),
              borderRadius: BorderRadius.circular(26),
              onTap: () {
                setState(() {
                  _method = opt.$1;
                  _step = 1;
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: selected
                      ? scheme.primary.withValues(alpha: 0.14)
                      : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: selected
                        ? scheme.primary
                        : scheme.outlineVariant.withValues(alpha: 0.4),
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(opt.$2, color: scheme.primary),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            opt.$3,
                            style: const TextStyle(
                              fontSize: 15,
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
                      Icons.chevron_right_rounded,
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

  Widget _buildConfigStep(bool isAr, ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isAr ? 'تخصيص القاعدة' : 'Configure Rule',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        if (_method == LimitMethod.useLimit) ...[
          _buildPeriodSelector(isAr, scheme),
          const SizedBox(height: 16),
          _StepperCard(
            title: isAr ? 'المدة المسموحة (بالدقائق)' : 'Allowed Minutes',
            value: _allowedMinutes,
            step: 5,
            min: 1,
            max: _period == LimitPeriod.hour ? 60 : 720,
            unit: isAr ? 'د' : 'min',
            onChanged: (v) => setState(() => _allowedMinutes = v),
          ),
        ] else if (_method == LimitMethod.launchCount) ...[
          _buildPeriodSelector(isAr, scheme),
          const SizedBox(height: 16),
          _StepperCard(
            title: isAr ? 'عدد الفتحات المسموح' : 'Allowed Launches',
            value: _allowedLaunches,
            step: 1,
            min: 1,
            max: 100,
            unit: isAr ? 'فتح' : 'launches',
            onChanged: (v) => setState(() => _allowedLaunches = v),
          ),
        ] else if (_method == LimitMethod.waitTimer) ...[
          _StepperCard(
            title: isAr ? 'مدة الاستخدام (USE)' : 'Use Window',
            value: _useMinutes,
            step: 5,
            min: 1,
            max: 240,
            unit: isAr ? 'د' : 'min',
            onChanged: (v) => setState(() => _useMinutes = v),
          ),
          const SizedBox(height: 12),
          _StepperCard(
            title: isAr ? 'مدة الانتظار (WAIT)' : 'Wait Window',
            value: _waitMinutes,
            step: 5,
            min: 1,
            max: 240,
            unit: isAr ? 'د' : 'min',
            onChanged: (v) => setState(() => _waitMinutes = v),
          ),
        ] else if (_method == LimitMethod.mindfulPause) ...[
          Text(
            isAr ? 'مدة الوقفة (بالثواني)' : 'Pause Countdown (seconds)',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [3, 5, 7, 10].map((sec) {
              final sel = _pauseSeconds == sec;
              return ChoiceChip(
                shape: const StadiumBorder(),
                label: Text('$sec ${isAr ? 'ث' : 's'}'),
                selected: sel,
                onSelected: (_) {
                  _customPauseController.clear();
                  setState(() => _pauseSeconds = sec);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _customPauseController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              hintText: isAr
                  ? 'قيمة مخصصة أعلى (مثلاً 20 ثانية)'
                  : 'Custom seconds (e.g. 20)',
              isDense: true,
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (val) {
              final parsed = int.tryParse(val.trim());
              if (parsed != null && parsed >= 1) {
                setState(() => _pauseSeconds = parsed.clamp(1, 300));
              }
            },
          ),
          const SizedBox(height: 14),
          _StepperCard(
            title: isAr ? 'مدة الجلسة الواحدة' : 'Session Duration',
            value: _sessionMinutes,
            step: 2,
            min: 1,
            max: 120,
            unit: isAr ? 'د' : 'min',
            onChanged: (v) => setState(() => _sessionMinutes = v),
          ),
          const SizedBox(height: 12),
          _StepperCard(
            title: isAr ? 'عدد الجلسات يومياً' : 'Sessions Per Day',
            value: _sessionsPerDay,
            step: 1,
            min: 1,
            max: 50,
            unit: isAr ? 'جلسة' : 'sessions',
            onChanged: (v) => setState(() => _sessionsPerDay = v),
          ),
        ],
      ],
    );
  }

  Widget _buildPeriodSelector(bool isAr, ColorScheme scheme) {
    return Row(
      children: [
        Expanded(
          child: ChoiceChip(
            shape: const StadiumBorder(),
            label: Center(child: Text(isAr ? 'ساعياً' : 'Hourly')),
            selected: _period == LimitPeriod.hour,
            onSelected: (_) => setState(() {
              _period = LimitPeriod.hour;
              if (_method == LimitMethod.useLimit && _allowedMinutes > 60) {
                _allowedMinutes = 15;
              }
            }),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ChoiceChip(
            shape: const StadiumBorder(),
            label: Center(child: Text(isAr ? 'يومياً' : 'Daily')),
            selected: _period == LimitPeriod.day,
            onSelected: (_) => setState(() => _period = LimitPeriod.day),
          ),
        ),
      ],
    );
  }

  Widget _buildDaysStep(bool isAr, ColorScheme scheme) {
    final labels = isAr
        ? const ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح']
        : const ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isAr ? 'أيام التفعيل' : 'Active Days',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          isAr
              ? 'في الأيام غير المحددة يكون التطبيق مفتوحاً بالكامل.'
              : 'On unselected days the app is completely unrestricted.',
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(7, (i) {
            final weekday = i + 1;
            final active = _activeDays.contains(weekday);
            return InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                setState(() {
                  if (active && _activeDays.length > 1) {
                    _activeDays.remove(weekday);
                  } else {
                    _activeDays.add(weekday);
                  }
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active
                      ? scheme.primary
                      : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                ),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: active ? scheme.onPrimary : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

class _StepperCard extends StatelessWidget {
  final String title;
  final int value;
  final int step;
  final int min;
  final int max;
  final String unit;
  final ValueChanged<int> onChanged;

  const _StepperCard({
    required this.title,
    required this.value,
    required this.step,
    required this.min,
    required this.max,
    required this.unit,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton.filledTonal(
            onPressed: value - step >= min ? () => onChanged(value - step) : null,
            icon: const Icon(Icons.remove_rounded, size: 18),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              '$value $unit',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
          IconButton.filledTonal(
            onPressed: value + step <= max ? () => onChanged(value + step) : null,
            icon: const Icon(Icons.add_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}
