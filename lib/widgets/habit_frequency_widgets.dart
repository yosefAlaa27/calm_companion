import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../l10n/app_localizations.dart';
import '../models/habit.dart';
import '../theme/colors.dart';

String _toLatinDigits(String input) {
  const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
  final buf = StringBuffer();
  for (int i = 0; i < input.length; i++) {
    final idx = arabicIndic.indexOf(input[i]);
    buf.write(idx >= 0 ? '$idx' : input[i]);
  }
  return buf.toString();
}

/// Formats a habit start date using the active app locale with consistent Latin digits.
String formatLocalizedHabitDate(DateTime date, Locale locale) {
  final code = locale.languageCode == 'ar' ? 'ar' : 'en';
  return _toLatinDigits(DateFormat('d MMMM y', code).format(date));
}

/// Returns the 7 ISO weekdays (1=Mon..7=Sun) ordered starting from [startOfWeek].
List<int> orderedWeekdays(int startOfWeek) {
  final start = startOfWeek.clamp(1, 7);
  return List<int>.generate(7, (i) => ((start - 1 + i) % 7) + 1);
}

/// Equal-width segmented frequency selector (Daily / Weekly / Every X Days / Once).
/// Uses a single row on normal screens and a tidy 2x2 grid on narrow (<310dp) screens.
class HabitFrequencySegmentedRow extends StatelessWidget {
  final FrequencyType selectedType;
  final ValueChanged<FrequencyType> onSelected;

  const HabitFrequencySegmentedRow({
    super.key,
    required this.selectedType,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    final items = [
      (
        FrequencyType.daily,
        l10n.translate('freq_daily'),
        selectedType == FrequencyType.daily,
      ),
      (
        FrequencyType.weeklyDays,
        l10n.translate('freq_weekly'),
        selectedType == FrequencyType.weeklyDays ||
            selectedType == FrequencyType.weeklyTimes,
      ),
      (
        FrequencyType.everyXDays,
        l10n.translate('freq_every_x_days'),
        selectedType == FrequencyType.everyXDays,
      ),
      (
        FrequencyType.once,
        l10n.translate('freq_once'),
        selectedType == FrequencyType.once,
      ),
    ];

    Widget buildTile((FrequencyType, String, bool) item) {
      final selected = item.$3;
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onSelected(item.$1),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 44,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: 0.22)
                : (isDark ? MizanColors.cardDark : MizanColors.cardLight),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? scheme.primary
                  : (isDark ? MizanColors.borderDark : MizanColors.borderLight),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              item.$2,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? scheme.primary : null,
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 310) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: buildTile(items[0])),
                  const SizedBox(width: 8),
                  Expanded(child: buildTile(items[1])),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: buildTile(items[2])),
                  const SizedBox(width: 8),
                  Expanded(child: buildTile(items[3])),
                ],
              ),
            ],
          );
        }
        return Row(
          children: [
            for (int i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: buildTile(items[i])),
            ],
          ],
        );
      },
    );
  }
}

/// Neat two-segment toggle for Specific Days vs Times / Week.
class HabitWeeklyToggleRow extends StatelessWidget {
  final bool isSpecificDays;
  final ValueChanged<bool> onChanged;

  const HabitWeeklyToggleRow({
    super.key,
    required this.isSpecificDays,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    Widget buildSegment(String label, bool selected, VoidCallback onTap) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 42,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.22)
                  : (isDark
                      ? MizanColors.darkSurface
                      : MizanColors.lightSurface),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? scheme.primary
                    : (isDark
                        ? MizanColors.borderDark
                        : MizanColors.borderLight),
                width: selected ? 1.5 : 1,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? scheme.primary : null,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        buildSegment(
          l10n.translate('freq_specific_days'),
          isSpecificDays,
          () => onChanged(true),
        ),
        const SizedBox(width: 8),
        buildSegment(
          l10n.translate('freq_times_week'),
          !isSpecificDays,
          () => onChanged(false),
        ),
      ],
    );
  }
}

/// One row of 7 equal-size circular weekday toggles matching RuleWeekdaySelector,
/// respecting the user's [startOfWeek] (1=Mon..7=Sun).
class HabitWeekdayCircleRow extends StatelessWidget {
  final List<int> selectedWeekdays;
  final int startOfWeek;
  final ValueChanged<List<int>> onChanged;

  const HabitWeekdayCircleRow({
    super.key,
    required this.selectedWeekdays,
    required this.startOfWeek,
    required this.onChanged,
  });

  static const _labelsAr = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];
  static const _labelsEn = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final isAr = AppLocalizations.of(context).locale.languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    final labels = isAr ? _labelsAr : _labelsEn;
    final days = orderedWeekdays(startOfWeek);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: days.map((weekday) {
        final selected = selectedWeekdays.contains(weekday);
        return Flexible(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: InkWell(
              key: Key('habit_weekday_$weekday'),
              customBorder: const CircleBorder(),
              onTap: () {
                final next = List<int>.from(selectedWeekdays);
                if (selected) {
                  if (next.length > 1) {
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
                  labels[weekday - 1],
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
