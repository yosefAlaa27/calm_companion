import 'package:flutter/material.dart';

enum ProtectionMode {
  mindfulPause, // ScreenZen style: 5s calm breathing
  strictBlock;  // Stay Focused style: hard lock

  static ProtectionMode fromString(String? val) {
    if (val == 'strictBlock') return ProtectionMode.strictBlock;
    return ProtectionMode.mindfulPause;
  }
}

class AppUsageInfo {
  final String packageName;
  final String appName;
  final IconData icon;
  final int usedMinutesToday;
  final int dailyLimitMinutes; // 0 means no limit
  final bool isFocusLocked;
  final ProtectionMode protectionMode;
  final String category;

  AppUsageInfo({
    required this.packageName,
    required this.appName,
    required this.icon,
    required this.usedMinutesToday,
    this.dailyLimitMinutes = 0,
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
    int? usedMinutesToday,
    int? dailyLimitMinutes,
    bool? isFocusLocked,
    ProtectionMode? protectionMode,
    String? category,
  }) {
    return AppUsageInfo(
      packageName: packageName ?? this.packageName,
      appName: appName ?? this.appName,
      icon: icon ?? this.icon,
      usedMinutesToday: usedMinutesToday ?? this.usedMinutesToday,
      dailyLimitMinutes: dailyLimitMinutes ?? this.dailyLimitMinutes,
      isFocusLocked: isFocusLocked ?? this.isFocusLocked,
      protectionMode: protectionMode ?? this.protectionMode,
      category: category ?? this.category,
    );
  }
}
