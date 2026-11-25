import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/habit_icon.dart';
import '../theme/colors.dart';

class HabitIconPickerDialog extends StatefulWidget {
  final int selectedIconCodePoint;
  final int habitColorValue;
  final ValueChanged<int> onIconSelected;

  const HabitIconPickerDialog({
    super.key,
    required this.selectedIconCodePoint,
    required this.habitColorValue,
    required this.onIconSelected,
  });

  static Future<int?> show(
    BuildContext context, {
    required int currentIconCodePoint,
    required int habitColorValue,
  }) {
    return showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => HabitIconPickerDialog(
        selectedIconCodePoint: currentIconCodePoint,
        habitColorValue: habitColorValue,
        onIconSelected: (val) => Navigator.of(ctx).pop(val),
      ),
    );
  }

  @override
  State<HabitIconPickerDialog> createState() => _HabitIconPickerDialogState();
}

class _HabitIconPickerDialogState extends State<HabitIconPickerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  HabitIconCategory? _selectedCategory;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<HabitIconItem> get _filteredIcons {
    return HabitIconRegistry.allIcons.where((item) {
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
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Localizations.localeOf(context).languageCode;
    final habitColor = Color(widget.habitColorValue);

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (ctx, scrollController) {
        final icons = _filteredIcons;

        return Container(
          decoration: BoxDecoration(
            color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Header & Drag Handle
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          l10n.translate('search_icon_title'),
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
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

              // Search Input Box
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (val) => setState(() => _query = val),
                  decoration: InputDecoration(
                    hintText: l10n.translate('search_icon_hint'),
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
                    filled: true,
                    fillColor: isDark ? MizanColors.darkBg : MizanColors.lightBg,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                      ),
                    ),
                  ),
                ),
              ),

              // Category Filter Chips
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        selected: _selectedCategory == null,
                        label: Text(l10n.translate('all_categories')),
                        onSelected: (_) => setState(() => _selectedCategory = null),
                        selectedColor: habitColor.withValues(alpha: 0.2),
                        checkmarkColor: habitColor,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: _selectedCategory == null ? FontWeight.w700 : FontWeight.w500,
                          color: _selectedCategory == null
                              ? habitColor
                              : (isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight),
                        ),
                      ),
                    ),
                    ...HabitIconCategory.values.map((cat) {
                      final isSelected = _selectedCategory == cat;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          selected: isSelected,
                          label: Text(cat.localized(lang)),
                          onSelected: (_) => setState(() => _selectedCategory = isSelected ? null : cat),
                          selectedColor: habitColor.withValues(alpha: 0.2),
                          checkmarkColor: habitColor,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected
                                ? habitColor
                                : (isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const Divider(height: 12),

              // 6-Column Icon Grid
              Expanded(
                child: icons.isEmpty
                    ? Center(
                        child: Text(
                          l10n.translate('no_icons_found'),
                          style: TextStyle(
                            color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                          ),
                        ),
                      )
                    : GridView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                        itemCount: icons.length,
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 6,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: 1.0,
                        ),
                        itemBuilder: (context, i) {
                          final item = icons[i];
                          final isSelected = item.icon.codePoint == widget.selectedIconCodePoint;

                          return InkWell(
                            onTap: () => widget.onIconSelected(item.icon.codePoint),
                            borderRadius: BorderRadius.circular(12),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? habitColor.withValues(alpha: 0.2)
                                    : (isDark ? MizanColors.darkBg : MizanColors.lightBg),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected
                                      ? habitColor
                                      : (isDark ? MizanColors.borderDark : MizanColors.borderLight),
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              child: Icon(
                                item.icon,
                                size: 24,
                                color: isSelected
                                    ? habitColor
                                    : (isDark ? MizanColors.textPrimaryDark : MizanColors.textPrimaryLight),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
