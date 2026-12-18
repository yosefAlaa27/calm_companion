import 'dart:math' as math;
import 'package:flutter/material.dart';

enum AlarmMissionGroup { main, wakeYourBody }

enum AlarmMissionType {
  // Group A — Main Missions (soft teal/cyan tiles)
  findColorTiles,
  typing,
  math,
  // Group B — Wake your body (soft purple tiles)
  step,
  qrBarcode,
  shake,
  squat;

  AlarmMissionGroup get group => switch (this) {
        AlarmMissionType.findColorTiles ||
        AlarmMissionType.typing ||
        AlarmMissionType.math =>
          AlarmMissionGroup.main,
        AlarmMissionType.step ||
        AlarmMissionType.qrBarcode ||
        AlarmMissionType.shake ||
        AlarmMissionType.squat =>
          AlarmMissionGroup.wakeYourBody,
      };

  IconData get icon => switch (this) {
        AlarmMissionType.findColorTiles => Icons.grid_view_rounded,
        AlarmMissionType.typing => Icons.keyboard_alt_outlined,
        AlarmMissionType.math => Icons.calculate_outlined,
        AlarmMissionType.step => Icons.directions_walk_rounded,
        AlarmMissionType.qrBarcode => Icons.qr_code_scanner_rounded,
        AlarmMissionType.shake => Icons.screen_rotation_rounded,
        AlarmMissionType.squat => Icons.fitness_center_rounded,
      };

  Color get tileColor => switch (this) {
        AlarmMissionType.findColorTiles => const Color(0xFF2DD4BF),
        AlarmMissionType.typing => const Color(0xFF38BDF8),
        AlarmMissionType.math => const Color(0xFF22D3EE),
        AlarmMissionType.step => const Color(0xFFA78BFA),
        AlarmMissionType.qrBarcode => const Color(0xFF818CF8),
        AlarmMissionType.shake => const Color(0xFFC084FC),
        AlarmMissionType.squat => const Color(0xFFE879F9),
      };

  String get l10nKey => switch (this) {
        AlarmMissionType.findColorTiles => 'mission_find_color_tiles',
        AlarmMissionType.typing => 'mission_typing',
        AlarmMissionType.math => 'mission_math',
        AlarmMissionType.step => 'mission_step',
        AlarmMissionType.qrBarcode => 'mission_qr_barcode',
        AlarmMissionType.shake => 'mission_shake',
        AlarmMissionType.squat => 'mission_squat',
      };

  static AlarmMissionType fromString(String? raw) {
    return switch (raw) {
      'findColorTiles' => AlarmMissionType.findColorTiles,
      'typing' => AlarmMissionType.typing,
      'math' => AlarmMissionType.math,
      'step' => AlarmMissionType.step,
      'qrBarcode' => AlarmMissionType.qrBarcode,
      'shake' => AlarmMissionType.shake,
      'squat' => AlarmMissionType.squat,
      _ => AlarmMissionType.math,
    };
  }
}

class AlarmMission {
  static const int maxSlots = 5;

  final AlarmMissionType type;

  /// For `findColorTiles`: number of rounds (default 3).
  final int rounds;

  /// For `typing`: user's own custom exact word or phrase (NO default presets).
  final String targetPhrase;

  /// For `math`: strictly 2 two-digit addition/subtraction problems.
  final int problemCount;

  /// For `step`, `shake`, `squat`: target motion count.
  final int targetCount;

  /// For `shake`: `'low' | 'medium' | 'high'`.
  final String sensitivity;

  /// For `qrBarcode`: exact saved QR/barcode decoded value.
  final String targetLabel;

  const AlarmMission({
    required this.type,
    this.rounds = 3,
    this.targetPhrase = '',
    this.problemCount = 2,
    this.targetCount = 20,
    this.sensitivity = 'medium',
    this.targetLabel = '',
  });

  factory AlarmMission.defaults(AlarmMissionType type) {
    return switch (type) {
      AlarmMissionType.findColorTiles =>
        const AlarmMission(type: AlarmMissionType.findColorTiles, rounds: 3),
      AlarmMissionType.typing => const AlarmMission(
          type: AlarmMissionType.typing,
          targetPhrase: '', // No preset/default phrases
        ),
      AlarmMissionType.math =>
        const AlarmMission(type: AlarmMissionType.math, problemCount: 2),
      AlarmMissionType.step =>
        const AlarmMission(type: AlarmMissionType.step, targetCount: 20),
      AlarmMissionType.qrBarcode => const AlarmMission(
          type: AlarmMissionType.qrBarcode,
          targetLabel: '',
        ),
      AlarmMissionType.shake => const AlarmMission(
          type: AlarmMissionType.shake,
          targetCount: 25,
          sensitivity: 'medium',
        ),
      AlarmMissionType.squat =>
        const AlarmMission(type: AlarmMissionType.squat, targetCount: 10),
    };
  }

  AlarmMission copyWith({
    AlarmMissionType? type,
    int? rounds,
    String? targetPhrase,
    int? problemCount,
    int? targetCount,
    String? sensitivity,
    String? targetLabel,
  }) {
    return AlarmMission(
      type: type ?? this.type,
      rounds: (rounds ?? this.rounds).clamp(1, 6),
      targetPhrase: targetPhrase ?? this.targetPhrase,
      problemCount: 2, // Math is strictly 2 two-digit +/- problems
      targetCount: (targetCount ?? this.targetCount).clamp(5, 100),
      sensitivity: sensitivity ?? this.sensitivity,
      targetLabel: targetLabel ?? this.targetLabel,
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'rounds': rounds,
        'targetPhrase': targetPhrase,
        'problemCount': type == AlarmMissionType.math ? 2 : problemCount,
        'targetCount': targetCount,
        'sensitivity': sensitivity,
        'targetLabel': targetLabel,
      };

  factory AlarmMission.fromJson(Map<String, dynamic> json) {
    final t = AlarmMissionType.fromString(json['type'] as String?);
    return AlarmMission(
      type: t,
      rounds: ((json['rounds'] as num?)?.toInt() ?? 3).clamp(1, 6),
      targetPhrase: json['targetPhrase'] as String? ?? '',
      problemCount: 2,
      targetCount: ((json['targetCount'] as num?)?.toInt() ?? 20).clamp(5, 100),
      sensitivity: json['sensitivity'] as String? ?? 'medium',
      targetLabel: json['targetLabel'] as String? ?? '',
    );
  }
}

class TwoDigitMathProblem {
  final int a;
  final int b;
  final bool isAddition;
  final int answer;

  const TwoDigitMathProblem({
    required this.a,
    required this.b,
    required this.isAddition,
    required this.answer,
  });

  /// Compact equation display matching reference screenshot (e.g., `40+26=`).
  String get expression => '$a${isAddition ? '+' : '-'}$b=';
}

/// Strictly generates 2 random addition/subtraction problems with 2-digit numbers (10..99).
class MathMissionEngine {
  static const int requiredProblems = 2;

  static List<TwoDigitMathProblem> generatePair([math.Random? rng]) {
    final r = rng ?? math.Random();
    return List.generate(requiredProblems, (_) => generateOne(r));
  }

  static TwoDigitMathProblem generateOne([math.Random? rng]) {
    final r = rng ?? math.Random();
    final isAdd = r.nextBool();
    int a = 10 + r.nextInt(90); // 10..99
    int b = 10 + r.nextInt(90); // 10..99
    if (!isAdd && b > a) {
      final tmp = a;
      a = b;
      b = tmp;
    }
    return TwoDigitMathProblem(
      a: a,
      b: b,
      isAddition: isAdd,
      answer: isAdd ? a + b : a - b,
    );
  }
}

class TypingMissionNormalizer {
  static final RegExp _arabicDiacritics =
      RegExp(r'[\u064B-\u065F\u0670\u0640]');
  static final RegExp _multiSpace = RegExp(r'\s+');

  static String normalize(String input) {
    var s = input.trim().replaceAll(_arabicDiacritics, '');
    s = s
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ٱ', 'ا')
        .replaceAll('ى', 'ي');
    s = s.replaceAll(_multiSpace, ' ').toLowerCase();
    return s;
  }

  static bool matches(String typed, String target) {
    final normTarget = normalize(target);
    if (normTarget.isEmpty) return false;
    return normalize(typed) == normTarget;
  }
}

class QrBarcodeMatcher {
  static bool matchesExact(String scanned, String savedCode) {
    final cleanSaved = savedCode.trim();
    if (cleanSaved.isEmpty) return false;
    return scanned.trim() == cleanSaved;
  }
}

class ColorTilesRound {
  final int gridSize;
  final Color targetColor;
  final String targetColorKey;
  final Set<int> targetIndices;
  final List<Color> tileColors;

  const ColorTilesRound({
    required this.gridSize,
    required this.targetColor,
    required this.targetColorKey,
    required this.targetIndices,
    required this.tileColors,
  });
}

class ColorTilesPuzzleGenerator {
  static const List<(String, Color)> palette = [
    ('teal', Color(0xFF2DD4BF)),
    ('amber', Color(0xFFFBBF24)),
    ('violet', Color(0xFFA78BFA)),
    ('sky', Color(0xFF38BDF8)),
  ];

  static ColorTilesRound generateRound({
    int gridSize = 3,
    math.Random? rng,
  }) {
    final r = rng ?? math.Random();
    final total = gridSize * gridSize;
    final targetEntry = palette[r.nextInt(palette.length)];
    final distractors = palette.where((e) => e.$1 != targetEntry.$1).toList();

    final targetCount = 3 + r.nextInt(2); // 3 or 4 matching tiles
    final indices = List<int>.generate(total, (i) => i)..shuffle(r);
    final targets = indices.take(targetCount).toSet();

    final colors = List<Color>.generate(total, (i) {
      if (targets.contains(i)) return targetEntry.$2;
      return distractors[r.nextInt(distractors.length)].$2;
    });

    return ColorTilesRound(
      gridSize: gridSize,
      targetColor: targetEntry.$2,
      targetColorKey: targetEntry.$1,
      targetIndices: targets,
      tileColors: colors,
    );
  }
}
