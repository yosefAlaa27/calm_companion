import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/habit_icon_catalog.dart';
import '../theme/colors.dart';

class HabitOutlineIconPickerDialog extends StatefulWidget {
  final String selectedIconKey;
  final int? accentColor;
  final ValueChanged<String> onIconSelected;

  const HabitOutlineIconPickerDialog({
    super.key,
    required this.selectedIconKey,
    this.accentColor,
    required this.onIconSelected,
  });

  static Future<String?> show(
    BuildContext context, {
    required String currentIconKey,
    int? accentColor,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => HabitOutlineIconPickerDialog(
        selectedIconKey: currentIconKey,
        accentColor: accentColor,
        onIconSelected: (val) => Navigator.of(ctx).pop(val),
      ),
    );
  }

  @override
  State<HabitOutlineIconPickerDialog> createState() =>
      _HabitOutlineIconPickerDialogState();
}

class _HabitOutlineIconPickerDialogState
    extends State<HabitOutlineIconPickerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  final GlobalKey _allChipKey = GlobalKey();
  final Map<HabitOutlineCategory, GlobalKey> _categoryChipKeys = {
    for (final cat in HabitOutlineCategory.values) cat: GlobalKey(),
  };

  HabitOutlineCategory? _selectedCategory;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _selectCategory(HabitOutlineCategory? cat) {
    setState(() => _selectedCategory = cat);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final key = cat == null ? _allChipKey : _categoryChipKeys[cat];
      final ctx = key?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  List<HabitOutlineIconItem> get _filtered {
    return HabitIconCatalog.all.where((item) {
      if (_selectedCategory != null && item.category != _selectedCategory) {
        return false;
      }
      if (_query.isNotEmpty && !item.matches(_query)) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final locale = l10n.locale;
    final resolvedSelectedKey =
        HabitIconCatalog.resolveKey(widget.selectedIconKey);
    final tintColor = widget.accentColor != null
        ? Color(widget.accentColor!)
        : Theme.of(context).colorScheme.primary;

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      builder: (ctx, scrollController) {
        final items = _filtered;
        final grouped = <HabitOutlineCategory, List<HabitOutlineIconItem>>{};
        for (final item in items) {
          grouped.putIfAbsent(item.category, () => []).add(item);
        }

        return Container(
          decoration: BoxDecoration(
            color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark
                            ? MizanColors.borderDark
                            : MizanColors.borderLight,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          l10n.translate('icon_picker_title'),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (val) => setState(() => _query = val),
                  decoration: InputDecoration(
                    hintText: l10n.translate('icon_picker_search_hint'),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  children: [
                    Padding(
                      key: _allChipKey,
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        labelPadding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        label: Text(l10n.translate('icon_picker_all')),
                        selected: _selectedCategory == null,
                        onSelected: (_) => _selectCategory(null),
                      ),
                    ),
                    ...HabitOutlineCategory.values.map((cat) {
                      final selected = _selectedCategory == cat;
                      return Padding(
                        key: _categoryChipKeys[cat],
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          labelPadding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          label: Text(cat.labelForLocale(locale)),
                          selected: selected,
                          onSelected: (_) =>
                              _selectCategory(selected ? null : cat),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Text(
                          l10n.translate('icon_picker_no_results'),
                          style: TextStyle(
                            color: isDark
                                ? MizanColors.textMutedDark
                                : MizanColors.textMutedLight,
                          ),
                        ),
                      )
                    : ListView(
                        controller: scrollController,
                        padding: EdgeInsets.fromLTRB(
                          16,
                          12,
                          16,
                          24 + MediaQuery.viewPaddingOf(ctx).bottom,
                        ),
                        children: grouped.entries.map((entry) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  entry.key.labelForLocale(locale),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? MizanColors.textSecondaryDark
                                        : MizanColors.textSecondaryLight,
                                  ),
                                ),
                              ),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: entry.value.map((item) {
                                  final selected =
                                      item.iconKey == resolvedSelectedKey;
                                  return Tooltip(
                                    message: item.labelForLocale(locale),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: () =>
                                          widget.onIconSelected(item.iconKey),
                                      child: Container(
                                        width: 56,
                                        height: 56,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? tintColor.withValues(alpha: 0.18)
                                              : (isDark
                                                  ? MizanColors.darkSurface
                                                  : MizanColors.lightSurface),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: selected
                                                ? tintColor
                                                : (isDark
                                                    ? MizanColors.borderDark
                                                    : MizanColors.borderLight),
                                            width: selected ? 2 : 1,
                                          ),
                                        ),
                                        child: Icon(
                                          item.icon,
                                          size: 26,
                                          weight: 400,
                                          fill: 0,
                                          opticalSize: 24,
                                          color: tintColor,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 12),
                            ],
                          );
                        }).toList(),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
