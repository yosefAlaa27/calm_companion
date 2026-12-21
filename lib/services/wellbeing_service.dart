import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_limit_rule.dart';
import '../models/app_usage_info.dart';
import 'permission_service.dart';
import 'website_blocker_helper.dart';
import 'wellbeing_buckets.dart';
import 'wellbeing_list_helper.dart';

class WellbeingService {
  static const MethodChannel _channel =
      MethodChannel('com.calmdaily.mizan/wellbeing');
  static const String _keyAppLimits = 'mizan_app_limits_v2';
  static const String _keyFocusLocks = 'mizan_app_focus_locks_v2';
  static const String _keyProtectionModes = 'mizan_app_protection_modes';
  static const String _keyPauseSeconds = 'mizan_app_pause_seconds_v1';
  static const String _keyExcludedPackages = 'mizan_excluded_packages_v1';
  static const String _keyLimitRulesV3 = 'mizan_limit_rules_v3';
  static const String _keyLimitsFilter = 'mizan_limits_filter_v1';
  static const String _keyAppsSortMode = 'mizan_limits_apps_sort_v1';
  static const String _keyWebsitesSortMode = 'mizan_limits_websites_sort_v1';
  static const String _keyStrictBlockSession = 'mizan_strict_block_v1';
  static const String _keyNextGroupNumber = 'mizan_next_group_number_v1';
  static const String _keyGroupPasswords = 'mizan_group_passwords_v1';
  static const String _keyDeletedGroupTombstones = 'mizan_deleted_groups_v1';
  static const String _keyDeletedRuleTombstones = 'mizan_deleted_rules_v1';
  static const String _keyWebsiteDailyUsagePrefix = 'mizan_web_daily_usage_';

  final SharedPreferences _prefs;

  /// In-memory cache of decoded real app icons keyed by packageName so
  /// scrolling through large installed/usage lists stays smooth.
  static final Map<String, Uint8List> _iconCache = {};

  static Uint8List? cachedIconFor(String packageName) =>
      _iconCache[packageName];

  /// Optional hook invoked after local wellbeing mutations so [CloudSyncService]
  /// can push updates to Firestore without blocking the UI.
  VoidCallback? onDataChanged;

  WellbeingService(this._prefs);

  String get _userPrefix => _prefs.getString('active_prefix') ?? 'guest_';
  String _wk(String baseKey) => '$_userPrefix$baseKey';

  Set<String> loadExcludedPackages() {
    final list = _prefs.getStringList(_wk(_keyExcludedPackages));
    return list != null ? list.toSet() : {};
  }

  bool isPackageExcluded(String packageName) =>
      loadExcludedPackages().contains(packageName);

  Future<void> excludePackage(String packageName) async {
    if (isStrictBlockActive() || isInGroup(packageName)) return;
    final set = loadExcludedPackages();
    set.add(packageName);
    await _prefs.setStringList(
      _wk(_keyExcludedPackages),
      set.toList(),
    );
    await saveLimit(packageName, 0);
    await toggleFocusLock(packageName, false);
    await deleteLimitRule(packageName);
    onDataChanged?.call();
  }

  Future<void> restorePackage(String packageName) async {
    final set = loadExcludedPackages();
    set.remove(packageName);
    await _prefs.setStringList(
      _wk(_keyExcludedPackages),
      set.toList(),
    );
    onDataChanged?.call();
  }

  Future<void> migrateGuestToUser(String uid) async {
    final targetPrefix = 'u_${uid}_';
    for (final base in [
      _keyAppLimits,
      _keyFocusLocks,
      _keyProtectionModes,
      _keyPauseSeconds,
      _keyExcludedPackages,
      _keyLimitRulesV3,
      _keyAppsSortMode,
      _keyWebsitesSortMode,
      _keyStrictBlockSession,
      _keyGroupPasswords,
      _keyDeletedGroupTombstones,
      _keyDeletedRuleTombstones,
    ]) {
      final guestKey = 'guest_$base';
      final userKey = '$targetPrefix$base';
      if (!_prefs.containsKey(guestKey)) continue;
      final val = _prefs.get(guestKey);
      if (val is String) {
        await _prefs.setString(userKey, val);
      } else if (val is List<String>) {
        await _prefs.setStringList(userKey, val);
      }
    }
  }

  Map<String, dynamic> exportUserSettings() => {
        'appLimits': _loadSavedLimits(),
        'focusLocks': _loadSavedLocks().toList(),
        'protectionModes': _loadProtectionModes(),
        'pauseSeconds': _loadPauseSeconds(),
        'excludedPackages': loadExcludedPackages().toList(),
        'limitRulesV3': loadLimitRules().map((k, v) => MapEntry(k, v.toJson())),
        'appsSortMode': loadAppsSortMode(),
        'websitesSortMode': loadWebsitesSortMode(),
        'groupPasswords': loadGroupPasswords(),
        'deletedGroupTombstones': loadDeletedGroupTombstones(),
        'deletedRuleTombstones': loadDeletedRuleTombstones(),
        if (loadStrictBlockSession() != null)
          'strictBlockSession': loadStrictBlockSession()!.toJson(),
      };

  /// Imports remote wellbeing settings while respecting local & remote deletion
  /// tombstones so deleted groups/rules can NEVER be resurrected by stale server
  /// snapshots or offline deletions. Returns `true` if local tombstones or newer
  /// offline edits suppressed/replaced stale remote data and need a cloud push.
  Future<bool> importUserSettings(Map<String, dynamic> data) async {
    bool needsCloudPush = false;

    // 1. Merge deletion tombstones (max deletedAtMs wins) BEFORE importing rules.
    final mergedDeletedGroups =
        Map<String, int>.from(loadDeletedGroupTombstones());
    if (data['deletedGroupTombstones'] is Map) {
      final raw = Map<String, dynamic>.from(data['deletedGroupTombstones'] as Map);
      for (final e in raw.entries) {
        final ts = (e.value as num?)?.toInt() ?? 0;
        if (e.key.isNotEmpty && ts > (mergedDeletedGroups[e.key] ?? 0)) {
          mergedDeletedGroups[e.key] = ts;
        }
      }
    }
    await _saveDeletedGroupTombstones(mergedDeletedGroups);

    final mergedDeletedRules =
        Map<String, int>.from(loadDeletedRuleTombstones());
    if (data['deletedRuleTombstones'] is Map) {
      final raw = Map<String, dynamic>.from(data['deletedRuleTombstones'] as Map);
      for (final e in raw.entries) {
        final ts = (e.value as num?)?.toInt() ?? 0;
        final key = normalizeWellbeingTargetKey(e.key);
        if (key.isNotEmpty && ts > (mergedDeletedRules[key] ?? 0)) {
          mergedDeletedRules[key] = ts;
        }
      }
    }
    await _saveDeletedRuleTombstones(mergedDeletedRules);

    if (data['appLimits'] is Map) {
      final rawLimits = Map<String, dynamic>.from(data['appLimits'] as Map);
      rawLimits.removeWhere((k, _) => mergedDeletedRules.containsKey(normalizeWellbeingTargetKey(k)));
      await _prefs.setString(_wk(_keyAppLimits), jsonEncode(rawLimits));
    }
    if (data['focusLocks'] is List) {
      final filteredLocks = (data['focusLocks'] as List<dynamic>)
          .map((e) => e.toString())
          .where((k) => !mergedDeletedRules.containsKey(normalizeWellbeingTargetKey(k)))
          .toList();
      await _prefs.setStringList(_wk(_keyFocusLocks), filteredLocks);
    }
    if (data['protectionModes'] is Map) {
      await _prefs.setString(
        _wk(_keyProtectionModes),
        jsonEncode(data['protectionModes']),
      );
    }
    if (data['pauseSeconds'] is Map) {
      await _prefs.setString(
        _wk(_keyPauseSeconds),
        jsonEncode(data['pauseSeconds']),
      );
    }
    if (data['excludedPackages'] is List) {
      await _prefs.setStringList(
        _wk(_keyExcludedPackages),
        (data['excludedPackages'] as List<dynamic>)
            .map((e) => e.toString())
            .toList(),
      );
    }

    final existingLocalRules = loadLimitRules();
    if (data['limitRulesV3'] is Map) {
      final rawMap = Map<String, dynamic>.from(data['limitRulesV3'] as Map);
      final parsed = <String, AppLimitRule>{};
      for (final entry in rawMap.entries) {
        if (entry.value is! Map) continue;
        final rawRule = AppLimitRule.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
        final canonicalKey = normalizeWellbeingTargetKey(
          rawRule.packageName.isNotEmpty ? rawRule.packageName : entry.key,
        );
        if (canonicalKey.isEmpty) continue;
        final rule = rawRule.packageName == canonicalKey
            ? rawRule
            : rawRule.copyWith(packageName: canonicalKey);

        final gid = rule.groupId?.trim() ?? '';
        final groupDeletedAt = gid.isNotEmpty ? (mergedDeletedGroups[gid] ?? 0) : 0;
        if (groupDeletedAt > 0 && groupDeletedAt >= rule.updatedAtMs) {
          needsCloudPush = true;
          debugPrint(
            '[MizanGroupTrace] importUserSettings: dropped tombstoned group rule '
            'pkg=$canonicalKey groupId=$gid (deletedAt=$groupDeletedAt >= updatedAt=${rule.updatedAtMs})',
          );
          continue;
        }
        final ruleDeletedAt = mergedDeletedRules[canonicalKey] ?? 0;
        if (ruleDeletedAt > 0 && ruleDeletedAt >= rule.updatedAtMs) {
          needsCloudPush = true;
          debugPrint(
            '[MizanGroupTrace] importUserSettings: dropped tombstoned rule '
            'pkg=$canonicalKey (deletedAt=$ruleDeletedAt >= updatedAt=${rule.updatedAtMs})',
          );
          continue;
        }
        parsed[canonicalKey] = rule;
      }

      // Preserve newer offline local rules that are not tombstoned.
      for (final localEntry in existingLocalRules.entries) {
        final k = localEntry.key;
        final localRule = localEntry.value;
        final gid = localRule.groupId?.trim() ?? '';
        final groupDeletedAt = gid.isNotEmpty ? (mergedDeletedGroups[gid] ?? 0) : 0;
        final ruleDeletedAt = mergedDeletedRules[k] ?? 0;
        if ((groupDeletedAt > 0 && groupDeletedAt >= localRule.updatedAtMs) ||
            (ruleDeletedAt > 0 && ruleDeletedAt >= localRule.updatedAtMs)) {
          continue;
        }
        final remoteRule = parsed[k];
        if (remoteRule == null && localRule.updatedAtMs > 0) {
          // Only keep offline-created local rule if not present on remote yet.
          parsed[k] = localRule;
          needsCloudPush = true;
          debugPrint(
            '[MizanGroupTrace] importUserSettings: kept newer local offline rule pkg=$k groupId=$gid',
          );
        } else if (remoteRule != null &&
            localRule.updatedAtMs > remoteRule.updatedAtMs) {
          parsed[k] = localRule;
          needsCloudPush = true;
        }
      }

      await _prefs.setString(
        _wk(_keyLimitRulesV3),
        jsonEncode(parsed.map((k, v) => MapEntry(k, v.toJson()))),
      );
      debugPrint(
        '[MizanGroupTrace] importUserSettings: applied ${parsed.length} live rules (needsCloudPush=$needsCloudPush)',
      );
    }

    if (data['appsSortMode'] is String) {
      await saveAppsSortMode(data['appsSortMode'] as String);
    }
    if (data['websitesSortMode'] is String) {
      await saveWebsitesSortMode(data['websitesSortMode'] as String);
    }
    if (data['groupPasswords'] is Map) {
      final activeGroupIds = loadLimitRules()
          .values
          .map((r) => r.groupId?.trim() ?? '')
          .where((g) => g.isNotEmpty)
          .toSet();
      final rawPwds = Map<String, dynamic>.from(data['groupPasswords'] as Map);
      final cleaned = <String, String>{};
      for (final e in rawPwds.entries) {
        final v = e.value?.toString() ?? '';
        if (e.key.isNotEmpty &&
            v.isNotEmpty &&
            activeGroupIds.contains(e.key) &&
            !mergedDeletedGroups.containsKey(e.key)) {
          cleaned[e.key] = v;
        } else if (e.key.isNotEmpty) {
          needsCloudPush = true;
        }
      }
      await _prefs.setString(_wk(_keyGroupPasswords), jsonEncode(cleaned));
    }
    if (data['strictBlockSession'] is Map) {
      final s = StrictBlockSession.fromJson(
        Map<String, dynamic>.from(data['strictBlockSession'] as Map),
      );
      if (s.isActiveAt(DateTime.now().millisecondsSinceEpoch)) {
        await _prefs.setString(_wk(_keyStrictBlockSession), jsonEncode(s.toJson()));
        await _syncStrictBlockToNative(s);
      }
    }

    final ghostsRemoved = await cleanupGhostGroups();
    if (ghostsRemoved) needsCloudPush = true;
    await syncAllRulesToNative();
    return needsCloudPush;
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

  Future<bool> hasNotificationPermission() async {
    if (!isAndroidNative) return true;
    return PermissionService.instance.isGranted(MizanPermission.notifications);
  }

  Future<bool> hasExactAlarmPermission() async {
    if (!isAndroidNative) return true;
    return PermissionService.instance.isGranted(MizanPermission.exactAlarms);
  }

  Future<bool> hasAccessibilityPermission() async {
    if (!isAndroidNative) return true;
    try {
      return await _channel.invokeMethod<bool>('hasAccessibilityPermission') ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Ensures all saved v3 app/website rules and active Strict Block session are
  /// synced into Android native SharedPreferences so [MizanAccessibilityService]
  /// always enforces the latest rules immediately.
  Future<void> syncAllRulesToNative() async {
    await cleanupGhostGroups();
    await sanitizeGroupedStandaloneConflicts();
    if (!isAndroidNative) return;
    final rules = loadLimitRules();
    // Reconcile native prefs against Flutter's active rules so any previously
    // deleted rule or deleted group is guaranteed to be completely removed.
    try {
      await _channel.invokeMethod('syncActiveRuleKeys', {
        'activeKeys': rules.keys.toList(),
        'legacyLimitKeys': _loadSavedLimits().keys.toList(),
        'legacyLockKeys': _loadSavedLocks().toList(),
      });
    } catch (e) {
      debugPrint('syncActiveRuleKeys error: $e');
    }
    for (final rule in rules.values) {
      try {
        final ruleMap = rule.toJson();
        await _channel.invokeMethod('setAppRule', {
          ...ruleMap,
          'ruleJson': jsonEncode(ruleMap),
          'resetState': false,
        });
      } catch (e) {
        debugPrint('syncAllRulesToNative setAppRule error: $e');
      }
    }
    final strict = loadStrictBlockSession();
    if (strict != null &&
        strict.isActiveAt(DateTime.now().millisecondsSinceEpoch)) {
      await _syncStrictBlockToNative(strict);
    }
  }

  /// Stops all native blocking and wipes all native wellbeing rules/state/Strict Block.
  /// Used on sign-out so the signed-out user's rules stop blocking immediately.
  Future<void> clearAllNativeRules() async {
    debugPrint('[MizanGroupTrace] clearAllNativeRules invoked');
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod('clearAllWellbeingRules');
    } catch (e) {
      debugPrint('clearAllWellbeingRules error: $e');
    }
  }

  // ──────────────────── Deletion Tombstones & Ghost Cleanup ────────────────────

  Map<String, int> loadDeletedGroupTombstones() =>
      _loadSavedIntMap(_wk(_keyDeletedGroupTombstones));

  Future<void> _saveDeletedGroupTombstones(Map<String, int> map) async {
    await _prefs.setString(_wk(_keyDeletedGroupTombstones), jsonEncode(map));
  }

  Map<String, int> loadDeletedRuleTombstones() =>
      _loadSavedIntMap(_wk(_keyDeletedRuleTombstones));

  Future<void> _saveDeletedRuleTombstones(Map<String, int> map) async {
    await _prefs.setString(_wk(_keyDeletedRuleTombstones), jsonEncode(map));
  }

  Future<void> _recordGroupTombstone(String groupId, int deletedAtMs) async {
    if (groupId.isEmpty) return;
    final map = loadDeletedGroupTombstones();
    map[groupId] = deletedAtMs;
    await _saveDeletedGroupTombstones(map);
  }

  Future<void> _recordRuleTombstone(String packageName, int deletedAtMs) async {
    final key = normalizeWellbeingTargetKey(packageName);
    if (key.isEmpty) return;
    final map = loadDeletedRuleTombstones();
    map[key] = deletedAtMs;
    await _saveDeletedRuleTombstones(map);
  }

  Future<void> _clearTombstoneForRule(String packageName, String? groupId) async {
    final key = normalizeWellbeingTargetKey(packageName);
    final ruleMap = loadDeletedRuleTombstones();
    if (ruleMap.remove(key) != null) {
      await _saveDeletedRuleTombstones(ruleMap);
    }
    final gid = groupId?.trim() ?? '';
    if (gid.isNotEmpty) {
      final grpMap = loadDeletedGroupTombstones();
      if (grpMap.remove(gid) != null) {
        await _saveDeletedGroupTombstones(grpMap);
      }
    }
  }

  /// Cleans up leftover ghost groups/rules (tombstoned rules still in local storage,
  /// orphaned group passwords with zero active members, or stale standalone entries).
  Future<bool> cleanupGhostGroups() async {
    final deletedGroups = loadDeletedGroupTombstones();
    final deletedRules = loadDeletedRuleTombstones();
    final rules = loadLimitRules();
    bool changed = false;

    final toRemove = <String>[];
    for (final entry in rules.entries) {
      final rule = entry.value;
      final gid = rule.groupId?.trim() ?? '';
      final grpDel = gid.isNotEmpty ? (deletedGroups[gid] ?? 0) : 0;
      final ruleDel = deletedRules[entry.key] ?? 0;
      if ((grpDel > 0 && grpDel >= rule.updatedAtMs) ||
          (ruleDel > 0 && ruleDel >= rule.updatedAtMs)) {
        toRemove.add(entry.key);
      }
    }
    if (toRemove.isNotEmpty) {
      for (final k in toRemove) {
        rules.remove(k);
        debugPrint('[MizanGroupTrace] cleanupGhostGroups: purged ghost rule $k');
      }
      await _prefs.setString(
        _wk(_keyLimitRulesV3),
        jsonEncode(rules.map((k, v) => MapEntry(k, v.toJson()))),
      );
      changed = true;
    }

    // Remove orphaned group passwords that no longer match any active group.
    final activeGroupIds = rules.values
        .map((r) => r.groupId?.trim() ?? '')
        .where((g) => g.isNotEmpty)
        .toSet();
    final pwds = loadGroupPasswords();
    final orphanPwds =
        pwds.keys.where((gid) => !activeGroupIds.contains(gid)).toList();
    if (orphanPwds.isNotEmpty) {
      for (final gid in orphanPwds) {
        pwds.remove(gid);
        debugPrint('[MizanGroupTrace] cleanupGhostGroups: purged orphan password for $gid');
      }
      await _prefs.setString(_wk(_keyGroupPasswords), jsonEncode(pwds));
      changed = true;
    }

    return changed;
  }

  Future<void> requestAccessibilityPermission() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod('requestAccessibilityPermission');
    } catch (_) {}
  }

  Future<void> openAppInfoSettings() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod('openAppInfoSettings');
    } catch (_) {}
  }

  Map<String, AppLimitRule> loadLimitRules() {
    final raw = _prefs.getString(_wk(_keyLimitRulesV3));
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(
            k,
            AppLimitRule.fromJson(Map<String, dynamic>.from(v as Map)),
          ));
    } catch (_) {
      return {};
    }
  }

  /// Cleans up any stale legacy standalone limits/locks/modes for items that
  /// already belong to a group (e.g. migrated from versions before group isolation).
  Future<bool> sanitizeGroupedStandaloneConflicts() async {
    final rules = loadLimitRules();
    final groupedKeys = extractGroupedItemKeys(rules);
    if (groupedKeys.isEmpty) return false;

    bool changed = false;
    final limits = _loadSavedLimits();
    for (final k in groupedKeys) {
      if (limits.remove(k) != null) changed = true;
    }
    if (changed) {
      await _prefs.setString(_wk(_keyAppLimits), jsonEncode(limits));
    }

    final locks = _loadSavedLocks();
    final locksBefore = locks.length;
    locks.removeAll(groupedKeys);
    if (locks.length != locksBefore) {
      changed = true;
      await _prefs.setStringList(_wk(_keyFocusLocks), locks.toList());
    }

    final modes = _loadProtectionModes();
    bool modesChanged = false;
    for (final k in groupedKeys) {
      if (modes.remove(k) != null) modesChanged = true;
    }
    if (modesChanged) {
      changed = true;
      await _prefs.setString(_wk(_keyProtectionModes), jsonEncode(modes));
    }

    final pauses = _loadPauseSeconds();
    bool pausesChanged = false;
    for (final k in groupedKeys) {
      if (pauses.remove(k) != null) pausesChanged = true;
    }
    if (pausesChanged) {
      changed = true;
      await _prefs.setString(_wk(_keyPauseSeconds), jsonEncode(pauses));
    }

    return changed;
  }

  String _resolveLookupKey(String rawKey, Set<String> groupedKeys) {
    final norm = normalizeWellbeingTargetKey(rawKey);
    if (groupedKeys.contains(norm)) return norm;
    if (!isWebsiteRuleKey(norm)) {
      final dom = extractNormalizedDomain(rawKey);
      if (dom != null) {
        final webKey = websiteRuleKey(dom);
        if (groupedKeys.contains(webKey)) return webKey;
      }
    }
    return norm;
  }

  /// Returns the active groupId if [packageName] belongs to a rule group, else null.
  /// Handles website URL/host variants (`www.`, `m.`, `https://.../`).
  String? groupIdForItem(String packageName) {
    final rules = loadLimitRules();
    final groupedKeys = extractGroupedItemKeys(rules);
    final resolved = _resolveLookupKey(packageName, groupedKeys);
    if (!groupedKeys.contains(resolved)) return null;
    final gid = rules[resolved]?.groupId?.trim();
    return (gid != null && gid.isNotEmpty) ? gid : null;
  }

  /// Returns the active group number if [packageName] belongs to a rule group, else null.
  int? groupNumberForItem(String packageName) {
    final gid = groupIdForItem(packageName);
    if (gid == null) return null;
    final rules = loadLimitRules();
    int num = 0;
    for (final r in rules.values) {
      if (r.groupId == gid && r.groupNumber > num) {
        num = r.groupNumber;
      }
    }
    return num > 0 ? num : 1;
  }

  /// True when [packageName] is isolated inside an active rule group.
  bool isInGroup(String packageName) => groupIdForItem(packageName) != null;

  /// Returns a map of `{packageName: groupNumber}` for any items already belonging
  /// to a different group so the same item cannot be placed in two groups at once.
  Map<String, int> findGroupedConflicts(
    Iterable<String> packageNames, {
    String? ignoreGroupId,
  }) {
    final rules = loadLimitRules();
    final groupedKeys = extractGroupedItemKeys(rules);
    final conflicts = <String, int>{};
    for (final pkg in packageNames) {
      final resolved = _resolveLookupKey(pkg, groupedKeys);
      if (!groupedKeys.contains(resolved)) continue;
      final existing = rules[resolved];
      final gid = existing?.groupId?.trim();
      if (gid == null || gid.isEmpty || gid == ignoreGroupId) continue;
      conflicts[pkg] = groupNumberForItem(resolved) ?? 1;
    }
    return conflicts;
  }

  /// Removes a single app or website from its group, restoring it to the outer list.
  /// Blocked while Strict Block is active. Cleans up the group password if empty.
  Future<void> removeItemFromGroup(String groupId, String packageName) async {
    if (isStrictBlockActive()) return;
    final rules = loadLimitRules();
    final resolved = _resolveLookupKey(packageName, extractGroupedItemKeys(rules));
    final existing = rules[resolved];
    if (existing == null || existing.groupId != groupId) return;
    await deleteLimitRule(resolved);
  }

  Future<void> saveLimitRule(AppLimitRule rule, {String? appName}) async {
    final rules = loadLimitRules();
    final groupedKeys = extractGroupedItemKeys(rules);
    final canonicalPkg = normalizeWellbeingTargetKey(rule.packageName);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final normalizedRule = rule.copyWith(
      packageName: canonicalPkg,
      updatedAtMs: rule.updatedAtMs > 0 ? rule.updatedAtMs : nowMs,
    );
    final existing = rules[normalizedRule.packageName];
    final existingGid = existing?.groupId?.trim();
    final incomingGid = normalizedRule.groupId?.trim();
    // Enforce group isolation at the data layer: an item inside a group cannot be
    // overwritten with a standalone rule or silently duplicated into another group.
    if (existingGid != null &&
        existingGid.isNotEmpty &&
        groupedKeys.contains(normalizedRule.packageName) &&
        incomingGid != existingGid) {
      return;
    }
    rules[normalizedRule.packageName] = normalizedRule;
    await _prefs.setString(
      _wk(_keyLimitRulesV3),
      jsonEncode(rules.map((k, v) => MapEntry(k, v.toJson()))),
    );
    await _clearTombstoneForRule(normalizedRule.packageName, incomingGid);
    debugPrint(
      '[MizanGroupTrace] saveLimitRule: pkg=${normalizedRule.packageName} '
      'groupId=${incomingGid ?? "none"} groupNum=${normalizedRule.groupNumber} method=${normalizedRule.method.name}',
    );
    // Clear any legacy standalone limit/lock entries when saving a group member so
    // the group is the single source of truth for its limits.
    if (incomingGid != null && incomingGid.isNotEmpty) {
      await sanitizeGroupedStandaloneConflicts();
    }
    onDataChanged?.call();

    if (isAndroidNative) {
      try {
        final ruleMap = normalizedRule.toJson();
        await _channel.invokeMethod('setAppRule', {
          ...ruleMap,
          'ruleJson': jsonEncode(ruleMap),
          'appName': ?appName,
        });
      } catch (e) {
        debugPrint('setAppRule error: $e');
      }
    }
  }

  Future<void> deleteLimitRule(String packageName) async {
    if (isStrictBlockActive()) return;
    final rules = loadLimitRules();
    final canonical = normalizeWellbeingTargetKey(packageName);
    final keyToRemove = rules.containsKey(packageName)
        ? packageName
        : (rules.containsKey(canonical) ? canonical : canonical);
    final removed = rules.remove(keyToRemove);
    await _prefs.setString(
      _wk(_keyLimitRulesV3),
      jsonEncode(rules.map((k, v) => MapEntry(k, v.toJson()))),
    );
    // Also remove any legacy standalone entries for this target so deleting a rule
    // never leaves behind a stale Focus Lock / daily limit that keeps blocking.
    final limits = _loadSavedLimits();
    if (limits.remove(keyToRemove) != null || limits.remove(packageName) != null) {
      await _prefs.setString(_wk(_keyAppLimits), jsonEncode(limits));
    }
    final locks = _loadSavedLocks();
    if (locks.remove(keyToRemove) || locks.remove(packageName)) {
      await _prefs.setStringList(_wk(_keyFocusLocks), locks.toList());
    }
    final modes = _loadProtectionModes();
    if (modes.remove(keyToRemove) != null || modes.remove(packageName) != null) {
      await _prefs.setString(_wk(_keyProtectionModes), jsonEncode(modes));
    }
    final pauses = _loadPauseSeconds();
    if (pauses.remove(keyToRemove) != null || pauses.remove(packageName) != null) {
      await _prefs.setString(_wk(_keyPauseSeconds), jsonEncode(pauses));
    }

    final removedGroupId = removed?.groupId;
    final deletedAtMs = DateTime.now().millisecondsSinceEpoch;
    await _recordRuleTombstone(keyToRemove, deletedAtMs);
    if (removedGroupId != null &&
        removedGroupId.isNotEmpty &&
        !rules.values.any((r) => r.groupId == removedGroupId)) {
      await _recordGroupTombstone(removedGroupId, deletedAtMs);
      await removeGroupPassword(removedGroupId);
    }
    debugPrint(
      '[MizanGroupTrace] deleteLimitRule: pkg=$keyToRemove groupId=${removedGroupId ?? "none"} deletedAt=$deletedAtMs',
    );
    onDataChanged?.call();

    if (isAndroidNative) {
      try {
        await _channel.invokeMethod('deleteAppRule', {
          'packageName': keyToRemove,
        });
      } catch (e) {
        debugPrint('deleteAppRule error: $e');
      }
    }
  }

  /// Persists the Wellbeing Limits tab filter chip ('usage' or 'blocked').
  String loadLimitsFilter() {
    final v = _prefs.getString(_wk(_keyLimitsFilter));
    return v == 'blocked' ? 'blocked' : 'usage';
  }

  Future<void> saveLimitsFilter(String filter) async {
    final normalized = filter == 'blocked' ? 'blocked' : 'usage';
    await _prefs.setString(_wk(_keyLimitsFilter), normalized);
  }

  /// Separate persisted sort modes for Apps and Websites (`byUsage`, `blockedFirst`, `byName`).
  String loadAppsSortMode() =>
      LimitsSortMode.fromKey(_prefs.getString(_wk(_keyAppsSortMode))).name;

  Future<void> saveAppsSortMode(String mode) async {
    final normalized = LimitsSortMode.fromKey(mode).name;
    await _prefs.setString(_wk(_keyAppsSortMode), normalized);
    onDataChanged?.call();
  }

  String loadWebsitesSortMode() =>
      LimitsSortMode.fromKey(_prefs.getString(_wk(_keyWebsitesSortMode))).name;

  Future<void> saveWebsitesSortMode(String mode) async {
    final normalized = LimitsSortMode.fromKey(mode).name;
    await _prefs.setString(_wk(_keyWebsitesSortMode), normalized);
    onDataChanged?.call();
  }

  StrictBlockSession? loadStrictBlockSession() {
    final raw = _prefs.getString(_wk(_keyStrictBlockSession));
    if (raw == null || raw.isEmpty) return null;
    try {
      return StrictBlockSession.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  bool isStrictBlockActive({int? nowMs}) {
    final session = loadStrictBlockSession();
    if (session == null) return false;
    return session.isActiveAt(nowMs ?? DateTime.now().millisecondsSinceEpoch);
  }

  bool isTargetLockedByStrictBlock(String targetKey, {int? nowMs}) {
    final session = loadStrictBlockSession();
    if (session == null) return false;
    return session.locksTarget(
      targetKey,
      nowMs ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<StrictBlockSession> activateStrictBlock({
    required int durationMinutes,
    required List<String> targets,
    int? nowMs,
  }) async {
    final clampedMin = durationMinutes.clamp(1, 24 * 60);
    final baseMs = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final cleanTargets = targets.map((t) => t.trim()).where((t) => t.isNotEmpty).toSet().toList();
    final session = StrictBlockSession(
      endTimestampMs: baseMs + clampedMin * 60 * 1000,
      lockedTargets: cleanTargets,
    );
    await _prefs.setString(
      _wk(_keyStrictBlockSession),
      jsonEncode(session.toJson()),
    );
    onDataChanged?.call();
    await _syncStrictBlockToNative(session);
    return session;
  }

  Future<void> _syncStrictBlockToNative(StrictBlockSession session) async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod('setStrictBlock', session.toJson());
    } catch (e) {
      debugPrint('setStrictBlock error: $e');
    }
  }

  /// Allocates a stable sequential group number (1, 2, 3...) for newly created groups.
  Future<int> allocateGroupNumber() async {
    final existingMax = loadLimitRules()
        .values
        .fold<int>(0, (m, r) => r.groupNumber > m ? r.groupNumber : m);
    final storedNext = _prefs.getInt(_wk(_keyNextGroupNumber)) ?? 1;
    final assigned = storedNext > existingMax ? storedNext : existingMax + 1;
    await _prefs.setInt(_wk(_keyNextGroupNumber), assigned + 1);
    return assigned;
  }

  Future<void> pauseLimitRule(
    String packageName, {
    int? pausedUntilMs,
    bool indefinitely = false,
  }) async {
    if (isStrictBlockActive()) return;
    final rules = loadLimitRules();
    final existing = rules[packageName];
    if (existing == null) return;
    final updated = indefinitely
        ? existing.copyWith(enabled: false, pausedUntilMs: 0)
        : existing.copyWith(enabled: true, pausedUntilMs: pausedUntilMs ?? 0);
    await saveLimitRule(updated);
  }

  Future<void> resumeLimitRule(String packageName) async {
    final rules = loadLimitRules();
    final existing = rules[packageName];
    if (existing == null) return;
    await saveLimitRule(existing.copyWith(enabled: true, pausedUntilMs: 0));
  }

  Future<void> pauseGroupRules(
    String groupId, {
    int? pausedUntilMs,
    bool indefinitely = false,
  }) async {
    final rules = loadLimitRules();
    for (final rule in rules.values.where((r) => r.groupId == groupId)) {
      await pauseLimitRule(
        rule.packageName,
        pausedUntilMs: pausedUntilMs,
        indefinitely: indefinitely,
      );
    }
  }

  Future<void> resumeGroupRules(String groupId) async {
    final rules = loadLimitRules();
    for (final rule in rules.values.where((r) => r.groupId == groupId)) {
      await resumeLimitRule(rule.packageName);
    }
  }

  Future<void> deleteGroupRules(String groupId) async {
    if (isStrictBlockActive()) return;
    final deletedAtMs = DateTime.now().millisecondsSinceEpoch;
    await _recordGroupTombstone(groupId, deletedAtMs);
    final rules = loadLimitRules();
    final members = rules.values.where((r) => r.groupId == groupId).toList();
    debugPrint(
      '[MizanGroupTrace] deleteGroupRules: groupId=$groupId members=${members.map((m) => m.packageName).toList()} deletedAt=$deletedAtMs',
    );
    for (final rule in members) {
      await deleteLimitRule(rule.packageName);
    }
    await removeGroupPassword(groupId);
    onDataChanged?.call();
  }

  // ──────────────────── Group Password Protection ────────────────────

  static String _hashGroupPassword(String groupId, String password) {
    // Pure-Dart salted SHA-256 (FIPS 180-4) so group passwords are never stored in plaintext.
    final bytes = utf8.encode('mizan_grp_pwd_v1:$groupId:$password');
    final bitLen = bytes.length * 8;
    final padded = <int>[...bytes, 0x80];
    while ((padded.length % 64) != 56) {
      padded.add(0);
    }
    for (int shift = 56; shift >= 0; shift -= 8) {
      padded.add((bitLen >> shift) & 0xFF);
    }
    const k = <int>[
      0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
      0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
      0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
      0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
      0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
      0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
      0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ];
    int h0 = 0x6a09e667;
    int h1 = 0xbb67ae85;
    int h2 = 0x3c6ef372;
    int h3 = 0xa54ff53a;
    int h4 = 0x510e527f;
    int h5 = 0x9b05688c;
    int h6 = 0x1f83d9ab;
    int h7 = 0x5be0cd19;

    int rotr(int x, int n) => ((x & 0xFFFFFFFF) >> n) | ((x << (32 - n)) & 0xFFFFFFFF);

    final w = List<int>.filled(64, 0);
    for (int offset = 0; offset < padded.length; offset += 64) {
      for (int i = 0; i < 16; i++) {
        final j = offset + i * 4;
        w[i] = ((padded[j] << 24) |
                (padded[j + 1] << 16) |
                (padded[j + 2] << 8) |
                padded[j + 3]) &
            0xFFFFFFFF;
      }
      for (int i = 16; i < 64; i++) {
        final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ ((w[i - 15] & 0xFFFFFFFF) >> 3);
        final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ ((w[i - 2] & 0xFFFFFFFF) >> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xFFFFFFFF;
      }
      int a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (int i = 0; i < 64; i++) {
        final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xFFFFFFFF) & g);
        final temp1 = (h + s1 + ch + k[i] + w[i]) & 0xFFFFFFFF;
        final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xFFFFFFFF;
        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xFFFFFFFF;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xFFFFFFFF;
      }
      h0 = (h0 + a) & 0xFFFFFFFF;
      h1 = (h1 + b) & 0xFFFFFFFF;
      h2 = (h2 + c) & 0xFFFFFFFF;
      h3 = (h3 + d) & 0xFFFFFFFF;
      h4 = (h4 + e) & 0xFFFFFFFF;
      h5 = (h5 + f) & 0xFFFFFFFF;
      h6 = (h6 + g) & 0xFFFFFFFF;
      h7 = (h7 + h) & 0xFFFFFFFF;
    }
    return [h0, h1, h2, h3, h4, h5, h6, h7]
        .map((v) => v.toRadixString(16).padLeft(8, '0'))
        .join();
  }

  Map<String, String> loadGroupPasswords() {
    final raw = _prefs.getString(_wk(_keyGroupPasswords));
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  bool hasGroupPassword(String? groupId) {
    if (groupId == null || groupId.isEmpty) return false;
    final hash = loadGroupPasswords()[groupId];
    return hash != null && hash.isNotEmpty;
  }

  Future<void> setGroupPassword(String groupId, String password) async {
    if (groupId.isEmpty || password.isEmpty) return;
    final map = loadGroupPasswords();
    map[groupId] = _hashGroupPassword(groupId, password);
    await _prefs.setString(_wk(_keyGroupPasswords), jsonEncode(map));
    onDataChanged?.call();
  }

  bool verifyGroupPassword(String groupId, String password) {
    if (groupId.isEmpty || password.isEmpty) return false;
    final stored = loadGroupPasswords()[groupId];
    if (stored == null || stored.isEmpty) return false;
    return stored == _hashGroupPassword(groupId, password);
  }

  Future<void> removeGroupPassword(String groupId) async {
    if (groupId.isEmpty) return;
    final map = loadGroupPasswords();
    if (!map.containsKey(groupId)) return;
    map.remove(groupId);
    await _prefs.setString(_wk(_keyGroupPasswords), jsonEncode(map));
    onDataChanged?.call();
  }

  // ──────────────────── Daily Website Usage Tracking ────────────────────

  static String _todayDateKey([DateTime? now]) {
    final d = now ?? DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  /// Records per-day website usage locally (used in web/non-Android runtimes & tests).
  Future<void> recordWebsiteUsageLocal(
    String rawDomain, {
    int addSeconds = 0,
    int addOpens = 0,
    DateTime? now,
  }) async {
    final domain = extractNormalizedDomain(rawDomain);
    if (domain == null) return;
    final key = _wk('$_keyWebsiteDailyUsagePrefix${_todayDateKey(now)}');
    final Map<String, dynamic> map = () {
      final raw = _prefs.getString(key);
      if (raw == null || raw.isEmpty) return <String, dynamic>{};
      try {
        return Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } catch (_) {
        return <String, dynamic>{};
      }
    }();
    final existing = map[domain] is Map
        ? Map<String, dynamic>.from(map[domain] as Map)
        : <String, dynamic>{};
    final nextSec = ((existing['sec'] as num?)?.toInt() ?? 0) + addSeconds;
    final nextOpens = ((existing['opens'] as num?)?.toInt() ?? 0) + addOpens;
    map[domain] = {
      'sec': nextSec < 0 ? 0 : nextSec,
      'opens': nextOpens < 0 ? 0 : nextOpens,
    };
    await _prefs.setString(key, jsonEncode(map));
  }

  /// Returns only websites used on the current day, ordered by usage seconds descending.
  Future<List<AppUsageInfo>> getWebsiteUsageToday({DateTime? now}) async {
    if (isAndroidNative && now == null) {
      try {
        final List<dynamic>? rawList =
            await _channel.invokeMethod<List<dynamic>>('getWebsiteUsageToday');
        if (rawList != null) {
          final out = <AppUsageInfo>[];
          for (final item in rawList) {
            if (item is! Map) continue;
            final m = Map<String, dynamic>.from(item);
            final domain = (m['domain'] as String? ?? '').trim().toLowerCase();
            if (domain.isEmpty) continue;
            final usedSec = (m['usedSeconds'] as num?)?.toInt() ?? 0;
            final usedMin = (m['usedMinutes'] as num?)?.toInt() ?? (usedSec ~/ 60);
            final opens = (m['launchCount'] as num?)?.toInt() ?? 0;
            if (usedSec <= 0 && opens <= 0) continue;
            out.add(
              AppUsageInfo(
                packageName: websiteRuleKey(domain),
                appName: domain,
                icon: Icons.language_rounded,
                usedMinutesToday: usedMin,
                usedSecondsToday: usedSec,
                launchCount: opens,
              ),
            );
          }
          out.sort((a, b) => b.usedSecondsToday.compareTo(a.usedSecondsToday));
          return out;
        }
      } catch (e) {
        debugPrint('getWebsiteUsageToday error: $e');
      }
    }

    final key = _wk('$_keyWebsiteDailyUsagePrefix${_todayDateKey(now)}');
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final out = <AppUsageInfo>[];
      for (final entry in decoded.entries) {
        if (entry.value is! Map) continue;
        final m = Map<String, dynamic>.from(entry.value as Map);
        final usedSec = (m['sec'] as num?)?.toInt() ?? 0;
        final opens = (m['opens'] as num?)?.toInt() ?? 0;
        if (usedSec <= 0 && opens <= 0) continue;
        out.add(
          AppUsageInfo(
            packageName: websiteRuleKey(entry.key),
            appName: entry.key,
            icon: Icons.language_rounded,
            usedMinutesToday: usedSec ~/ 60,
            usedSecondsToday: usedSec,
            launchCount: opens,
          ),
        );
      }
      out.sort((a, b) => b.usedSecondsToday.compareTo(a.usedSecondsToday));
      return out;
    } catch (_) {
      return [];
    }
  }

  Future<void> toggleLimitRuleEnabled(String packageName, bool enabled) async {
    if (!enabled && isStrictBlockActive()) return;
    final rules = loadLimitRules();
    final existing = rules[packageName];
    if (existing == null) return;
    await saveLimitRule(existing.copyWith(enabled: enabled, pausedUntilMs: 0));
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod('requestIgnoreBatteryOptimizations');
    } catch (e) {
      debugPrint('requestIgnoreBatteryOptimizations error: $e');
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

  Map<String, int> _loadSavedLimits() => _loadSavedIntMap(_wk(_keyAppLimits));
  Map<String, int> _loadPauseSeconds() => _loadSavedIntMap(_wk(_keyPauseSeconds));

  Future<void> saveLimit(
    String packageName,
    int limitMinutes, {
    String? appName,
    bool mindfulPause = false,
    bool allowExtension = true,
  }) async {
    final limits = _loadSavedLimits();
    if (limitMinutes <= 0) {
      limits.remove(packageName);
    } else {
      limits[packageName] = limitMinutes;
    }
    await _prefs.setString(_wk(_keyAppLimits), jsonEncode(limits));
    onDataChanged?.call();

    if (isAndroidNative) {
      try {
        await _channel.invokeMethod('setAppLimit', {
          'packageName': packageName,
          'limitMinutes': limitMinutes,
          'appName': ?appName,
          'mindfulPause': mindfulPause,
          'allowExtension': allowExtension,
        });
      } catch (e) {
        debugPrint('MethodChannel: $e');
      }
    }
  }

  static const String _keyAllowExtensions = 'mizan_app_allow_ext_v1';

  Map<String, bool> _loadAllowExtensions() {
    final raw = _prefs.getString(_wk(_keyAllowExtensions));
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v == true));
    } catch (_) {
      return {};
    }
  }

  bool isExtensionAllowed(String packageName) =>
      _loadAllowExtensions()[packageName] ?? true;

  Future<void> saveAppRule({
    required String packageName,
    required String appName,
    required int limitMinutes,
    required int pauseSeconds,
    required bool focusLocked,
    required ProtectionMode mode,
    required bool allowExtension,
  }) async {
    final extMap = _loadAllowExtensions();
    extMap[packageName] = allowExtension;
    await _prefs.setString(_wk(_keyAllowExtensions), jsonEncode(extMap));

    await savePauseSeconds(packageName, pauseSeconds);
    await saveProtectionMode(packageName, mode);
    final mindfulPause = mode == ProtectionMode.mindfulPause ||
        mode == ProtectionMode.both;
    await saveLimit(
      packageName,
      limitMinutes,
      appName: appName,
      mindfulPause: mindfulPause,
      allowExtension: allowExtension,
    );
    await toggleFocusLock(packageName, focusLocked);

    // Also persist & sync a unified v3 rule so MizanAccessibilityService
    // enforces this rule immediately with full WindowManager overlay support.
    if (limitMinutes > 0 || mindfulPause) {
      final v3Rule = AppLimitRule(
        packageName: packageName,
        method: (mode == ProtectionMode.mindfulPause && limitMinutes == 0)
            ? LimitMethod.mindfulPause
            : LimitMethod.useLimit,
        allowedMinutes: limitMinutes > 0 ? limitMinutes : 30,
        pauseSeconds: pauseSeconds.clamp(1, 120),
      );
      await saveLimitRule(v3Rule, appName: appName);
    }
  }

  Future<void> savePauseSeconds(String packageName, int seconds) async {
    final map = _loadPauseSeconds();
    map[packageName] = seconds.clamp(1, 120);
    await _prefs.setString(_wk(_keyPauseSeconds), jsonEncode(map));
    onDataChanged?.call();
  }

  Set<String> _loadSavedLocks() {
    final list = _prefs.getStringList(_wk(_keyFocusLocks));
    return list != null ? list.toSet() : {};
  }

  Future<void> toggleFocusLock(String packageName, bool locked) async {
    final locks = _loadSavedLocks();
    if (locked) {
      locks.add(packageName);
    } else {
      locks.remove(packageName);
    }
    await _prefs.setStringList(_wk(_keyFocusLocks), locks.toList());
    onDataChanged?.call();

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
    final raw = _prefs.getString(_wk(_keyProtectionModes));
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
    await _prefs.setString(_wk(_keyProtectionModes), jsonEncode(modes));
    onDataChanged?.call();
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

  int preferredFirstWeekday = DateTime.sunday;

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
          'firstWeekday': preferredFirstWeekday,
        });
        if (raw is Map) {
          final rawApps = (raw['apps'] as List<dynamic>?) ?? [];
          final rawChart = (raw['chartPoints'] as List<dynamic>?) ?? [];
          final allApps = rawApps.map((item) {
            final map = Map<String, dynamic>.from(item as Map);
            final pkg = map['packageName'] as String? ?? 'unknown';
            final name = map['appName'] as String? ?? pkg;
            final used = (map['usedMinutes'] as num?)?.toInt() ?? 0;
            final usedSec = (map['usedSeconds'] as num?)?.toInt() ?? (used * 60);
            final launches = (map['launchCount'] as num?)?.toInt() ?? 0;
            final rawIcon = map['iconBytes'];
            Uint8List? iconBytes = _iconCache[pkg];
            if (rawIcon is Uint8List) {
              iconBytes = rawIcon;
              _iconCache[pkg] = rawIcon;
            } else if (rawIcon is List) {
              iconBytes = Uint8List.fromList(rawIcon.cast<int>());
              _iconCache[pkg] = iconBytes;
            }
            return AppUsageInfo(
              packageName: pkg,
              appName: name,
              icon: Icons.apps_rounded,
              iconBytes: iconBytes,
              usedMinutesToday: used,
              usedSecondsToday: usedSec,
              launchCount: launches,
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
    final fallbackLen = range == 'week' ? 7 : 24;
    if (!isAndroidNative) {
      return List<double>.filled(fallbackLen, 0.0);
    }
    try {
      final List<dynamic>? raw = await _channel.invokeMethod<List<dynamic>>(
        'getUsageEvents',
        {
          'range': range,
          'offset': offset,
          'firstWeekday': preferredFirstWeekday,
        },
      );
      if (raw == null) return List<double>.filled(fallbackLen, 0.0);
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
      if (range == 'week') {
        return buildWeeklyDayBuckets(
          events,
          firstWeekday: preferredFirstWeekday,
          excludedPackages: loadExcludedPackages(),
        );
      }
      return buildBuckets(
        events,
        range,
        excludedPackages: loadExcludedPackages(),
      );
    } catch (e) {
      debugPrint('getUsageBuckets error: $e');
      return List<double>.filled(fallbackLen, 0.0);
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
            Uint8List? iconBytes = _iconCache[pkg];
            if (rawIcon is Uint8List) {
              iconBytes = rawIcon;
              _iconCache[pkg] = rawIcon;
            } else if (rawIcon is List) {
              iconBytes = Uint8List.fromList(rawIcon.cast<int>());
              _iconCache[pkg] = iconBytes;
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
