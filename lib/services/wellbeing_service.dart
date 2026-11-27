import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_usage_info.dart';
import 'wellbeing_buckets.dart';

class WellbeingService {
  static const MethodChannel _channel =
      MethodChannel('com.calmdaily.mizan/wellbeing');
  static const String _keyAppLimits = 'mizan_app_limits_v2';
  static const String _keyFocusLocks = 'mizan_app_focus_locks_v2';
  static const String _keyProtectionModes = 'mizan_app_protection_modes';
  static const String _keyPauseSeconds = 'mizan_app_pause_seconds_v1';
  static const String _keyExcludedPackages = 'mizan_excluded_packages_v1';

  final SharedPreferences _prefs;

  WellbeingService(this._prefs);

  String get _userPrefix => _prefs.getString('active_prefix') ?? 'guest_';

  Set<String> loadExcludedPackages() {
    final list = _prefs.getStringList('$_userPrefix$_keyExcludedPackages');
    return list != null ? list.toSet() : {};
  }

  bool isPackageExcluded(String packageName) =>
      loadExcludedPackages().contains(packageName);

  Future<void> excludePackage(String packageName) async {
    final set = loadExcludedPackages();
    set.add(packageName);
    await _prefs.setStringList(
      '$_userPrefix$_keyExcludedPackages',
      set.toList(),
    );
  }

  Future<void> restorePackage(String packageName) async {
    final set = loadExcludedPackages();
    set.remove(packageName);
    await _prefs.setStringList(
      '$_userPrefix$_keyExcludedPackages',
      set.toList(),
    );
  }

  static Future<WellbeingService> init() async {
    final prefs = await SharedPreferences.getInstance();
    return WellbeingService(prefs);
  }

  bool get isAndroidNative =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> hasUsagePermission() async {
    if (!isAndroidNative) return true;
    try {
      return await _channel.invokeMethod<bool>('hasUsagePermission') ?? false;
    } catch (e) {
      debugPrint('hasUsagePermission error: $e');
      return false;
    }
  }

  Future<void> requestUsagePermission() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod('requestUsagePermission');
    } catch (e) {
      debugPrint('requestUsagePermission error: $e');
    }
  }

  Future<bool> hasOverlayPermission() async {
    if (!isAndroidNative) return true;
    try {
      return await _channel.invokeMethod<bool>('hasOverlayPermission') ?? false;
    } catch (e) {
      debugPrint('hasOverlayPermission error: $e');
      return false;
    }
  }

  Future<void> requestOverlayPermission() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod('requestOverlayPermission');
    } catch (e) {
      debugPrint('requestOverlayPermission error: $e');
    }
  }

  Future<bool> hasFullScreenIntentPermission() async {
    if (!isAndroidNative) return true;
    try {
      return await _channel.invokeMethod<bool>('hasFullScreenIntentPermission') ?? true;
    } catch (e) {
      debugPrint('hasFullScreenIntentPermission error: $e');
      return true;
    }
  }

  Future<void> requestFullScreenIntentPermission() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod('requestFullScreenIntentPermission');
    } catch (e) {
      debugPrint('requestFullScreenIntentPermission error: $e');
    }
  }

  Future<bool> isIgnoringBatteryOptimizations() async {
    if (!isAndroidNative) return true;
    try {
      return await _channel.invokeMethod<bool>('isIgnoringBatteryOptimizations') ?? true;
    } catch (e) {
      debugPrint('isIgnoringBatteryOptimizations error: $e');
      return true;
    }
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod('requestIgnoreBatteryOptimizations');
    } catch (e) {
      debugPrint('requestIgnoreBatteryOptimizations error: $e');
    }
  }

  Future<void> triggerShieldOverlay(
    String packageName,
    String appName,
    ProtectionMode mode,
  ) async {
    if (!isAndroidNative || isPackageExcluded(packageName)) return;
    try {
      await _channel.invokeMethod('triggerShieldOverlay', {
        'packageName': packageName,
        'appName': appName,
        'mode': mode.name,
      });
    } catch (e) {
      debugPrint('triggerShieldOverlay error: $e');
    }
  }

  Map<String, int> _loadSavedIntMap(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, (v as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  Map<String, int> _loadSavedLimits() => _loadSavedIntMap(_keyAppLimits);
  Map<String, int> _loadPauseSeconds() => _loadSavedIntMap(_keyPauseSeconds);

  Future<void> saveLimit(String packageName, int limitMinutes) async {
    final limits = _loadSavedLimits();
    if (limitMinutes <= 0) {
      limits.remove(packageName);
    } else {
      limits[packageName] = limitMinutes;
    }
    await _prefs.setString(_keyAppLimits, jsonEncode(limits));

    if (isAndroidNative) {
      try {
        await _channel.invokeMethod('setAppLimit', {
          'packageName': packageName,
          'limitMinutes': limitMinutes,
        });
      } catch (e) {
        debugPrint('MethodChannel: $e');
      }
    }
  }

  Future<void> savePauseSeconds(String packageName, int seconds) async {
    final map = _loadPauseSeconds();
    map[packageName] = seconds.clamp(1, 120);
    await _prefs.setString(_keyPauseSeconds, jsonEncode(map));
  }

  Set<String> _loadSavedLocks() {
    final list = _prefs.getStringList(_keyFocusLocks);
    return list != null ? list.toSet() : {};
  }

  Future<void> toggleFocusLock(String packageName, bool locked) async {
    final locks = _loadSavedLocks();
    if (locked) {
      locks.add(packageName);
    } else {
      locks.remove(packageName);
    }
    await _prefs.setStringList(_keyFocusLocks, locks.toList());

    if (isAndroidNative) {
      try {
        await _channel.invokeMethod('setFocusLock', {
          'packageName': packageName,
          'locked': locked,
        });
      } catch (e) {
        debugPrint('MethodChannel: $e');
      }
    }
  }

  Map<String, String> _loadProtectionModes() {
    final raw = _prefs.getString(_keyProtectionModes);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveProtectionMode(String packageName, ProtectionMode mode) async {
    final modes = _loadProtectionModes();
    modes[packageName] = mode.name;
    await _prefs.setString(_keyProtectionModes, jsonEncode(modes));
  }

  List<AppUsageInfo> _webFallbackApps() {
    final savedLimits = _loadSavedLimits();
    final savedLocks = _loadSavedLocks();
    final savedModes = _loadProtectionModes();
    final savedPauses = _loadPauseSeconds();

    return [
      AppUsageInfo(
        packageName: 'com.twitter.android',
        appName: 'Twitter (X)',
        icon: Icons.tag_rounded,
        usedMinutesToday: 177,
        dailyLimitMinutes: savedLimits['com.twitter.android'] ?? 120,
        pauseSeconds: savedPauses['com.twitter.android'] ?? 5,
        isFocusLocked: savedLocks.contains('com.twitter.android'),
        protectionMode: ProtectionMode.fromString(savedModes['com.twitter.android']),
      ),
      AppUsageInfo(
        packageName: 'com.google.android.youtube',
        appName: 'YouTube',
        icon: Icons.smart_display_rounded,
        usedMinutesToday: 114,
        dailyLimitMinutes: savedLimits['com.google.android.youtube'] ?? 90,
        pauseSeconds: savedPauses['com.google.android.youtube'] ?? 5,
        isFocusLocked: savedLocks.contains('com.google.android.youtube'),
        protectionMode: ProtectionMode.fromString(savedModes['com.google.android.youtube']),
      ),
      AppUsageInfo(
        packageName: 'com.instagram.android',
        appName: 'Instagram',
        icon: Icons.camera_alt_outlined,
        usedMinutesToday: 58,
        dailyLimitMinutes: savedLimits['com.instagram.android'] ?? 45,
        pauseSeconds: savedPauses['com.instagram.android'] ?? 5,
        isFocusLocked: savedLocks.contains('com.instagram.android'),
        protectionMode: ProtectionMode.fromString(savedModes['com.instagram.android']),
      ),
      AppUsageInfo(
        packageName: 'com.whatsapp',
        appName: 'WhatsApp',
        icon: Icons.chat_bubble_outline_rounded,
        usedMinutesToday: 38,
        dailyLimitMinutes: savedLimits['com.whatsapp'] ?? 0,
        pauseSeconds: savedPauses['com.whatsapp'] ?? 5,
        isFocusLocked: savedLocks.contains('com.whatsapp'),
        protectionMode: ProtectionMode.fromString(savedModes['com.whatsapp']),
      ),
      AppUsageInfo(
        packageName: 'com.google.android.gm',
        appName: 'Gmail',
        icon: Icons.mail_outline_rounded,
        usedMinutesToday: 18,
        dailyLimitMinutes: savedLimits['com.google.android.gm'] ?? 0,
        pauseSeconds: savedPauses['com.google.android.gm'] ?? 5,
        isFocusLocked: savedLocks.contains('com.google.android.gm'),
        protectionMode: ProtectionMode.fromString(savedModes['com.google.android.gm']),
      ),
    ];
  }

  Future<UsageRangeResult> getUsageForRange(String range, int offset) async {
    final savedLimits = _loadSavedLimits();
    final savedLocks = _loadSavedLocks();
    final savedModes = _loadProtectionModes();
    final savedPauses = _loadPauseSeconds();
    final excluded = loadExcludedPackages();

    if (isAndroidNative) {
      try {
        final dynamic raw = await _channel.invokeMethod('getUsageStats', {
          'range': range,
          'offset': offset,
        });
        if (raw is Map) {
          final rawApps = (raw['apps'] as List<dynamic>?) ?? [];
          final rawChart = (raw['chartPoints'] as List<dynamic>?) ?? [];
          final allApps = rawApps.map((item) {
            final map = Map<String, dynamic>.from(item as Map);
            final pkg = map['packageName'] as String? ?? 'unknown';
            final name = map['appName'] as String? ?? pkg;
            final used = (map['usedMinutes'] as num?)?.toInt() ?? 0;
            final rawIcon = map['iconBytes'];
            Uint8List? iconBytes;
            if (rawIcon is Uint8List) {
              iconBytes = rawIcon;
            } else if (rawIcon is List) {
              iconBytes = Uint8List.fromList(rawIcon.cast<int>());
            }
            return AppUsageInfo(
              packageName: pkg,
              appName: name,
              icon: Icons.apps_rounded,
              iconBytes: iconBytes,
              usedMinutesToday: used,
              dailyLimitMinutes: savedLimits[pkg] ?? 0,
              pauseSeconds: savedPauses[pkg] ?? 5,
              isFocusLocked: savedLocks.contains(pkg),
              protectionMode: ProtectionMode.fromString(savedModes[pkg]),
            );
          }).toList()
            ..sort((a, b) => b.usedMinutesToday.compareTo(a.usedMinutesToday));

          final countedApps =
              allApps.where((a) => !excluded.contains(a.packageName)).toList();
          final excludedApps =
              allApps.where((a) => excluded.contains(a.packageName)).toList();
          final chartPoints = rawChart.map((e) => (e as num).toInt()).toList();
          return UsageRangeResult(
            apps: countedApps,
            excludedApps: excludedApps,
            chartPoints: chartPoints,
          );
        }
      } catch (e) {
        debugPrint('Wellbeing getUsageForRange fallback: $e');
      }
    }

    // Web / non-Android: return empty when not Android native (no fake production data)
    return const UsageRangeResult(apps: [], excludedApps: [], chartPoints: []);
  }

  Future<List<double>> getUsageBuckets(String range, int offset) async {
    if (!isAndroidNative) {
      return List<double>.filled(48, 0.0);
    }
    try {
      final List<dynamic>? raw = await _channel.invokeMethod<List<dynamic>>(
        'getUsageEvents',
        {'range': range, 'offset': offset},
      );
      if (raw == null) return List<double>.filled(48, 0.0);
      final events = raw.map((item) {
        final m = Map<String, dynamic>.from(item as Map);
        return UsageEventRecord(
          packageName: m['packageName'] as String? ?? '',
          timestamp: DateTime.fromMillisecondsSinceEpoch(
            (m['timestampMs'] as num?)?.toInt() ?? 0,
          ),
          isResumed: m['isResumed'] as bool? ?? false,
        );
      }).toList();
      return buildBuckets(
        events,
        range,
        excludedPackages: loadExcludedPackages(),
      );
    } catch (e) {
      debugPrint('getUsageBuckets error: $e');
      return List<double>.filled(48, 0.0);
    }
  }

  Future<List<AppUsageInfo>> getInstalledApps() async {
    final savedLimits = _loadSavedLimits();
    final savedLocks = _loadSavedLocks();
    final savedModes = _loadProtectionModes();
    final savedPauses = _loadPauseSeconds();
    final excluded = loadExcludedPackages();

    if (isAndroidNative) {
      try {
        final List<dynamic>? rawList =
            await _channel.invokeMethod<List<dynamic>>('getInstalledApps');
        if (rawList != null) {
          return rawList.map((item) {
            final map = Map<String, dynamic>.from(item as Map);
            final pkg = map['packageName'] as String? ?? 'unknown';
            final name = map['appName'] as String? ?? pkg;
            final rawIcon = map['iconBytes'];
            Uint8List? iconBytes;
            if (rawIcon is Uint8List) {
              iconBytes = rawIcon;
            } else if (rawIcon is List) {
              iconBytes = Uint8List.fromList(rawIcon.cast<int>());
            }
            return AppUsageInfo(
              packageName: pkg,
              appName: name,
              icon: Icons.apps_rounded,
              iconBytes: iconBytes,
              usedMinutesToday: 0,
              dailyLimitMinutes: savedLimits[pkg] ?? 0,
              pauseSeconds: savedPauses[pkg] ?? 5,
              isFocusLocked: savedLocks.contains(pkg),
              protectionMode: ProtectionMode.fromString(savedModes[pkg]),
            );
          }).where((a) => !excluded.contains(a.packageName)).toList();
        }
      } catch (e) {
        debugPrint('getInstalledApps error: $e');
      }
    }

    return _webFallbackApps()
        .where((a) => !excluded.contains(a.packageName))
        .toList();
  }
}
