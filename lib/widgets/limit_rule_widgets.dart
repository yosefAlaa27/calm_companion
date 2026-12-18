import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/app_limit_rule.dart';

/// Section title above a rounded card container.
class RuleSectionCard extends StatelessWidget {
  final String title;
  final Widget? titleTrailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  const RuleSectionCard({
    super.key,
    required this.title,
    this.titleTrailing,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            ?titleTrailing,
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.42),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          child: child,
        ),
      ],
    );
  }
}

/// Seven equal-size circular weekday toggles, multi-select, respecting [startOfWeek].
class RuleWeekdaySelector extends StatelessWidget {
  final Set<int> activeDays;
  final ValueChanged<Set<int>> onChanged;
  final int startOfWeek;
  final bool allowEmpty;
  final bool showCardWrapper;

  const RuleWeekdaySelector({
    super.key,
    required this.activeDays,
    required this.onChanged,
    this.startOfWeek = DateTime.monday,
    this.allowEmpty = false,
    this.showCardWrapper = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    final labelMap = isAr
        ? const {1: 'ن', 2: 'ث', 3: 'ر', 4: 'خ', 5: 'ج', 6: 'س', 7: 'ح'}
        : const {1: 'M', 2: 'T', 3: 'W', 4: 'T', 5: 'F', 6: 'S', 7: 'S'};
    final start = startOfWeek.clamp(1, 7);
    final daysOrder = List<int>.generate(7, (i) => ((start - 1 + i) % 7) + 1);

    final row = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: daysOrder.map((weekday) {
        final selected = activeDays.contains(weekday);
        return InkWell(
          key: Key('rule_weekday_$weekday'),
          customBorder: const CircleBorder(),
          onTap: () {
            final next = Set<int>.from(activeDays);
            if (selected) {
              if (allowEmpty || next.length > 1) {
                next.remove(weekday);
              }
            } else {
              next.add(weekday);
            }
            onChanged(next);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected
                  ? scheme.primary
                  : scheme.surfaceContainerHighest.withValues(alpha: 0.7),
            ),
            child: Text(
              labelMap[weekday]!,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
              ),
            ),
          ),
        );
      }).toList(),
    );

    if (!showCardWrapper) return row;

    return RuleSectionCard(
      title: l10n.translate('limit_section_on_days'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: row,
    );
  }
}

/// "In Intervals" card with Full day switch and non-overlapping time ranges.
class RuleIntervalsSection extends StatelessWidget {
  final bool fullDay;
  final List<TimeIntervalRange> intervals;
  final ValueChanged<bool> onFullDayChanged;
  final ValueChanged<List<TimeIntervalRange>> onIntervalsChanged;

  const RuleIntervalsSection({
    super.key,
    required this.fullDay,
    required this.intervals,
    required this.onFullDayChanged,
    required this.onIntervalsChanged,
  });

  Future<void> _addInterval(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final start = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
    );
    if (start == null || !context.mounted) return;
    final end = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: (start.hour + 2) % 24,
        minute: start.minute,
      ),
    );
    if (end == null || !context.mounted) return;

    final candidate = TimeIntervalRange(
      startMinute: start.hour * 60 + start.minute,
      endMinute: end.hour * 60 + end.minute,
    );
    if (!candidate.isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.translate('limit_interval_invalid'))),
      );
      return;
    }
    if (intervals.any((existing) => existing.overlaps(candidate))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.translate('limit_interval_overlap'))),
      );
      return;
    }
    onIntervalsChanged([...intervals, candidate]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RuleSectionCard(
          title: l10n.translate('limit_section_in_intervals'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.translate('limit_full_day'),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Switch(
                key: const Key('rule_full_day_switch'),
                value: fullDay,
                onChanged: onFullDayChanged,
              ),
            ],
          ),
        ),
        if (!fullDay) ...[
          const SizedBox(height: 10),
          ...intervals.asMap().entries.map((entry) {
            final idx = entry.key;
            final range = entry.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.42),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 18,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        range.formatLabel(isAr: isAr),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                      onPressed: () {
                        final next = List<TimeIntervalRange>.from(intervals)
                          ..removeAt(idx);
                        onIntervalsChanged(next);
                      },
                    ),
                  ],
                ),
              ),
            );
          }),
          InkWell(
            key: const Key('rule_add_interval_btn'),
            borderRadius: BorderRadius.circular(24),
            onTap: () => _addInterval(context),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.42),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.add_rounded, color: scheme.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l10n.translate('limit_add_interval'),
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Configuration for one wheel column inside [RuleWheelPickerRow].
class WheelSpec {
  final int min;
  final int max;
  final int value;
  final String unit;
  final ValueChanged<int> onChanged;

  const WheelSpec({
    required this.min,
    required this.max,
    required this.value,
    required this.unit,
    required this.onChanged,
  });
}

/// Cupertino-style ListWheelScrollView picker supporting 1..3 columns.
class RuleWheelPickerRow extends StatefulWidget {
  final List<WheelSpec> columns;
  final double height;

  const RuleWheelPickerRow({
    super.key,
    required this.columns,
    this.height = 176,
  });

  @override
  State<RuleWheelPickerRow> createState() => _RuleWheelPickerRowState();
}

class _RuleWheelPickerRowState extends State<RuleWheelPickerRow> {
  late List<FixedExtentScrollController> _controllers;

  @override
  void initState() {
    super.initState();
    _controllers = widget.columns
        .map(
          (c) => FixedExtentScrollController(
            initialItem: (c.value - c.min).clamp(0, c.max - c.min),
          ),
        )
        .toList();
  }

  @override
  void didUpdateWidget(covariant RuleWheelPickerRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.columns.length != widget.columns.length) {
      for (final c in _controllers) {
        c.dispose();
      }
      _controllers = widget.columns
          .map(
            (c) => FixedExtentScrollController(
              initialItem: (c.value - c.min).clamp(0, c.max - c.min),
            ),
          )
          .toList();
    } else {
      for (int i = 0; i < widget.columns.length; i++) {
        final spec = widget.columns[i];
        final targetIdx = (spec.value - spec.min).clamp(0, spec.max - spec.min);
        if (_controllers[i].hasClients &&
            _controllers[i].selectedItem != targetIdx) {
          _controllers[i].jumpToItem(targetIdx);
        }
      }
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const itemExtent = 40.0;

    return SizedBox(
      height: widget.height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: itemExtent + 4,
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          Row(
            children: List.generate(widget.columns.length, (colIdx) {
              final spec = widget.columns[colIdx];
              final count = spec.max - spec.min + 1;
              return Expanded(
                child: ListWheelScrollView.useDelegate(
                  controller: _controllers[colIdx],
                  itemExtent: itemExtent,
                  perspective: 0.003,
                  diameterRatio: 1.4,
                  physics: const FixedExtentScrollPhysics(),
                  onSelectedItemChanged: (idx) {
                    spec.onChanged(spec.min + idx);
                  },
                  childDelegate: ListWheelChildBuilderDelegate(
                    childCount: count,
                    builder: (ctx, idx) {
                      final val = spec.min + idx;
                      final isSelected = val == spec.value;
                      return Center(
                        child: Text(
                          '$val ${spec.unit}',
                          style: TextStyle(
                            fontSize: isSelected ? 17 : 13.5,
                            fontWeight:
                                isSelected ? FontWeight.w800 : FontWeight.w500,
                            color: isSelected
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant
                                    .withValues(alpha: 0.65),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// Multiline editable motivational text card with localized default and reset button.
class RuleMotivationalTextCard extends StatelessWidget {
  final TextEditingController controller;
  final String defaultText;
  final VoidCallback onReset;

  const RuleMotivationalTextCard({
    super.key,
    required this.controller,
    required this.defaultText,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isModified = controller.text.trim() != defaultText.trim();

    return RuleSectionCard(
      title: l10n.translate('limit_section_motivational'),
      titleTrailing: isModified
          ? TextButton(
              onPressed: onReset,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(l10n.translate('limit_motivational_reset')),
            )
          : null,
      child: TextField(
        key: const Key('rule_motivational_text_field'),
        controller: controller,
        maxLines: 3,
        minLines: 2,
        style: const TextStyle(fontSize: 14, height: 1.4),
        decoration: InputDecoration(
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.zero,
          hintText: defaultText,
          hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        ),
      ),
    );
  }
}
