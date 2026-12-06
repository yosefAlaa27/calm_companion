import 'dart:typed_data';
import 'package:flutter/material.dart';

enum ProtectionMode {
  mindfulPause, // Wait N seconds every time app is opened
  strictBlock,  // Block once daily limit is reached
  both;         // Mindful Pause before limit, Strict Lock after limit

  static ProtectionMode fromString(String? val) {
    if (val == 'strictBlock') return ProtectionMode.strictBlock;
    if (val == 'both') return ProtectionMode.both;
    return ProtectionMode.mindfulPause;
  }
}

class AppUsageInfo {
  final String packageName;
  final String appName;
  final IconData icon;
  final Uint8List? iconBytes;
  final int usedMinutesToday;
  final int usedSecondsToday;
  final int launchCount;
  final int dailyLimitMinutes; // 0 means no limit
  final int pauseSeconds;      // Configurable N seconds for Mindful Pause
  final bool isFocusLocked;
  final ProtectionMode protectionMode;
  final String category;

  AppUsageInfo({
    required this.packageName,
    required this.appName,
    required this.icon,
    this.iconBytes,
    required this.usedMinutesToday,
    this.usedSecondsToday = 0,
    this.launchCount = 0,
    this.dailyLimitMinutes = 0,
    this.pauseSeconds = 5,
    this.isFocusLocked = false,
    this.protectionMode = ProtectionMode.mindfulPause,
    this.category = 'General',
  });

  bool get hasLimit => dailyLimitMinutes > 0;

  bool get isLimitExceeded =>
      hasLimit && usedMinutesToday >= dailyLimitMinutes;

  double get usagePercentage {
    if (!hasLimit) return 0.0;
    return (usedMinutesToday / dailyLimitMinutes).clamp(0.0, 1.0);
  }

  AppUsageInfo copyWith({
    String? packageName,
    String? appName,
    IconData? icon,
    Uint8List? iconBytes,
    int? usedMinutesToday,
    int? usedSecondsToday,
    int? launchCount,
    int? dailyLimitMinutes,
    int? pauseSeconds,
    bool? isFocusLocked,
    ProtectionMode? protectionMode,
    String? category,
  }) {
    return AppUsageInfo(
      packageName: packageName ?? this.packageName,
      appName: appName ?? this.appName,
      icon: icon ?? this.icon,
      iconBytes: iconBytes ?? this.iconBytes,
      usedMinutesToday: usedMinutesToday ?? this.usedMinutesToday,
      usedSecondsToday: usedSecondsToday ?? this.usedSecondsToday,
      launchCount: launchCount ?? this.launchCount,
      dailyLimitMinutes: dailyLimitMinutes ?? this.dailyLimitMinutes,
      pauseSeconds: pauseSeconds ?? this.pauseSeconds,
      isFocusLocked: isFocusLocked ?? this.isFocusLocked,
      protectionMode: protectionMode ?? this.protectionMode,
      category: category ?? this.category,
    );
  }
}

class UsageRangeResult {
  final List<AppUsageInfo> apps;
  final List<AppUsageInfo> excludedApps;
  final List<int> chartPoints;

  const UsageRangeResult({
    required this.apps,
    this.excludedApps = const [],
    required this.chartPoints,
  });
}
