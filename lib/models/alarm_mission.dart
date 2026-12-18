import 'dart:math' as math;
import 'package:flutter/material.dart';

enum AlarmMissionGroup { main, wakeYourBody }

enum MathDifficulty {
  easy,
  normal,
  hard;

  static MathDifficulty fromString(String? raw) {
    return switch (raw) {
      'easy' => MathDifficulty.easy,
      'hard' => MathDifficulty.hard,
      _ => MathDifficulty.normal,
    };
  }

  String get l10nKey => switch (this) {
        MathDifficulty.easy => 'mission_math_easy',
        MathDifficulty.normal => 'mission_math_normal',
        MathDifficulty.hard => 'mission_math_hard',
      };

  String get exampleEquation => switch (this) {
        MathDifficulty.easy => '5+7=',
        MathDifficulty.normal => '24+35=',
        MathDifficulty.hard => '142+253=',
      };
}

enum AlarmMissionType {
  // Group A — Main Missions (soft teal/cyan tiles)
  findColorTiles,
  typing,
  math,
  // Group B — Wake your body (soft purple tiles)
  qrBarcode,
  shake;

  AlarmMissionGroup get group => switch (this) {
        AlarmMissionType.findColorTiles ||
        AlarmMissionType.typing ||
        AlarmMissionType.math =>
          AlarmMissionGroup.main,
        AlarmMissionType.qrBarcode ||
        AlarmMissionType.shake =>
          AlarmMissionGroup.wakeYourBody,
      };

  IconData get icon => switch (this) {
        AlarmMissionType.findColorTiles => Icons.grid_view_rounded,
        AlarmMissionType.typing => Icons.keyboard_alt_outlined,
        AlarmMissionType.math => Icons.calculate_outlined,
        AlarmMissionType.qrBarcode => Icons.qr_code_scanner_rounded,
        AlarmMissionType.shake => Icons.screen_rotation_rounded,
      };

  Color get tileColor => switch (this) {
        AlarmMissionType.findColorTiles => const Color(0xFF2DD4BF),
        AlarmMissionType.typing => const Color(0xFF38BDF8),
        AlarmMissionType.math => const Color(0xFF22D3EE),
        AlarmMissionType.qrBarcode => const Color(0xFF818CF8),
        AlarmMissionType.shake => const Color(0xFFC084FC),
      };

  String get l10nKey => switch (this) {
        AlarmMissionType.findColorTiles => 'mission_find_color_tiles',
        AlarmMissionType.typing => 'mission_typing',
        AlarmMissionType.math => 'mission_math',
        AlarmMissionType.qrBarcode => 'mission_qr_barcode',
        AlarmMissionType.shake => 'mission_shake',
      };

  static AlarmMissionType? tryFromString(String? raw) {
    return switch (raw) {
      'findColorTiles' => AlarmMissionType.findColorTiles,
      'typing' => AlarmMissionType.typing,
      'math' => AlarmMissionType.math,
      'qrBarcode' => AlarmMissionType.qrBarcode,
      'shake' => AlarmMissionType.shake,
      _ => null,
    };
  }

  static AlarmMissionType fromString(String? raw) {
    return tryFromString(raw) ?? AlarmMissionType.math;
  }
}

class AlarmMission {
  static const int maxSlots = 5;

  final AlarmMissionType type;

  /// For `findColorTiles`: number of rounds (default 3).
  final int rounds;

  /// For `typing`: user's own custom exact word or phrase (NO default presets).
  final String targetPhrase;

  /// For `math`: strictly 2 addition-only problems.
  final int problemCount;

  /// For `math`: Easy (1-digit), Normal (2-digit), Hard (3-digit).
  final MathDifficulty mathDifficulty;

  /// For `shake`: target shake count.
  final int targetCount;

  /// For `shake`: `'low' | 'medium' | 'high'`.
  final String sensitivity;

  /// For `qrBarcode`: exact saved QR/barcode decoded value (stored locally only).
  final String targetLabel;

  const AlarmMission({
    required this.type,
    this.rounds = 3,
    this.targetPhrase = '',
    this.problemCount = 2,
    this.mathDifficulty = MathDifficulty.normal,
    this.targetCount = 25,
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
      AlarmMissionType.math => const AlarmMission(
          type: AlarmMissionType.math,
          problemCount: 2,
          mathDifficulty: MathDifficulty.normal,
        ),
      AlarmMissionType.qrBarcode => const AlarmMission(
          type: AlarmMissionType.qrBarcode,
          targetLabel: '',
        ),
      AlarmMissionType.shake => const AlarmMission(
          type: AlarmMissionType.shake,
          targetCount: 25,
          sensitivity: 'medium',
        ),
    };
  }

  AlarmMission copyWith({
    AlarmMissionType? type,
    int? rounds,
    String? targetPhrase,
    int? problemCount,
    MathDifficulty? mathDifficulty,
    int? targetCount,
    String? sensitivity,
    String? targetLabel,
  }) {
    return AlarmMission(
      type: type ?? this.type,
      rounds: (rounds ?? this.rounds).clamp(1, 6),
      targetPhrase: targetPhrase ?? this.targetPhrase,
      problemCount: 2, // Math is strictly 2 addition-only problems
      mathDifficulty: mathDifficulty ?? this.mathDifficulty,
      targetCount: (targetCount ?? this.targetCount).clamp(10, 100),
      sensitivity: sensitivity ?? this.sensitivity,
      targetLabel: targetLabel ?? this.targetLabel,
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'rounds': rounds,
        'targetPhrase': targetPhrase,
        'problemCount': type == AlarmMissionType.math ? 2 : problemCount,
        'mathDifficulty': mathDifficulty.name,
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
      mathDifficulty: MathDifficulty.fromString(
        json['mathDifficulty'] as String?,
      ),
      targetCount: ((json['targetCount'] as num?)?.toInt() ?? 25).clamp(10, 100),
      sensitivity: json['sensitivity'] as String? ?? 'medium',
      targetLabel: json['targetLabel'] as String? ?? '',
    );
  }
}

class AdditionMathProblem {
  final int a;
  final int b;
  final int answer;

  const AdditionMathProblem({
    required this.a,
    required this.b,
    required this.answer,
  });

  /// Compact addition-only equation display (e.g., `24+35=`).
  String get expression => '$a+$b=';
}

/// Strictly generates 2 random ADDITION-ONLY (`+`) problems according to [MathDifficulty]:
/// - Easy: 1-digit + 1-digit (`1..9`)
/// - Normal: 2-digit + 2-digit (`10..99`)
/// - Hard: 3-digit + 3-digit (`100..999`)
class MathMissionEngine {
  static const int requiredProblems = 2;

  static List<AdditionMathProblem> generatePair({
    MathDifficulty difficulty = MathDifficulty.normal,
    math.Random? rng,
  }) {
    final r = rng ?? math.Random();
    return List.generate(
      requiredProblems,
      (_) => generateOne(difficulty: difficulty, rng: r),
    );
  }

  static AdditionMathProblem generateOne({
    MathDifficulty difficulty = MathDifficulty.normal,
    math.Random? rng,
  }) {
    final r = rng ?? math.Random();
    final (minVal, span) = switch (difficulty) {
      MathDifficulty.easy => (1, 9), // 1..9
      MathDifficulty.normal => (10, 90), // 10..99
      MathDifficulty.hard => (100, 900), // 100..999
    };
    final a = minVal + r.nextInt(span);
    final b = minVal + r.nextInt(span);
    return AdditionMathProblem(
      a: a,
      b: b,
      answer: a + b,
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
