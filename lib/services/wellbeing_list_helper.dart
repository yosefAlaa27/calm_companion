import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/app_limit_rule.dart';
import '../models/app_usage_info.dart';
import 'website_blocker_helper.dart';

/// Represents a multi-item (apps or websites) group sharing one rule in the Limits list.
class WellbeingRuleGroup {
  final String groupId;
  final int groupNumber;
  final AppLimitRule representativeRule;
  final List<AppUsageInfo> apps;

  const WellbeingRuleGroup({
    required this.groupId,
    required this.groupNumber,
    required this.representativeRule,
    required this.apps,
  });

  bool get isWebsiteGroup =>
      apps.isNotEmpty && apps.every((a) => isWebsiteRuleKey(a.packageName));
}

/// Builds the daily website list for the Websites tab:
/// - Includes every website actually used today (`usedSecondsToday > 0 || launchCount > 0`)
/// - Includes every website that has a saved limit rule (merged with today's usage stats)
/// - Never includes unused, unruled websites from previous days or hardcoded presets.
List<AppUsageInfo> buildTodayWebsiteItems({
  required List<AppUsageInfo> todayWebsiteUsage,
  required Map<String, AppLimitRule> websiteRules,
}) {
  final byKey = <String, AppUsageInfo>{};
  for (final item in todayWebsiteUsage) {
    if (item.usedSecondsToday <= 0 && item.launchCount <= 0) continue;
    final key = isWebsiteRuleKey(item.packageName)
        ? item.packageName
        : websiteRuleKey(item.appName);
    byKey[key] = AppUsageInfo(
      packageName: key,
      appName: websiteDomainFromKey(key),
      icon: Icons.language_rounded,
      usedMinutesToday: item.usedMinutesToday,
      usedSecondsToday: item.usedSecondsToday,
      launchCount: item.launchCount,
    );
  }
  for (final rule in websiteRules.values) {
    if (!isWebsiteRuleKey(rule.packageName)) continue;
    byKey.putIfAbsent(
      rule.packageName,
      () => AppUsageInfo(
        packageName: rule.packageName,
        appName: websiteDomainFromKey(rule.packageName),
        icon: Icons.language_rounded,
        usedMinutesToday: 0,
        usedSecondsToday: 0,
        launchCount: 0,
      ),
    );
  }
  return byKey.values.toList();
}

/// Sorts installed apps by today's usage (highest to lowest), tie-breaking by
/// seconds, launch count, and alphabetical app name.
List<AppUsageInfo> sortAppsByUsage(
  List<AppUsageInfo> apps,
  Map<String, AppUsageInfo> usageByPkg,
) {
  final list = List<AppUsageInfo>.from(apps);
  list.sort((a, b) {
    final ua = usageByPkg[a.packageName];
    final ub = usageByPkg[b.packageName];
    final secA = ua?.usedSecondsToday ?? (a.usedMinutesToday * 60);
    final secB = ub?.usedSecondsToday ?? (b.usedMinutesToday * 60);
    if (secB != secA) return secB.compareTo(secA);
    final minA = ua?.usedMinutesToday ?? a.usedMinutesToday;
    final minB = ub?.usedMinutesToday ?? b.usedMinutesToday;
    if (minB != minA) return minB.compareTo(minA);
    final launchA = ua?.launchCount ?? a.launchCount;
    final launchB = ub?.launchCount ?? b.launchCount;
    if (launchB != launchA) return launchB.compareTo(launchA);
    return a.appName.toLowerCase().compareTo(b.appName.toLowerCase());
  });
  return list;
}

/// Returns the set of item keys (`packageName` or `web:<domain>`) that currently
/// belong to any active rule group. These items are managed exclusively inside
/// their group and must be hidden from the outer Apps/Websites lists.
Set<String> extractGroupedItemKeys(Map<String, AppLimitRule> rules) {
  final Map<String, List<AppLimitRule>> byGroupId = {};
  for (final rule in rules.values) {
    final gid = rule.groupId?.trim();
    if (gid != null && gid.isNotEmpty) {
      byGroupId.putIfAbsent(gid, () => []).add(rule);
    }
  }
  final groupedKeys = <String>{};
  for (final groupRules in byGroupId.values) {
    final isGroup = groupRules.length > 1 ||
        groupRules.first.sharedGroupCounter ||
        groupRules.first.groupNumber > 0;
    if (!isGroup) continue;
    for (final r in groupRules) {
      groupedKeys.add(r.packageName);
    }
  }
  return groupedKeys;
}

/// Filters [items] to exclude every item that belongs to any group in [rules].
List<AppUsageInfo> filterUngroupedItems(
  List<AppUsageInfo> items,
  Map<String, AppLimitRule> rules,
) {
  final groupedKeys = extractGroupedItemKeys(rules);
  if (groupedKeys.isEmpty) return List<AppUsageInfo>.from(items);
  return items
      .where((item) => !groupedKeys.contains(item.packageName))
      .toList();
}

/// Splits configured apps into:
/// - `groups`: multi-app groups sorted by stable [groupNumber] ascending
/// - `individualApps`: individually blocked apps (not in a multi-app group), sorted by usage
({List<WellbeingRuleGroup> groups, List<AppUsageInfo> individualApps})
    partitionBlockedItems({
  required List<AppUsageInfo> installedApps,
  required Map<String, AppLimitRule> rules,
  required Map<String, AppUsageInfo> usageByPkg,
  String searchQuery = '',
}) {
  final q = searchQuery.trim().toLowerCase();
  final appByPkg = {for (final a in installedApps) a.packageName: a};

  final Map<String, List<AppLimitRule>> byGroupId = {};
  final List<AppUsageInfo> singles = [];

  for (final rule in rules.values) {
    final gid = rule.groupId?.trim();
    if (gid != null && gid.isNotEmpty) {
      byGroupId.putIfAbsent(gid, () => []).add(rule);
    } else {
      final app = appByPkg[rule.packageName];
      if (app != null) singles.add(app);
    }
  }

  // Assign stable fallback group numbers (in creation/ID order) if legacy rules have groupNumber == 0
  final sortedGroupIds = byGroupId.keys.toList()
    ..sort((a, b) {
      final na = byGroupId[a]!
          .map((r) => r.groupNumber)
          .fold<int>(0, (m, v) => v > m ? v : m);
      final nb = byGroupId[b]!
          .map((r) => r.groupNumber)
          .fold<int>(0, (m, v) => v > m ? v : m);
      if (na > 0 && nb > 0 && na != nb) return na.compareTo(nb);
      if (na > 0 && nb == 0) return -1;
      if (nb > 0 && na == 0) return 1;
      return a.compareTo(b);
    });

  int nextFallbackNumber = 1;
  final usedNumbers = <int>{};
  for (final gid in sortedGroupIds) {
    for (final r in byGroupId[gid]!) {
      if (r.groupNumber > 0) usedNumbers.add(r.groupNumber);
    }
  }

  final List<WellbeingRuleGroup> groups = [];
  for (final gid in sortedGroupIds) {
    final groupRules = byGroupId[gid]!;
    final memberApps = <AppUsageInfo>[];
    for (final r in groupRules) {
      final app = appByPkg[r.packageName];
      if (app != null) memberApps.add(app);
    }
    if (memberApps.isEmpty) continue;
    if (memberApps.length == 1 &&
        !groupRules.first.sharedGroupCounter &&
        groupRules.first.groupNumber <= 0) {
      singles.add(memberApps.first);
      continue;
    }

    int assignedNum = groupRules
        .map((r) => r.groupNumber)
        .fold<int>(0, (m, v) => v > m ? v : m);
    if (assignedNum <= 0) {
      while (usedNumbers.contains(nextFallbackNumber)) {
        nextFallbackNumber++;
      }
      assignedNum = nextFallbackNumber;
      usedNumbers.add(assignedNum);
    }

    final sortedMembers = sortAppsByUsage(memberApps, usageByPkg);
    final matchesQuery = q.isEmpty ||
        'group $assignedNum'.contains(q) ||
        'المجموعة $assignedNum'.contains(q) ||
        sortedMembers.any(
          (a) =>
              a.appName.toLowerCase().contains(q) ||
              a.packageName.toLowerCase().contains(q),
        );
    if (!matchesQuery) continue;

    groups.add(
      WellbeingRuleGroup(
        groupId: gid,
        groupNumber: assignedNum,
        representativeRule: groupRules.first,
        apps: sortedMembers,
      ),
    );
  }

  groups.sort((a, b) => a.groupNumber.compareTo(b.groupNumber));

  final filteredSingles = sortAppsByUsage(singles, usageByPkg).where((app) {
    if (q.isEmpty) return true;
    return app.appName.toLowerCase().contains(q) ||
        app.packageName.toLowerCase().contains(q);
  }).toList();

  return (groups: groups, individualApps: filteredSingles);
}

/// Formats a duration in minutes as localized compact text (e.g. "1h 30m" / "1 س 30 د").
String formatCompactDurationMinutes(int totalMinutes, {required bool isAr}) {
  final mins = totalMinutes.clamp(0, 100000);
  final h = mins ~/ 60;
  final m = mins % 60;
  if (isAr) {
    if (h > 0 && m > 0) return '$h س $m د';
    if (h > 0) return '$h س';
    return '$m د';
  }
  if (h > 0 && m > 0) return '${h}h ${m}m';
  if (h > 0) return '${h}h';
  return '${m}m';
}

/// Formats the paused status label for a rule, or null if not paused.
String? formatRulePauseStatus(
  AppLimitRule rule,
  AppLocalizations l10n,
  int nowMs,
) {
  if (rule.isPausedIndefinitely) {
    return l10n.translate('wellbeing_paused_indefinite');
  }
  if (rule.isTimedPausedAt(nowMs)) {
    final remMin = ((rule.remainingPauseMs(nowMs)) / 60000).ceil().clamp(1, 100000);
    final isAr = l10n.locale.languageCode == 'ar';
    return l10n.translate(
      'wellbeing_paused_remaining',
      params: {'time': formatCompactDurationMinutes(remMin, isAr: isAr)},
    );
  }
  return null;
}
