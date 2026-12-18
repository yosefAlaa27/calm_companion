import 'package:flutter/material.dart';
import 'alarm_mission.dart';

enum WakeSoundType {
  intense,
  gentle,
  nature,
  device;

  static WakeSoundType fromString(String? raw) {
    return switch (raw) {
      'gentle' => WakeSoundType.gentle,
      'nature' => WakeSoundType.nature,
      'device' => WakeSoundType.device,
      _ => WakeSoundType.intense,
    };
  }
}

enum WakeUpStyle {
  gentle,
  intense,
  extraLoud;

  static WakeUpStyle fromString(String? raw) {
    return switch (raw) {
      'gentle' => WakeUpStyle.gentle,
      'extraLoud' => WakeUpStyle.extraLoud,
      _ => WakeUpStyle.intense,
    };
  }
}

class AlarmSoundPreset {
  final String id;
  final WakeSoundType type;
  final String l10nKey;
  final IconData icon;

  const AlarmSoundPreset({
    required this.id,
    required this.type,
    required this.l10nKey,
    required this.icon,
  });
}

class AlarmSoundCatalog {
  static const String defaultSoundId = 'alarm_classic_beep';

  static const List<AlarmSoundPreset> intense = [
    AlarmSoundPreset(
      id: 'alarm_classic_beep',
      type: WakeSoundType.intense,
      l10nKey: 'alarm_sound_classic_beep',
      icon: Icons.notifications_active_rounded,
    ),
    AlarmSoundPreset(
      id: 'alarm_escalating',
      type: WakeSoundType.intense,
      l10nKey: 'alarm_sound_escalating',
      icon: Icons.trending_up_rounded,
    ),
    AlarmSoundPreset(
      id: 'alarm_siren',
      type: WakeSoundType.intense,
      l10nKey: 'alarm_sound_siren',
      icon: Icons.campaign_rounded,
    ),
    AlarmSoundPreset(
      id: 'alarm_buzzer',
      type: WakeSoundType.intense,
      l10nKey: 'alarm_sound_buzzer',
      icon: Icons.graphic_eq_rounded,
    ),
    AlarmSoundPreset(
      id: 'alarm_bell',
      type: WakeSoundType.intense,
      l10nKey: 'alarm_sound_bell',
      icon: Icons.alarm_rounded,
    ),
    AlarmSoundPreset(
      id: 'alarm_rapid_pulse',
      type: WakeSoundType.intense,
      l10nKey: 'alarm_sound_rapid_pulse',
      icon: Icons.bolt_rounded,
    ),
    AlarmSoundPreset(
      id: 'alarm_two_tone',
      type: WakeSoundType.intense,
      l10nKey: 'alarm_sound_two_tone',
      icon: Icons.surround_sound_rounded,
    ),
  ];

  static const List<AlarmSoundPreset> gentle = [
    AlarmSoundPreset(
      id: 'soft_chimes',
      type: WakeSoundType.gentle,
      l10nKey: 'alarm_sound_soft_chimes',
      icon: Icons.music_note_rounded,
    ),
    AlarmSoundPreset(
      id: 'rain',
      type: WakeSoundType.nature,
      l10nKey: 'focus_sound_rain',
      icon: Icons.water_drop_rounded,
    ),
    AlarmSoundPreset(
      id: 'fire',
      type: WakeSoundType.nature,
      l10nKey: 'focus_sound_fire',
      icon: Icons.local_fire_department_rounded,
    ),
    AlarmSoundPreset(
      id: 'forest',
      type: WakeSoundType.nature,
      l10nKey: 'focus_sound_forest',
      icon: Icons.forest_rounded,
    ),
    AlarmSoundPreset(
      id: 'waves',
      type: WakeSoundType.nature,
      l10nKey: 'focus_sound_waves',
      icon: Icons.waves_rounded,
    ),
    AlarmSoundPreset(
      id: 'wind',
      type: WakeSoundType.nature,
      l10nKey: 'focus_sound_wind',
      icon: Icons.air_rounded,
    ),
    AlarmSoundPreset(
      id: 'thunder',
      type: WakeSoundType.nature,
      l10nKey: 'focus_sound_thunder',
      icon: Icons.thunderstorm_rounded,
    ),
    AlarmSoundPreset(
      id: 'night',
      type: WakeSoundType.nature,
      l10nKey: 'focus_sound_night',
      icon: Icons.nights_stay_rounded,
    ),
    AlarmSoundPreset(
      id: 'birds',
      type: WakeSoundType.nature,
      l10nKey: 'focus_sound_birds',
      icon: Icons.flutter_dash_rounded,
    ),
  ];

  static AlarmSoundPreset? findById(String id) {
    for (final p in intense) {
      if (p.id == id) return p;
    }
    for (final p in gentle) {
      if (p.id == id) return p;
    }
    return null;
  }
}

class WakeAlarm {
  static const int currentSchemaVersion = 2;

  final int schemaVersion;
  final String id;
  final int hour; // 0..23 internally; displayed & edited strictly in 12h AM/PM
  final int minute; // 0..59
  /// ISO weekdays `1=Mon .. 7=Sun`. Empty list = one-shot alarm.
  final List<int> weekdays;
  final bool enabled;
  final String label;

  final WakeSoundType soundType;
  final String soundId;
  final String soundTitle;
  final String? soundUri;

  final int volumePercent;
  final WakeUpStyle wakeStyle;
  final int gentleRampSeconds;
  final int extraLoudRampSeconds;

  final bool snoozeEnabled;
  final int snoozeDurationMinutes;
  final int snoozeMaxCount;
  final int maxRingMinutes;

  /// Up to 5 configured wake-up missions.
  final List<AlarmMission> missions;

  /// Post-dismissal Wake-Up Check (soft fade-in, zero vibration).
  final bool wakeUpCheckEnabled;
  final int wakeUpCheckDelayMinutes;
  final int wakeUpCheckTimeoutSeconds;

  /// ISO date key (`YYYY-MM-DD`) to skip exactly once; auto-resumes after that date.
  final String? skipOnceDateKey;

  /// Optional local file path (or web data URI) for custom alarm background image.
  /// Stored locally on device — never uploaded to cloud storage.
  final String? wallpaperPath;

  final int createdAtMs;
  final int updatedAtMs;

  const WakeAlarm({
    this.schemaVersion = currentSchemaVersion,
    required this.id,
    required this.hour,
    required this.minute,
    this.weekdays = const [1, 2, 3, 4, 5, 6, 7],
    this.enabled = true,
    this.label = '',
    this.soundType = WakeSoundType.intense,
    this.soundId = AlarmSoundCatalog.defaultSoundId,
    this.soundTitle = '',
    this.soundUri,
    this.volumePercent = 80,
    this.wakeStyle = WakeUpStyle.gentle,
    this.gentleRampSeconds = 30,
    this.extraLoudRampSeconds = 60,
    this.snoozeEnabled = true,
    this.snoozeDurationMinutes = 5,
    this.snoozeMaxCount = 3,
    this.maxRingMinutes = 10,
    this.missions = const [],
    this.wakeUpCheckEnabled = false,
    this.wakeUpCheckDelayMinutes = 5,
    this.wakeUpCheckTimeoutSeconds = 60,
    this.skipOnceDateKey,
    this.wallpaperPath,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  bool get isOneShot => weekdays.isEmpty;

  bool get isDaily {
    final unique = weekdays.where((d) => d >= 1 && d <= 7).toSet();
    return unique.length == 7;
  }

  WakeAlarm copyWith({
    int? schemaVersion,
    String? id,
    int? hour,
    int? minute,
    List<int>? weekdays,
    bool? enabled,
    String? label,
    WakeSoundType? soundType,
    String? soundId,
    String? soundTitle,
    String? soundUri,
    bool clearSoundUri = false,
    int? volumePercent,
    WakeUpStyle? wakeStyle,
    int? gentleRampSeconds,
    int? extraLoudRampSeconds,
    bool? snoozeEnabled,
    int? snoozeDurationMinutes,
    int? snoozeMaxCount,
    int? maxRingMinutes,
    List<AlarmMission>? missions,
    bool? wakeUpCheckEnabled,
    int? wakeUpCheckDelayMinutes,
    int? wakeUpCheckTimeoutSeconds,
    String? skipOnceDateKey,
    bool clearSkipOnceDateKey = false,
    String? wallpaperPath,
    bool clearWallpaperPath = false,
    int? createdAtMs,
    int? updatedAtMs,
  }) {
    final cappedMissions = missions != null
        ? missions.take(AlarmMission.maxSlots).toList()
        : this.missions;
    return WakeAlarm(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      id: id ?? this.id,
      hour: (hour ?? this.hour).clamp(0, 23),
      minute: (minute ?? this.minute).clamp(0, 59),
      weekdays: weekdays ?? this.weekdays,
      enabled: enabled ?? this.enabled,
      label: label ?? this.label,
      soundType: soundType ?? this.soundType,
      soundId: soundId ?? this.soundId,
      soundTitle: soundTitle ?? this.soundTitle,
      soundUri: clearSoundUri ? null : (soundUri ?? this.soundUri),
      volumePercent: (volumePercent ?? this.volumePercent).clamp(10, 100),
      wakeStyle: wakeStyle ?? this.wakeStyle,
      gentleRampSeconds:
          (gentleRampSeconds ?? this.gentleRampSeconds).clamp(0, 180),
      extraLoudRampSeconds:
          (extraLoudRampSeconds ?? this.extraLoudRampSeconds).clamp(10, 300),
      snoozeEnabled: snoozeEnabled ?? this.snoozeEnabled,
      snoozeDurationMinutes:
          (snoozeDurationMinutes ?? this.snoozeDurationMinutes).clamp(1, 60),
      snoozeMaxCount: (snoozeMaxCount ?? this.snoozeMaxCount).clamp(1, 10),
      maxRingMinutes: (maxRingMinutes ?? this.maxRingMinutes).clamp(1, 60),
      missions: cappedMissions,
      wakeUpCheckEnabled: wakeUpCheckEnabled ?? this.wakeUpCheckEnabled,
      wakeUpCheckDelayMinutes:
          (wakeUpCheckDelayMinutes ?? this.wakeUpCheckDelayMinutes).clamp(1, 30),
      wakeUpCheckTimeoutSeconds:
          (wakeUpCheckTimeoutSeconds ?? this.wakeUpCheckTimeoutSeconds)
              .clamp(15, 180),
      skipOnceDateKey:
          clearSkipOnceDateKey ? null : (skipOnceDateKey ?? this.skipOnceDateKey),
      wallpaperPath:
          clearWallpaperPath ? null : (wallpaperPath ?? this.wallpaperPath),
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'id': id,
        'hour': hour,
        'minute': minute,
        'weekdays': weekdays,
        'enabled': enabled,
        'label': label,
        'soundType': soundType.name,
        'soundId': soundId,
        'soundTitle': soundTitle,
        'soundUri': soundUri,
        'volumePercent': volumePercent,
        'wakeStyle': wakeStyle.name,
        'gentleRampSeconds': gentleRampSeconds,
        'extraLoudRampSeconds': extraLoudRampSeconds,
        'snoozeEnabled': snoozeEnabled,
        'snoozeDurationMinutes': snoozeDurationMinutes,
        'snoozeMaxCount': snoozeMaxCount,
        'maxRingMinutes': maxRingMinutes,
        'missions': missions.map((m) => m.toJson()).toList(),
        'wakeUpCheckEnabled': wakeUpCheckEnabled,
        'wakeUpCheckDelayMinutes': wakeUpCheckDelayMinutes,
        'wakeUpCheckTimeoutSeconds': wakeUpCheckTimeoutSeconds,
        'skipOnceDateKey': skipOnceDateKey,
        'wallpaperPath': wallpaperPath,
        'createdAtMs': createdAtMs,
        'updatedAtMs': updatedAtMs,
      };

  factory WakeAlarm.fromJson(Map<String, dynamic> json) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final rawDays = json['weekdays'];
    final parsedDays = <int>[];
    if (rawDays is List) {
      for (final d in rawDays) {
        if (d is num) {
          final v = d.toInt();
          if (v >= 1 && v <= 7 && !parsedDays.contains(v)) {
            parsedDays.add(v);
          }
        }
      }
      parsedDays.sort();
    }

    final rawMissions = json['missions'];
    final parsedMissions = <AlarmMission>[];
    if (rawMissions is List) {
      for (final m in rawMissions) {
        if (m is Map && parsedMissions.length < AlarmMission.maxSlots) {
          final map = Map<String, dynamic>.from(m);
          if (AlarmMissionType.tryFromString(map['type'] as String?) != null) {
            parsedMissions.add(AlarmMission.fromJson(map));
          }
        }
      }
    }

    return WakeAlarm(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 2,
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'alarm_$nowMs',
      hour: ((json['hour'] as num?)?.toInt() ?? 7).clamp(0, 23),
      minute: ((json['minute'] as num?)?.toInt() ?? 0).clamp(0, 59),
      weekdays: parsedDays,
      enabled: json['enabled'] as bool? ?? true,
      label: json['label'] as String? ?? '',
      soundType: WakeSoundType.fromString(json['soundType'] as String?),
      soundId: (json['soundId'] as String?)?.isNotEmpty == true
          ? json['soundId'] as String
          : AlarmSoundCatalog.defaultSoundId,
      soundTitle: json['soundTitle'] as String? ?? '',
      soundUri: json['soundUri'] as String?,
      volumePercent:
          ((json['volumePercent'] as num?)?.toInt() ?? 80).clamp(10, 100),
      wakeStyle: WakeUpStyle.fromString(json['wakeStyle'] as String?),
      gentleRampSeconds:
          ((json['gentleRampSeconds'] as num?)?.toInt() ?? 30).clamp(0, 180),
      extraLoudRampSeconds:
          ((json['extraLoudRampSeconds'] as num?)?.toInt() ?? 60).clamp(10, 300),
      snoozeEnabled: json['snoozeEnabled'] as bool? ?? true,
      snoozeDurationMinutes:
          ((json['snoozeDurationMinutes'] as num?)?.toInt() ?? 5).clamp(1, 60),
      snoozeMaxCount:
          ((json['snoozeMaxCount'] as num?)?.toInt() ?? 3).clamp(1, 10),
      maxRingMinutes:
          ((json['maxRingMinutes'] as num?)?.toInt() ?? 10).clamp(1, 60),
      missions: parsedMissions,
      wakeUpCheckEnabled: json['wakeUpCheckEnabled'] as bool? ?? false,
      wakeUpCheckDelayMinutes:
          ((json['wakeUpCheckDelayMinutes'] as num?)?.toInt() ?? 5)
              .clamp(1, 30),
      wakeUpCheckTimeoutSeconds:
          ((json['wakeUpCheckTimeoutSeconds'] as num?)?.toInt() ?? 60)
              .clamp(15, 180),
      skipOnceDateKey: json['skipOnceDateKey'] as String?,
      wallpaperPath: json['wallpaperPath'] as String?,
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? nowMs,
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? nowMs,
    );
  }

  static String formatDateKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  bool isSkippedOn(DateTime dt) =>
      skipOnceDateKey != null && skipOnceDateKey == formatDateKey(dt);

  DateTime nextTriggerDateTime({DateTime? from}) {
    final base = from ?? DateTime.now();
    var candidate = DateTime(base.year, base.month, base.day, hour, minute);
    if (!candidate.isAfter(base)) {
      candidate = DateTime(base.year, base.month, base.day + 1, hour, minute);
    }

    final allowed = weekdays.where((d) => d >= 1 && d <= 7).toSet();
    for (int i = 0; i < 14; i++) {
      final dayOk =
          allowed.isEmpty || allowed.length == 7 || allowed.contains(candidate.weekday);
      if (dayOk && !isSkippedOn(candidate)) {
        return candidate;
      }
      candidate = DateTime(
        candidate.year,
        candidate.month,
        candidate.day + 1,
        hour,
        minute,
      );
    }
    return candidate;
  }

  String formatDaysSummary({
    required bool isAr,
    int startOfWeek = DateTime.monday,
  }) {
    final set = weekdays.where((d) => d >= 1 && d <= 7).toSet();
    if (set.isEmpty) {
      return isAr ? 'مرة واحدة' : 'Once';
    }
    if (set.length == 7) {
      return isAr ? 'كل يوم' : 'Every day';
    }

    const monFri = {1, 2, 3, 4, 5};
    const satSun = {6, 7};
    const sunThu = {7, 1, 2, 3, 4};
    if (set.length == 5 && set.containsAll(monFri)) {
      return isAr ? 'الإثنين–الجمعة' : 'Mon–Fri';
    }
    if (set.length == 5 && set.containsAll(sunThu)) {
      return isAr ? 'الأحد–الخميس' : 'Sun–Thu';
    }
    if (set.length == 2 && set.containsAll(satSun)) {
      return isAr ? 'السبت–الأحد' : 'Sat–Sun';
    }

    final order = orderedWeekdays(startOfWeek);
    final names = isAr
        ? const {
            1: 'إث',
            2: 'ثل',
            3: 'أر',
            4: 'خم',
            5: 'جم',
            6: 'سب',
            7: 'أح',
          }
        : const {
            1: 'Mon',
            2: 'Tue',
            3: 'Wed',
            4: 'Thu',
            5: 'Fri',
            6: 'Sat',
            7: 'Sun',
          };
    final sep = isAr ? '، ' : ', ';
    return order.where(set.contains).map((d) => names[d]!).join(sep);
  }
}

List<int> orderedWeekdays(int startOfWeek) {
  final start = startOfWeek.clamp(1, 7);
  return List<int>.generate(7, (i) => ((start - 1 + i) % 7) + 1);
}

({WakeAlarm alarm, DateTime triggerAt})? findNextEnabledAlarm(
  List<WakeAlarm> alarms, {
  DateTime? now,
}) {
  final ref = now ?? DateTime.now();
  WakeAlarm? bestAlarm;
  DateTime? bestTrigger;
  for (final alarm in alarms) {
    if (!alarm.enabled) continue;
    final t = alarm.nextTriggerDateTime(from: ref);
    if (bestTrigger == null || t.isBefore(bestTrigger)) {
      bestTrigger = t;
      bestAlarm = alarm;
    }
  }
  if (bestAlarm == null || bestTrigger == null) return null;
  return (alarm: bestAlarm, triggerAt: bestTrigger);
}

/// Formats a countdown duration until the next alarm, localized in AR / EN.
String formatAlarmCountdown(Duration delta, {required bool isAr}) {
  final totalMinutes = delta.inMinutes;
  if (totalMinutes < 1) {
    return isAr ? 'أقل من دقيقة' : 'less than a minute';
  }
  final days = totalMinutes ~/ (24 * 60);
  final hours = (totalMinutes % (24 * 60)) ~/ 60;
  final mins = totalMinutes % 60;

  final parts = <String>[];
  if (days > 0) {
    parts.add(isAr ? '$days ي' : '${days}d');
  }
  if (hours > 0) {
    parts.add(isAr ? '$hours س' : '$hours hr');
  }
  if (mins > 0 || parts.isEmpty) {
    parts.add(isAr ? '$mins د' : '$mins min');
  }
  return parts.join(' ');
}

/// Strictly 12-hour AM/PM alarm time formatter (NEVER 24-hour).
String formatAlarmTime(
  int hour,
  int minute, {
  required bool isAr,
}) {
  final mm = minute.toString().padLeft(2, '0');
  final isPm = hour >= 12;
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  final period = isAr ? (isPm ? 'م' : 'ص') : (isPm ? 'PM' : 'AM');
  return '$h12:$mm $period';
}

/// Converts 12-hour `(hour12: 1..12, isPm)` to 24-hour `(0..23)`.
int to24Hour(int hour12, bool isPm) {
  final h = hour12.clamp(1, 12);
  if (isPm) {
    return h == 12 ? 12 : h + 12;
  }
  return h == 12 ? 0 : h;
}

/// Converts 24-hour `(0..23)` to `(hour12: 1..12, isPm)`.
({int hour12, bool isPm}) to12Hour(int hour24) {
  final h = hour24.clamp(0, 23);
  final isPm = h >= 12;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return (hour12: h12, isPm: isPm);
}
