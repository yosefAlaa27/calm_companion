import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_usage_info.dart';

class WellbeingService {
  static const MethodChannel _channel =
      MethodChannel('com.calmdaily.mizan/wellbeing');
  static const String _keyAppLimits = 'mizan_app_limits_v2';
  static const String _keyFocusLocks = 'mizan_app_focus_locks_v2';
  static const String _keyProtectionModes = 'mizan_app_protection_modes';

  final SharedPreferences _prefs;

  WellbeingService(this._prefs);

  static Future<WellbeingService> init() async {
    final prefs = await SharedPreferences.getInstance();
    return WellbeingService(prefs);
  }

  bool get isAndroidNative => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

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

  Future<void> triggerShieldOverlay(
    String packageName,
    String appName,
    ProtectionMode mode,
  ) async {
    if (!isAndroidNative) return;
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

  Map<String, int> _loadSavedLimits() {
    final raw = _prefs.getString(_keyAppLimits);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v as int));
    } catch (_) {
      return {};
    }
  }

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

  Future<List<AppUsageInfo>> getAppsUsage() async {
    final savedLimits = _loadSavedLimits();
    final savedLocks = _loadSavedLocks();
    final savedModes = _loadProtectionModes();

    final defaultList = [
      AppUsageInfo(
        packageName: 'com.twitter.android',
        appName: 'Twitter (X)',
        icon: Icons.tag_rounded,
        usedMinutesToday: 177, // 2h 57m matching screenshot
        dailyLimitMinutes: savedLimits['com.twitter.android'] ?? 120,
        isFocusLocked: savedLocks.contains('com.twitter.android'),
        protectionMode: ProtectionMode.fromString(savedModes['com.twitter.android']),
        category: 'Social Media',
      ),
      AppUsageInfo(
        packageName: 'com.google.android.youtube',
        appName: 'YouTube',
        icon: Icons.smart_display_rounded,
        usedMinutesToday: 114, // 1h 54m
        dailyLimitMinutes: savedLimits['com.google.android.youtube'] ?? 90,
        isFocusLocked: savedLocks.contains('com.google.android.youtube'),
        protectionMode: ProtectionMode.fromString(savedModes['com.google.android.youtube']),
        category: 'Entertainment',
      ),
      AppUsageInfo(
        packageName: 'com.instagram.android',
        appName: 'Instagram',
        icon: Icons.camera_alt_outlined,
        usedMinutesToday: 58,
        dailyLimitMinutes: savedLimits['com.instagram.android'] ?? 45,
        isFocusLocked: savedLocks.contains('com.instagram.android'),
        protectionMode: ProtectionMode.fromString(savedModes['com.instagram.android']),
        category: 'Social Media',
      ),
      AppUsageInfo(
        packageName: 'com.whatsapp',
        appName: 'WhatsApp',
        icon: Icons.chat_bubble_outline_rounded,
        usedMinutesToday: 38,
        dailyLimitMinutes: savedLimits['com.whatsapp'] ?? 0,
        isFocusLocked: savedLocks.contains('com.whatsapp'),
        protectionMode: ProtectionMode.fromString(savedModes['com.whatsapp']),
        category: 'Communication',
      ),
      AppUsageInfo(
        packageName: 'com.google.android.gm',
        appName: 'Gmail',
        icon: Icons.mail_outline_rounded,
        usedMinutesToday: 18,
        dailyLimitMinutes: savedLimits['com.google.android.gm'] ?? 0,
        isFocusLocked: savedLocks.contains('com.google.android.gm'),
        protectionMode: ProtectionMode.fromString(savedModes['com.google.android.gm']),
        category: 'Productivity',
      ),
    ];

    if (isAndroidNative) {
      try {
        final List<dynamic>? nativeStats =
            await _channel.invokeMethod<List<dynamic>>('getUsageStats');
        if (nativeStats != null && nativeStats.isNotEmpty) {
          return nativeStats.map((item) {
            final map = Map<String, dynamic>.from(item as Map);
            final pkg = map['packageName'] as String? ?? 'unknown';
            final name = map['appName'] as String? ?? pkg;
            final used = map['usedMinutes'] as int? ?? 0;
            return AppUsageInfo(
              packageName: pkg,
              appName: name,
              icon: Icons.apps_rounded,
              usedMinutesToday: used,
              dailyLimitMinutes: savedLimits[pkg] ?? 0,
              isFocusLocked: savedLocks.contains(pkg),
              protectionMode: ProtectionMode.fromString(savedModes[pkg]),
              category: 'Installed App',
            );
          }).toList();
        }
      } catch (e) {
        debugPrint('Wellbeing native fallback: $e');
      }
    }

    return defaultList;
  }
}
