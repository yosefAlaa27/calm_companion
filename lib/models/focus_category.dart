class FocusCategory {
  final String id;
  final String name;
  final int colorValue;

  const FocusCategory({
    required this.id,
    required this.name,
    this.colorValue = 0xFF5B4BDB,
  });

  FocusCategory copyWith({
    String? id,
    String? name,
    int? colorValue,
  }) {
    return FocusCategory(
      id: id ?? this.id,
      name: name ?? this.name,
      colorValue: colorValue ?? this.colorValue,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'colorValue': colorValue,
      };

  factory FocusCategory.fromJson(Map<String, dynamic> json) => FocusCategory(
        id: json['id'] as String? ?? 'cat_default',
        name: json['name'] as String? ?? 'المذاكرة',
        colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF5B4BDB,
      );

  static List<FocusCategory> get defaults => const [
        FocusCategory(id: 'cat_study', name: 'المذاكرة', colorValue: 0xFF5B4BDB),
        FocusCategory(id: 'cat_workout', name: 'تمرين', colorValue: 0xFF1E8E5A),
      ];
}
