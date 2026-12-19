import '../models/app_limit_rule.dart';
import '../models/app_usage_info.dart';

const String kWebsiteKeyPrefix = 'web:';

const List<String> kDefaultTrackedBrowsers = [
  'com.android.chrome',
  'com.brave.browser',
  'com.microsoft.emmx',
  'org.mozilla.firefox',
  'com.sec.android.app.sbrowser',
  'com.opera.browser',
  'com.duckduckgo.mobile.android',
  'com.vivaldi.browser',
  'com.kiwibrowser.browser',
];

bool isWebsiteRuleKey(String packageName) =>
    packageName.startsWith(kWebsiteKeyPrefix);

String websiteRuleKey(String domain) => '$kWebsiteKeyPrefix$domain';

String websiteDomainFromKey(String key) => isWebsiteRuleKey(key)
    ? key.substring(kWebsiteKeyPrefix.length)
    : key;

/// Normalizes a website target key or URL variant (e.g. `www.example.com`,
/// `m.example.com`, `https://example.com/`, `web:www.example.com`) into its
/// canonical `web:<domain>` key. Non-website Android package names are returned
/// trimmed as-is.
String normalizeWellbeingTargetKey(String rawKey) {
  final trimmed = rawKey.trim();
  if (trimmed.isEmpty) return '';
  final lower = trimmed.toLowerCase();
  if (lower.startsWith(kWebsiteKeyPrefix)) {
    final inner = trimmed.substring(kWebsiteKeyPrefix.length);
    final dom = extractNormalizedDomain(inner);
    return dom != null ? websiteRuleKey(dom) : lower;
  }
  if (lower.contains('://') ||
      lower.contains('/') ||
      lower.startsWith('www.') ||
      lower.startsWith('m.') ||
      lower.startsWith('mobile.')) {
    final dom = extractNormalizedDomain(trimmed);
    if (dom != null) return websiteRuleKey(dom);
  }
  return trimmed;
}

/// Extracts a clean, normalized domain from a URL or raw host input.
/// Examples:
/// - `https://www.youtube.com/watch?v=abc` -> `youtube.com`
/// - `m.facebook.com/home` -> `facebook.com`
/// - `x.com` -> `x.com`
/// Returns `null` if the input does not contain a valid domain.
String? extractNormalizedDomain(String raw) {
  var s = raw.trim().toLowerCase();
  if (s.isEmpty) return null;
  if (s.contains(' ')) return null;

  if (!s.contains('://')) {
    s = 'https://$s';
  }
  Uri? uri;
  try {
    uri = Uri.parse(s);
  } catch (_) {
    return null;
  }
  var host = uri.host.trim().toLowerCase();
  if (host.isEmpty) return null;

  for (final prefix in ['www.', 'm.', 'mobile.']) {
    if (host.startsWith(prefix) && host.length > prefix.length + 2) {
      host = host.substring(prefix.length);
    }
  }
  while (host.endsWith('.')) {
    host = host.substring(0, host.length - 1);
  }
  final domainRx = RegExp(r'^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+$');
  if (!domainRx.hasMatch(host)) return null;
  return host;
}

/// Checks whether a visited [visitedDomain] matches a blocked [ruleDomain]
/// (exact match or subdomain, e.g. `music.youtube.com` matches `youtube.com`).
bool domainMatchesRule(String visitedDomain, String ruleDomain) {
  final v = visitedDomain.trim().toLowerCase();
  final r = ruleDomain.trim().toLowerCase();
  if (v.isEmpty || r.isEmpty) return false;
  return v == r || v.endsWith('.$r');
}

enum LimitsSortMode {
  byUsage,
  blockedFirst,
  byName;

  static LimitsSortMode fromKey(String? key) {
    for (final m in LimitsSortMode.values) {
      if (m.name == key) return m;
    }
    return LimitsSortMode.byUsage;
  }
}

/// Sorts installed apps according to [mode], with deterministic tie-breakers.
List<AppUsageInfo> sortAppsByLimitsMode(
  List<AppUsageInfo> apps,
  Map<String, AppLimitRule> rules,
  LimitsSortMode mode,
) {
  final list = List<AppUsageInfo>.from(apps);
  list.sort((a, b) {
    final aBlocked = rules.containsKey(a.packageName);
    final bBlocked = rules.containsKey(b.packageName);
    switch (mode) {
      case LimitsSortMode.byUsage:
        final u = b.usedSecondsToday.compareTo(a.usedSecondsToday);
        if (u != 0) return u;
        return a.appName.toLowerCase().compareTo(b.appName.toLowerCase());
      case LimitsSortMode.blockedFirst:
        if (aBlocked != bBlocked) return aBlocked ? -1 : 1;
        final u = b.usedSecondsToday.compareTo(a.usedSecondsToday);
        if (u != 0) return u;
        return a.appName.toLowerCase().compareTo(b.appName.toLowerCase());
      case LimitsSortMode.byName:
        return a.appName.toLowerCase().compareTo(b.appName.toLowerCase());
    }
  });
  return list;
}

/// Sorts website rules according to [mode].
List<AppLimitRule> sortWebsitesByLimitsMode(
  List<AppLimitRule> websiteRules,
  LimitsSortMode mode, {
  Map<String, int> usageSecondsByDomain = const {},
}) {
  final list = List<AppLimitRule>.from(websiteRules);
  list.sort((a, b) {
    final domA = websiteDomainFromKey(a.packageName);
    final domB = websiteDomainFromKey(b.packageName);
    switch (mode) {
      case LimitsSortMode.byUsage:
        final ua = usageSecondsByDomain[domA] ?? 0;
        final ub = usageSecondsByDomain[domB] ?? 0;
        if (ua != ub) return ub.compareTo(ua);
        return domA.compareTo(domB);
      case LimitsSortMode.blockedFirst:
        if (a.enabled != b.enabled) return a.enabled ? -1 : 1;
        return domA.compareTo(domB);
      case LimitsSortMode.byName:
        return domA.compareTo(domB);
    }
  });
  return list;
}

/// Persisted Strict Block session using an absolute UTC END timestamp so it
/// survives app restarts, process kills, and device reboots.
class StrictBlockSession {
  final int endTimestampMs;
  final List<String> lockedTargets; // packageNames and/or `web:<domain>`

  const StrictBlockSession({
    required this.endTimestampMs,
    required this.lockedTargets,
  });

  bool isActiveAt(int nowMs) =>
      endTimestampMs > nowMs && lockedTargets.isNotEmpty;

  int remainingSecondsAt(int nowMs) {
    if (!isActiveAt(nowMs)) return 0;
    return ((endTimestampMs - nowMs) / 1000).ceil();
  }

  bool locksTarget(String targetKey, int nowMs) =>
      isActiveAt(nowMs) && lockedTargets.contains(targetKey);

  Map<String, dynamic> toJson() => {
        'endTimestampMs': endTimestampMs,
        'lockedTargets': lockedTargets,
      };

  factory StrictBlockSession.fromJson(Map<String, dynamic> json) {
    final raw = (json['lockedTargets'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];
    return StrictBlockSession(
      endTimestampMs: (json['endTimestampMs'] as num?)?.toInt() ?? 0,
      lockedTargets: raw,
    );
  }
}
