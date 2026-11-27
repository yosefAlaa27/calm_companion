enum FocusPhaseType {
  focus,
  shortBreak,
  longBreak;

  static FocusPhaseType fromKey(String? key) {
    for (final v in FocusPhaseType.values) {
      if (v.name == key) return v;
    }
    return FocusPhaseType.focus;
  }
}

class FocusSession {
  final String id;
  final String categoryId;
  final FocusPhaseType phaseType;
  final int plannedSec;
  final int actualSec;
  final int overtimeSec;
  final DateTime startedAt;
  final bool completed;

  const FocusSession({
    required this.id,
    required this.categoryId,
    this.phaseType = FocusPhaseType.focus,
    required this.plannedSec,
    required this.actualSec,
    this.overtimeSec = 0,
    required this.startedAt,
    required this.completed,
  });

  String get dateKey {
    final y = startedAt.year.toString().padLeft(4, '0');
    final m = startedAt.month.toString().padLeft(2, '0');
    final d = startedAt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  int get totalMinutes => (actualSec / 60).round();

  FocusSession copyWith({
    String? id,
    String? categoryId,
    FocusPhaseType? phaseType,
    int? plannedSec,
    int? actualSec,
    int? overtimeSec,
    DateTime? startedAt,
    bool? completed,
  }) {
    return FocusSession(
      id: id ?? this.id,
      categoryId: categoryId ?? this.categoryId,
      phaseType: phaseType ?? this.phaseType,
      plannedSec: plannedSec ?? this.plannedSec,
      actualSec: actualSec ?? this.actualSec,
      overtimeSec: overtimeSec ?? this.overtimeSec,
      startedAt: startedAt ?? this.startedAt,
      completed: completed ?? this.completed,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'categoryId': categoryId,
        'phaseType': phaseType.name,
        'plannedSec': plannedSec,
        'actualSec': actualSec,
        'overtimeSec': overtimeSec,
        'startedAt': startedAt.toIso8601String(),
        'completed': completed,
      };

  factory FocusSession.fromJson(Map<String, dynamic> json) => FocusSession(
        id: json['id'] as String? ?? DateTime.now().millisecondsSinceEpoch.toString(),
        categoryId: json['categoryId'] as String? ?? 'cat_study',
        phaseType: FocusPhaseType.fromKey(json['phaseType'] as String?),
        plannedSec: (json['plannedSec'] as num?)?.toInt() ?? 1500,
        actualSec: (json['actualSec'] as num?)?.toInt() ?? 1500,
        overtimeSec: (json['overtimeSec'] as num?)?.toInt() ?? 0,
        startedAt: json['startedAt'] != null
            ? (DateTime.tryParse(json['startedAt'] as String) ?? DateTime.now())
            : DateTime.now(),
        completed: json['completed'] as bool? ?? true,
      );
}
