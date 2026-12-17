import '../l10n/app_localizations.dart';

class FocusCategory {
  final String id;
  final String name;
  final int colorValue;
  final String? defaultKey;

  const FocusCategory({
    required this.id,
    required this.name,
    this.colorValue = 0xFF5B4BDB,
    this.defaultKey,
  });

  String localizedName(AppLocalizations l10n) {
    if (defaultKey != null && defaultKey!.isNotEmpty) {
      return l10n.translate(defaultKey!);
    }
    return name;
  }

  FocusCategory copyWith({
    String? id,
    String? name,
    int? colorValue,
    String? defaultKey,
    bool clearDefaultKey = false,
  }) {
    return FocusCategory(
      id: id ?? this.id,
      name: name ?? this.name,
      colorValue: colorValue ?? this.colorValue,
      defaultKey: clearDefaultKey ? null : (defaultKey ?? this.defaultKey),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'colorValue': colorValue,
        if (defaultKey != null) 'defaultKey': defaultKey,
      };

  factory FocusCategory.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String? ?? 'cat_default';
    final name = json['name'] as String? ?? 'مذاكرة';
    var defaultKey = json['defaultKey'] as String?;
    // Safe migration for existing saved default Study category
    if (defaultKey == null &&
        id == 'cat_study' &&
        (name == 'مذاكرة' || name == 'المذاكرة' || name == 'Study')) {
      defaultKey = 'focus_cat_study';
    }
    return FocusCategory(
      id: id,
      name: name,
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF5B4BDB,
      defaultKey: defaultKey,
    );
  }

  static List<FocusCategory> get defaults => const [
        FocusCategory(
          id: 'cat_study',
          name: 'مذاكرة',
          colorValue: 0xFF5B4BDB,
          defaultKey: 'focus_cat_study',
        ),
      ];
}
