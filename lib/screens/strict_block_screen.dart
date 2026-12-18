import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../l10n/app_localizations.dart';
import '../models/app_limit_rule.dart';
import '../models/app_usage_info.dart';
import '../services/website_blocker_helper.dart';
import '../services/wellbeing_service.dart';
import '../widgets/phone_frame.dart';

/// Strict Block setup & active locked-status screen.
/// Uses the exact same Hours (0..23) + Minutes (0..59) wheel picker as the
/// rule pause picker (both defaulting to 0, timed-only — no "until I turn off").
class StrictBlockScreen extends StatefulWidget {
  final WellbeingService wellbeingService;
  final List<AppUsageInfo> installedApps;

  const StrictBlockScreen({
    super.key,
    required this.wellbeingService,
    required this.installedApps,
  });

  @override
  State<StrictBlockScreen> createState() => _StrictBlockScreenState();
}

class _StrictBlockScreenState extends State<StrictBlockScreen> {
  int _hours = 0;
  int _minutes = 0;
  bool _showingWebsites = false;
  String _searchQuery = '';
  late LimitsSortMode _appsSort;
  late LimitsSortMode _websitesSort;
  final Set<String> _selectedTargets = {};
  final TextEditingController _searchController = TextEditingController();
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _appsSort = LimitsSortMode.fromKey(
      widget.wellbeingService.loadAppsSortMode(),
    );
    _websitesSort = LimitsSortMode.fromKey(
      widget.wellbeingService.loadWebsitesSortMode(),
    );
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.wellbeingService.isStrictBlockActive()) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  int get _totalMinutes => _hours * 60 + _minutes;

  String _formatDurationLabel(AppLocalizations l10n) {
    final hUnit = l10n.translate('unit_hour_short');
    final mUnit = l10n.translate('unit_min_short');
    final sep = l10n.locale.languageCode == 'ar' ? ' ' : '';
    if (_totalMinutes <= 0) {
      return '0$sep$mUnit';
    }
    if (_hours > 0 && _minutes > 0) {
      return '$_hours$sep$hUnit $_minutes$sep$mUnit';
    }
    if (_hours > 0) {
      return '$_hours$sep$hUnit';
    }
    return '$_minutes$sep$mUnit';
  }

  String _formatRemaining(int totalSec, AppLocalizations l10n) {
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    final hUnit = l10n.translate('unit_hour_short');
    final mUnit = l10n.translate('unit_min_short');
    final sUnit = l10n.translate('unit_sec_short');
    final sep = l10n.locale.languageCode == 'ar' ? ' ' : '';
    if (h > 0) {
      return '$h$sep$hUnit $m$sep$mUnit $s$sep$sUnit';
    }
    if (m > 0) {
      return '$m$sep$mUnit $s$sep$sUnit';
    }
    return '$s$sep$sUnit';
  }

  Future<void> _activate(AppLocalizations l10n) async {
    if (_totalMinutes <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.translate('strict_block_zero_error'))),
      );
      return;
    }
    if (_selectedTargets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.translate('strict_block_no_items_error'))),
      );
      return;
    }
    await widget.wellbeingService.activateStrictBlock(
      durationMinutes: _totalMinutes,
      targets: _selectedTargets.toList(),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.locale.languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final activeSession = widget.wellbeingService.loadStrictBlockSession();
    final isActive = activeSession != null && activeSession.isActiveAt(nowMs);

    final rules = widget.wellbeingService.loadLimitRules();
    final websiteRules = rules.values
        .where((r) => isWebsiteRuleKey(r.packageName))
        .toList();

    final content = Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_rounded, size: 20, color: scheme.primary),
            const SizedBox(width: 8),
            Text(l10n.translate('strict_block_title')),
          ],
        ),
      ),
      body: isActive
          ? _buildActiveLockedView(activeSession, nowMs, l10n, isAr, scheme)
          : _buildSetupView(rules, websiteRules, l10n, isAr, scheme),
    );
    return PhoneFrame(child: content);
  }

  Widget _buildActiveLockedView(
    StrictBlockSession session,
    int nowMs,
    AppLocalizations l10n,
    bool isAr,
    ColorScheme scheme,
  ) {
    final endTime = DateTime.fromMillisecondsSinceEpoch(session.endTimestampMs);
    final timeStr = DateFormat('HH:mm', 'en').format(endTime);
    final remSec = session.remainingSecondsAt(nowMs);
    final appNameByPkg = {
      for (final a in widget.installedApps) a.packageName: a.appName,
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.primary.withValues(alpha: 0.4)),
          ),
          child: Column(
            children: [
              Icon(Icons.lock_clock_rounded, size: 42, color: scheme.primary),
              const SizedBox(height: 10),
              Text(
                l10n.translate(
                  'strict_block_active_until',
                  params: {'time': timeStr},
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _formatRemaining(remSec, l10n),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.translate('strict_block_locked_hint'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        ...session.lockedTargets.map((target) {
          final isWeb = isWebsiteRuleKey(target);
          final label = isWeb
              ? websiteDomainFromKey(target)
              : (appNameByPkg[target] ?? target);
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outline),
            ),
            child: Row(
              children: [
                Icon(
                  isWeb ? Icons.language_rounded : Icons.apps_rounded,
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(Icons.lock_rounded, size: 16, color: scheme.primary),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildSetupView(
    Map<String, AppLimitRule> rules,
    List<AppLimitRule> websiteRules,
    AppLocalizations l10n,
    bool isAr,
    ColorScheme scheme,
  ) {
    final q = _searchQuery.trim().toLowerCase();
    final sortedApps = sortAppsByLimitsMode(
      widget.installedApps,
      rules,
      _appsSort,
    ).where((a) {
      if (q.isEmpty) return true;
      return a.appName.toLowerCase().contains(q) ||
          a.packageName.toLowerCase().contains(q);
    }).toList();

    final sortedWebs = sortWebsitesByLimitsMode(
      websiteRules,
      _websitesSort,
    ).where((r) {
      if (q.isEmpty) return true;
      return websiteDomainFromKey(r.packageName).contains(q);
    }).toList();

    final parsedUrlDomain =
        _showingWebsites ? extractNormalizedDomain(_searchQuery) : null;

    final selectedAppsCount =
        _selectedTargets.where((t) => !isWebsiteRuleKey(t)).length;
    final selectedWebsCount =
        _selectedTargets.where((t) => isWebsiteRuleKey(t)).length;

    final activeSort = _showingWebsites ? _websitesSort : _appsSort;
    final canActivate = _totalMinutes > 0 && _selectedTargets.isNotEmpty;

    return Column(
      children: [
        // Duration Wheel Picker (same Hours 0..23 + Minutes 0..59 layout as Pause Rule)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: scheme.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.translate('strict_block_pick_duration'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 112,
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              l10n.translate('wheel_hours'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            Expanded(
                              child: CupertinoPicker(
                                key: const Key('strict_hours_picker'),
                                itemExtent: 32,
                                scrollController: FixedExtentScrollController(
                                  initialItem: _hours,
                                ),
                                onSelectedItemChanged: (v) =>
                                    setState(() => _hours = v),
                                children: List.generate(
                                  24,
                                  (i) => Center(
                                    child: Text(
                                      '$i',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        ':',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: scheme.primary,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              l10n.translate('wheel_minutes'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            Expanded(
                              child: CupertinoPicker(
                                key: const Key('strict_minutes_picker'),
                                itemExtent: 32,
                                scrollController: FixedExtentScrollController(
                                  initialItem: _minutes,
                                ),
                                onSelectedItemChanged: (v) =>
                                    setState(() => _minutes = v),
                                children: List.generate(
                                  60,
                                  (i) => Center(
                                    child: Text(
                                      i.toString().padLeft(2, '0'),
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // Apps | Websites selector
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outline),
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => setState(() => _showingWebsites = false),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: !_showingWebsites
                            ? scheme.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        selectedAppsCount > 0
                            ? '${l10n.translate('limits_apps')} ($selectedAppsCount)'
                            : l10n.translate('limits_apps'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: !_showingWebsites
                              ? scheme.onPrimary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => setState(() => _showingWebsites = true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _showingWebsites
                            ? scheme.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        selectedWebsCount > 0
                            ? '${l10n.translate('limits_websites')} ($selectedWebsCount)'
                            : l10n.translate('limits_websites'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _showingWebsites
                              ? scheme.onPrimary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Search field + Sort dropdown
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      hintText: _showingWebsites
                          ? l10n.translate('limits_search_websites')
                          : l10n.translate('limits_search_apps'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 0,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<LimitsSortMode>(
                onSelected: (mode) {
                  setState(() {
                    if (_showingWebsites) {
                      _websitesSort = mode;
                    } else {
                      _appsSort = mode;
                    }
                  });
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: LimitsSortMode.byUsage,
                    child: Text(l10n.translate('limits_sort_usage')),
                  ),
                  PopupMenuItem(
                    value: LimitsSortMode.blockedFirst,
                    child: Text(l10n.translate('limits_sort_blocked')),
                  ),
                  PopupMenuItem(
                    value: LimitsSortMode.byName,
                    child: Text(l10n.translate('limits_sort_name')),
                  ),
                ],
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: scheme.outline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _sortLabel(activeSort, l10n),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.unfold_more_rounded, size: 16),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        if (_showingWebsites && parsedUrlDomain != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: ListTile(
              dense: true,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: scheme.primary),
              ),
              leading: Icon(Icons.add_link_rounded, color: scheme.primary),
              title: Text(parsedUrlDomain),
              trailing: FilledButton(
                onPressed: () {
                  setState(() {
                    _selectedTargets.add(websiteRuleKey(parsedUrlDomain));
                    _searchController.clear();
                    _searchQuery = '';
                  });
                },
                child: Text(l10n.translate('add')),
              ),
            ),
          ),

        // Selectable items list
        Expanded(
          child: !_showingWebsites
              ? ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                  itemCount: sortedApps.length,
                  itemBuilder: (_, idx) {
                    final app = sortedApps[idx];
                    final selected = _selectedTargets.contains(app.packageName);
                    return CheckboxListTile(
                      dense: true,
                      value: selected,
                      onChanged: (v) {
                        setState(() {
                          if (v == true) {
                            _selectedTargets.add(app.packageName);
                          } else {
                            _selectedTargets.remove(app.packageName);
                          }
                        });
                      },
                      title: Text(
                        app.appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${app.usedMinutesToday} ${l10n.translate('mins_suffix')}',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    );
                  },
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                  children: [
                    ..._selectedTargets
                        .where((t) =>
                            isWebsiteRuleKey(t) &&
                            !sortedWebs.any((r) => r.packageName == t))
                        .map((t) => CheckboxListTile(
                              dense: true,
                              value: true,
                              onChanged: (_) =>
                                  setState(() => _selectedTargets.remove(t)),
                              secondary: const Icon(Icons.language_rounded),
                              title: Text(websiteDomainFromKey(t)),
                            )),
                    ...sortedWebs.map((rule) {
                      final selected =
                          _selectedTargets.contains(rule.packageName);
                      return CheckboxListTile(
                        dense: true,
                        value: selected,
                        onChanged: (v) {
                          setState(() {
                            if (v == true) {
                              _selectedTargets.add(rule.packageName);
                            } else {
                              _selectedTargets.remove(rule.packageName);
                            }
                          });
                        },
                        secondary: const Icon(Icons.language_rounded),
                        title: Text(websiteDomainFromKey(rule.packageName)),
                      );
                    }),
                    if (sortedWebs.isEmpty &&
                        _selectedTargets
                            .where((t) => isWebsiteRuleKey(t))
                            .isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          l10n.translate('website_empty_hint'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
        ),

        // Activate CTA
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton.icon(
                key: const Key('strict_block_activate_btn'),
                onPressed: canActivate ? () => _activate(l10n) : null,
                icon: const Icon(Icons.lock_rounded, size: 18),
                label: Text(
                  l10n.translate(
                    'strict_block_activate_for',
                    params: {'duration': _formatDurationLabel(l10n)},
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _sortLabel(LimitsSortMode mode, AppLocalizations l10n) {
    switch (mode) {
      case LimitsSortMode.byUsage:
        return l10n.translate('limits_sort_usage');
      case LimitsSortMode.blockedFirst:
        return l10n.translate('limits_sort_blocked');
      case LimitsSortMode.byName:
        return l10n.translate('limits_sort_name');
    }
  }
}
