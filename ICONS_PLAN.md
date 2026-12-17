# Habit Icon Catalog & Picker Plan (`ICONS_PLAN.md`)

## Icon Pack & License
- **Pack**: Google **Material Symbols Rounded** via `material_symbols_icons: ^4.2960.0` (already in `pubspec.yaml`, zero new dependencies).
- **License**: Apache License 2.0 (permissive open-source).
- **Style**: Uniform rounded outline (`weight: 400`, `fill: 0`, `opticalSize: 24`, 24px grid, ~2px stroke).

## Completed
- [x] **Category Filter Chips UI (`lib/widgets/habit_icon_picker_dialog.dart`)**:
  - Increased horizontal filter bar height to `52dp` with clean padding so chip labels are never clipped.
  - Added auto-scroll into view (`Scrollable.ensureVisible`) when selecting any category chip, working in both LTR and RTL.
  - Localized sheet title, search hint, "All" chip, category labels, empty state, and icon tooltips.
- [x] **Deduplicated & Expanded Catalog (`tools/generate_habit_icons.py`, `lib/models/habit_icon_catalog.dart`)**:
  - Removed all 39 duplicate glyphs and expanded to **304 unique icons** across **16 categories** (16–22 icons per category):
    Time of Day, Worship & Spirituality, Health & Body, Fitness & Sport, Food & Water, Sleep & Rest, Study & Learning, Work & Productivity, Home & Chores, Family & Social, Finance, Mind & Mood, Nature & Outdoors, Hobbies & Creativity, Travel & Transport, Habits to Quit.
  - Every entry has a stable `iconKey`, unique `Symbols.*_rounded` glyph, `labelAr`, `labelEn`, `tagsAr`, and `tagsEn`.
  - Bilingual search (`matches(query)`) matches both Arabic (with diacritic/alef/ta-marbuta normalization) and English keywords regardless of active UI language.
  - All 38 removed duplicate/legacy keys are preserved in `HabitIconCatalog.legacyAliases` and `HabitIconCatalog.resolveKey()` so existing saved habits never break.
- [x] **Android Home Widget & Alarm Compatibility (`HabitIconMapper.kt`, `res/drawable/ic_habit_*.xml`)**:
  - Generated compact 24dp 2px-stroke vector drawables for all 304 icons and mapped all 38 legacy alias keys in `HabitIconMapper.kt` to their kept twin drawable (with `ic_habit_check` fallback).
- [x] **Unit Tests (`test/lang_icons_habit_form_test.dart`, `test/habit_migration_test.dart`)**:
  - Verified 300+ unique IDs, zero duplicate glyphs, 15–30 icons per category, bilingual labels/keywords, AR & EN search, native drawable existence, and legacy alias resolution.
