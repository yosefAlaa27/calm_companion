import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../l10n/app_localizations.dart';
import '../models/app_usage_info.dart';
import '../services/permission_service.dart';
import '../services/wellbeing_service.dart';
import '../theme/colors.dart';

class WellbeingScreen extends StatefulWidget {
  final WellbeingService wellbeingService;

  const WellbeingScreen({super.key, required this.wellbeingService});

  @override
  State<WellbeingScreen> createState() => _WellbeingScreenState();
}

class _WellbeingScreenState extends State<WellbeingScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<AppUsageInfo> _usageApps = [];
  List<AppUsageInfo> _excludedApps = [];
  List<AppUsageInfo> _installedApps = [];
  List<double> _chartBuckets = List<double>.filled(48, 0.0);
  bool _isLoading = true;
  String _selectedRange = 'day'; // 'day', 'week', 'month'
  int _dateOffset = 0; // 0: current, -1: previous

  bool _hasUsagePerm = true;
  bool _hasOverlayPerm = true;
  bool _hasFullScreenPerm = true;
  bool _isBatteryIgnored = true;
  bool _hasNotifPerm = true;
  bool _hasExactAlarmPerm = true;

  int _usageSubTab = 0; // 0: Screen Time, 1: App Launches, 2: Browsing Time
  bool _showBarChart = true;
  int? _selectedBucketIndex;
  String _searchQuery = '';
  String _limitsSearchQuery = '';
  bool _limitsOnlyConfigured = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addObserver(this);
    _loadAll();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadAll();
    }
  }

  Future<void> _loadAll() async {
    final hasUsage = await widget.wellbeingService.hasUsagePermission();
    final hasOverlay = await widget.wellbeingService.hasOverlayPermission();
    final hasFull = await widget.wellbeingService.hasFullScreenIntentPermission();
    final isBattery = await widget.wellbeingService.isIgnoringBatteryOptimizations();
    final hasNotif = await widget.wellbeingService.hasNotificationPermission();
    final hasExactAlarm = await widget.wellbeingService.hasExactAlarmPermission();
    final rangeRes = await widget.wellbeingService.getUsageForRange(_selectedRange, _dateOffset);
    final buckets = await widget.wellbeingService.getUsageBuckets(_selectedRange, _dateOffset);
    final installed = await widget.wellbeingService.getInstalledApps();

    if (mounted) {
      setState(() {
        _hasUsagePerm = hasUsage;
        _hasOverlayPerm = hasOverlay;
        _hasFullScreenPerm = hasFull;
        _isBatteryIgnored = isBattery;
        _hasNotifPerm = hasNotif;
        _hasExactAlarmPerm = hasExactAlarm;
        _usageApps = rangeRes.apps;
        _excludedApps = rangeRes.excludedApps;
        _chartBuckets = buckets;
        _installedApps = installed;
        _isLoading = false;
      });
    }
  }

  Future<void> _reloadRange() async {
    final rangeRes = await widget.wellbeingService.getUsageForRange(_selectedRange, _dateOffset);
    final buckets = await widget.wellbeingService.getUsageBuckets(_selectedRange, _dateOffset);
    if (mounted) {
      setState(() {
        _usageApps = rangeRes.apps;
        _excludedApps = rangeRes.excludedApps;
        _chartBuckets = buckets;
      });
    }
  }

  Widget _buildAppAvatar(AppUsageInfo app, bool isDark) {
    final iconBytes =
        app.iconBytes ?? WellbeingService.cachedIconFor(app.packageName);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(11),
      ),
      alignment: Alignment.center,
      child: iconBytes != null
          ? ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Image.memory(
                iconBytes,
                width: 32,
                height: 32,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              ),
            )
          : Icon(
              app.icon,
              size: 20,
              color: scheme.primary,
            ),
    );
  }

  Future<void> _showUsageAppSheet(AppUsageInfo app) async {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? MizanColors.cardDark : MizanColors.cardLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                _buildAppAvatar(app, isDark),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        app.appName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _formatMinutes(app.usedMinutesToday),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isDark
                              ? MizanColors.textSecondaryDark
                              : MizanColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.visibility_off_outlined, size: 18),
                label: Text(l10n.translate('exclude_from_count')),
                onPressed: () {
                  Navigator.of(sheetCtx).pop();
                  _confirmExcludeApp(app);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmExcludeApp(AppUsageInfo app) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.translate('exclude_from_count')),
        content: Text(
          '${l10n.translate('exclude_confirm_prefix')}${app.appName}${l10n.translate('exclude_confirm_suffix')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.translate('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.translate('confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await widget.wellbeingService.excludePackage(app.packageName);
    await _loadAll();
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${l10n.translate('excluded_snackbar_prefix')}${app.appName}'),
        action: SnackBarAction(
          label: l10n.translate('undo_action'),
          onPressed: () async {
            await widget.wellbeingService.restorePackage(app.packageName);
            await _loadAll();
          },
        ),
      ),
    );
  }

  String _formatMinutes(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  String _rangeDateLabel(AppLocalizations l10n) {
    if (_dateOffset == 0) {
      if (_selectedRange == 'week') return l10n.translate('view_weekly');
      if (_selectedRange == 'month') return l10n.translate('view_monthly');
      return l10n.translate('today');
    }
    if (_dateOffset == -1 && _selectedRange == 'day') {
      return l10n.translate('yesterday');
    }
    return '${_dateOffset.abs()} ${_selectedRange == 'week' ? 'w' : (_selectedRange == 'month' ? 'mo' : 'd')}';
  }

  void _showAppLimitDialog(AppUsageInfo app) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    int limitHours = app.dailyLimitMinutes ~/ 60;
    int limitMinutes = app.dailyLimitMinutes % 60;
    int pauseSeconds = app.pauseSeconds;
    bool isLocked = app.isFocusLocked;
    bool allowExtension = widget.wellbeingService.isExtensionAllowed(app.packageName);
    ProtectionMode mode = app.protectionMode;
    String? errorMsg;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? MizanColors.cardDark : MizanColors.cardLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final totalLimitMins = limitHours * 60 + limitMinutes;

          return Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 32),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: isDark ? MizanColors.darkSurface : MizanColors.lightSurface,
                        child: Icon(
                          app.icon,
                          color: isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              app.appName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                            ),
                            Text(
                              app.packageName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Custom Hours + Minutes Daily Limit Picker
                  Text(
                    l10n.translate('daily_time_limit'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _DurationCounter(
                          label: l10n.translate('hours_label'),
                          value: limitHours,
                          max: 12,
                          onChanged: (v) => setSheetState(() {
                            limitHours = v;
                            errorMsg = null;
                          }),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _DurationCounter(
                          label: l10n.translate('mins_suffix'),
                          value: limitMinutes,
                          max: 55,
                          step: 5,
                          onChanged: (v) => setSheetState(() {
                            limitMinutes = v;
                            errorMsg = null;
                          }),
                        ),
                      ),
                    ],
                  ),
                  if (totalLimitMins == 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        l10n.translate('no_limit'),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                        ),
                      ),
                    ),
                  const SizedBox(height: 18),

                  // Protection Mode: Mindful Pause / Strict Lock / Both
                  Text(
                    l10n.translate('protection_mode_title'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        avatar: const Icon(Icons.self_improvement_rounded, size: 16),
                        label: Text(l10n.translate('mode_screenzen_pause')),
                        selected: mode == ProtectionMode.mindfulPause,
                        onSelected: (_) => setSheetState(() {
                          mode = ProtectionMode.mindfulPause;
                          errorMsg = null;
                        }),
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.lock_outline_rounded, size: 16),
                        label: Text(l10n.translate('mode_strict_block')),
                        selected: mode == ProtectionMode.strictBlock,
                        onSelected: (_) => setSheetState(() {
                          mode = ProtectionMode.strictBlock;
                          errorMsg = null;
                        }),
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.shield_rounded, size: 16),
                        label: Text(l10n.translate('mode_both')),
                        selected: mode == ProtectionMode.both,
                        onSelected: (_) => setSheetState(() {
                          mode = ProtectionMode.both;
                          errorMsg = null;
                        }),
                      ),
                    ],
                  ),

                  // Configurable Pause Seconds (when Mindful Pause or Both)
                  if (mode == ProtectionMode.mindfulPause || mode == ProtectionMode.both) ...[
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          l10n.translate('pause_seconds_label'),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                              onPressed: pauseSeconds > 1
                                  ? () => setSheetState(() => pauseSeconds--)
                                  : null,
                            ),
                            Text(
                              '${pauseSeconds}s',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                            ),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                              onPressed: pauseSeconds < 60
                                  ? () => setSheetState(() => pauseSeconds++)
                                  : null,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],

                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: MizanColors.clayTerracotta,
                      ),
                    ),
                  ],

                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.translate('instant_focus_lock'),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('instant_focus_lock_desc'),
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                      ),
                    ),
                    activeColor: MizanColors.clayTerracotta,
                    value: isLocked,
                    onChanged: (val) => setSheetState(() => isLocked = val),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.locale.languageCode == 'ar'
                          ? 'السماح بتمديد 5 دقائق يومياً'
                          : 'Allow single 5-min extension/day',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.locale.languageCode == 'ar'
                          ? 'إمكانية تمديد الحد اليومي مرة واحدة لمدة 5 دقائق'
                          : 'Offer a one-time 5-minute extension when limit is reached',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                      ),
                    ),
                    activeColor: MizanColors.oliveSagePrimary,
                    value: allowExtension,
                    onChanged: (val) => setSheetState(() => allowExtension = val),
                  ),
                  const SizedBox(height: 18),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            if (mode == ProtectionMode.strictBlock) {
                              _showStrictBlockPreview(app.appName);
                            } else {
                              _showScreenZenPausePreview(app.appName, pauseSeconds);
                            }
                          },
                          child: Text(
                            l10n.translate('preview_shield_btn'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () async {
                            if ((mode == ProtectionMode.strictBlock || mode == ProtectionMode.both) &&
                                totalLimitMins == 0) {
                              setSheetState(() {
                                errorMsg = l10n.translate('set_limit_first_error');
                              });
                              return;
                            }
                            await widget.wellbeingService.saveAppRule(
                              packageName: app.packageName,
                              appName: app.appName,
                              limitMinutes: totalLimitMins,
                              pauseSeconds: pauseSeconds,
                              focusLocked: isLocked,
                              mode: mode,
                              allowExtension: allowExtension,
                            );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            if (mounted) _loadAll();
                          },
                          child: Text(l10n.translate('save')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showScreenZenPausePreview(String appName, int seconds) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      pageBuilder: (ctx, anim1, anim2) {
        return _ScreenZenPauseDialog(appName: appName, initialSeconds: seconds);
      },
    );
  }

  void _showStrictBlockPreview(String appName) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      pageBuilder: (ctx, anim1, anim2) {
        return Scaffold(
          backgroundColor: isDark
              ? MizanColors.darkBg.withValues(alpha: 0.96)
              : MizanColors.lightBg.withValues(alpha: 0.98),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: MizanColors.clayTerracotta.withValues(alpha: 0.15),
                    ),
                    child: const Icon(
                      Icons.shield_outlined,
                      size: 36,
                      color: MizanColors.clayTerracotta,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Mizan 360',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.translate('overlay_title', params: {'app': appName}),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.elMessiri(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.translate('overlay_body'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                    ),
                  ),
                  const SizedBox(height: 32),
                  ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text(l10n.translate('return_to_mizan')),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPermissionsCard(AppLocalizations l10n, bool isDark) {
    final allGranted = _hasUsagePerm &&
        _hasOverlayPerm &&
        _hasFullScreenPerm &&
        _isBatteryIgnored &&
        _hasNotifPerm &&
        _hasExactAlarmPerm;
    if (allGranted) {
      return const SizedBox.shrink();
    }
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    return Container(
      key: const Key('wellbeing_permissions_card'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: MizanColors.clayTerracotta.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.security_rounded,
                size: 18,
                color: MizanColors.clayTerracotta,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.translate('permissions_setup_title'),
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                onPressed: _loadAll,
              ),
            ],
          ),
          if (!_hasUsagePerm) ...[
            const SizedBox(height: 8),
            _buildPermissionRow(
              title: l10n.translate('perm_usage_access'),
              granted: false,
              onTap: () => widget.wellbeingService.requestUsagePermission(),
              l10n: l10n,
              isDark: isDark,
            ),
          ],
          if (!_hasOverlayPerm) ...[
            const SizedBox(height: 6),
            _buildPermissionRow(
              title: l10n.translate('perm_overlay_access'),
              granted: false,
              onTap: () => widget.wellbeingService.requestOverlayPermission(),
              l10n: l10n,
              isDark: isDark,
            ),
          ],
          if (!_hasFullScreenPerm) ...[
            const SizedBox(height: 6),
            _buildPermissionRow(
              title: l10n.translate('perm_fullscreen_intent'),
              granted: false,
              onTap: () => widget.wellbeingService.requestFullScreenIntentPermission(),
              l10n: l10n,
              isDark: isDark,
            ),
          ],
          if (!_isBatteryIgnored) ...[
            const SizedBox(height: 6),
            _buildPermissionRow(
              title: l10n.translate('perm_battery_opt'),
              granted: false,
              onTap: () => widget.wellbeingService.requestIgnoreBatteryOptimizations(),
              l10n: l10n,
              isDark: isDark,
            ),
          ],
          if (!_hasNotifPerm) ...[
            const SizedBox(height: 6),
            _buildPermissionRow(
              title: isAr ? 'صلاحية الإشعارات' : 'Notifications',
              granted: false,
              onTap: () async {
                await PermissionService.instance.request(MizanPermission.notifications);
                await _loadAll();
              },
              l10n: l10n,
              isDark: isDark,
            ),
          ],
          if (!_hasExactAlarmPerm) ...[
            const SizedBox(height: 6),
            _buildPermissionRow(
              title: isAr ? 'صلاحية المنبّهات الدقيقة' : 'Exact Alarms',
              granted: false,
              onTap: () async {
                await PermissionService.instance.request(MizanPermission.exactAlarms);
                await _loadAll();
              },
              l10n: l10n,
              isDark: isDark,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPermissionRow({
    required String title,
    required bool granted,
    required VoidCallback onTap,
    required AppLocalizations l10n,
    required bool isDark,
  }) {
    return Row(
      children: [
        Icon(
          granted ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          size: 16,
          color: granted ? MizanColors.oliveSagePrimary : MizanColors.clayTerracotta,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
            ),
          ),
        ),
        if (granted)
          Text(
            l10n.translate('perm_granted'),
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: MizanColors.oliveSagePrimary,
            ),
          )
        else
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onTap,
            child: Text(
              l10n.translate('perm_grant_btn'),
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('wellbeing_title')),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender,
          labelColor: isDark ? MizanColors.textPrimaryDark : MizanColors.textPrimaryLight,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700),
          tabs: [
            Tab(text: l10n.translate('tab_screen_time')),
            Tab(text: l10n.translate('tab_limits')),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildScreenTimeTab(l10n, isDark),
                _buildLimitsTab(l10n, isDark),
              ],
            ),
    );
  }

  Widget _buildScreenTimeTab(AppLocalizations l10n, bool isDark) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    final totalMinutes =
        _usageApps.fold<int>(0, (sum, a) => sum + a.usedMinutesToday);
    final query = _searchQuery.trim().toLowerCase();
    final filteredUsageApps = query.isEmpty
        ? _usageApps
        : _usageApps
            .where((a) =>
                a.appName.toLowerCase().contains(query) ||
                a.packageName.toLowerCase().contains(query))
            .toList();

    final maxBucket = _chartBuckets.isEmpty
        ? 0.0
        : _chartBuckets.reduce(math.max);
    final avgBucket = _chartBuckets.isEmpty
        ? 0.0
        : _chartBuckets.reduce((a, b) => a + b) / _chartBuckets.length;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.wellbeingService.isAndroidNative)
                  _buildPermissionsCard(l10n, isDark),

                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _UsageSubTabPill(
                        label: isAr ? 'وقت الشاشة' : 'Screen Time',
                        selected: _usageSubTab == 0,
                        onTap: () => setState(() => _usageSubTab = 0),
                      ),
                      const SizedBox(width: 8),
                      _UsageSubTabPill(
                        label: isAr ? 'فتح التطبيقات' : 'App Launches',
                        selected: _usageSubTab == 1,
                        onTap: () => setState(() => _usageSubTab = 1),
                      ),
                      const SizedBox(width: 8),
                      _UsageSubTabPill(
                        label: isAr ? 'تصفح الويب' : 'Browsing Time',
                        selected: _usageSubTab == 2,
                        onTap: () => setState(() => _usageSubTab = 2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                if (!_hasUsagePerm)
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Icon(
                            Icons.query_stats_rounded,
                            size: 40,
                            color: scheme.primary,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            l10n.translate('perm_usage_access'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton(
                            onPressed: () =>
                                widget.wellbeingService.requestUsagePermission(),
                            child: Text(l10n.translate('perm_grant_btn')),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: isDark
                            ? MizanColors.borderDark
                            : MizanColors.borderLight,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [scheme.primary, scheme.secondary],
                            ),
                          ),
                          child: Icon(
                            Icons.alarm_rounded,
                            color: scheme.onPrimary,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _formatMinutes(totalMinutes),
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                _usageSubTab == 0
                                    ? (isAr
                                        ? 'إجمالي وقت الشاشة'
                                        : 'Total Screen Time')
                                    : _usageSubTab == 1
                                        ? (isAr
                                            ? 'نشاط التطبيقات'
                                            : 'App Activity')
                                        : (isAr
                                            ? 'تصفح الويب'
                                            : 'Browsing Time'),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    decoration: InputDecoration(
                      hintText: isAr
                          ? 'ابحث عن تطبيق...'
                          : 'Search apps...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      isDense: true,
                      filled: true,
                      fillColor: scheme.surfaceContainerHighest
                          .withValues(alpha: 0.4),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                  const SizedBox(height: 12),

                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: isDark
                            ? MizanColors.borderDark
                            : MizanColors.borderLight,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _CompactRangeChip(
                              label: l10n.translate('view_daily'),
                              selected: _selectedRange == 'day',
                              isDark: isDark,
                              onTap: () {
                                setState(() {
                                  _selectedRange = 'day';
                                  _dateOffset = 0;
                                  _selectedBucketIndex = null;
                                });
                                _reloadRange();
                              },
                            ),
                            const SizedBox(width: 4),
                            _CompactRangeChip(
                              label: l10n.translate('view_weekly'),
                              selected: _selectedRange == 'week',
                              isDark: isDark,
                              onTap: () {
                                setState(() {
                                  _selectedRange = 'week';
                                  _dateOffset = 0;
                                  _selectedBucketIndex = null;
                                });
                                _reloadRange();
                              },
                            ),
                            const SizedBox(width: 4),
                            _CompactRangeChip(
                              label: l10n.translate('view_monthly'),
                              selected: _selectedRange == 'month',
                              isDark: isDark,
                              onTap: () {
                                setState(() {
                                  _selectedRange = 'month';
                                  _dateOffset = 0;
                                  _selectedBucketIndex = null;
                                });
                                _reloadRange();
                              },
                            ),
                            const Spacer(),
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                              tooltip: _showBarChart
                                  ? (isAr ? 'مخطط خطي' : 'Line Chart')
                                  : (isAr ? 'مخطط أعمدة' : 'Bar Chart'),
                              icon: Icon(
                                _showBarChart
                                    ? Icons.show_chart_rounded
                                    : Icons.bar_chart_rounded,
                                size: 19,
                                color: scheme.primary,
                              ),
                              onPressed: () => setState(
                                () => _showBarChart = !_showBarChart,
                              ),
                            ),
                            InkWell(
                              onTap: () {
                                setState(() => _dateOffset--);
                                _reloadRange();
                              },
                              child:
                                  const Icon(Icons.chevron_left_rounded, size: 18),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(
                                _rangeDateLabel(l10n),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: _dateOffset < 0
                                  ? () {
                                      setState(() => _dateOffset++);
                                      _reloadRange();
                                    }
                                  : null,
                              child: Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: _dateOffset < 0
                                    ? null
                                    : (isDark
                                        ? MizanColors.borderDark
                                        : MizanColors.borderLight),
                              ),
                            ),
                          ],
                        ),
                        if (_selectedBucketIndex != null &&
                            _selectedBucketIndex! < _chartBuckets.length) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${(_selectedBucketIndex! ~/ 2).toString().padLeft(2, '0')}:${_selectedBucketIndex!.isOdd ? '30' : '00'} • ${_formatMinutes(_chartBuckets[_selectedBucketIndex!].round())}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: scheme.primary,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 136,
                                child: GestureDetector(
                                  onTapDown: (details) {
                                    if (_chartBuckets.isEmpty) return;
                                    final box = context.findRenderObject()
                                        as RenderBox?;
                                    final width = (box?.size.width ?? 280) - 64;
                                    if (width <= 0) return;
                                    final idx = ((details.localPosition.dx /
                                                width) *
                                            _chartBuckets.length)
                                        .floor()
                                        .clamp(0, _chartBuckets.length - 1);
                                    setState(() => _selectedBucketIndex = idx);
                                  },
                                  child: CustomPaint(
                                    painter: _showBarChart
                                        ? _HourlyBarChartPainter(
                                            buckets: _chartBuckets,
                                            avgValue: avgBucket,
                                            isDark: isDark,
                                            primaryColor: scheme.primary,
                                            accentColor: scheme.secondary,
                                          )
                                        : _CatmullRomAreaPainter(
                                            buckets: _chartBuckets,
                                            isDark: isDark,
                                            primaryColor: scheme.primary,
                                          ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            SizedBox(
                              height: 136,
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${(maxBucket / 60).ceil()}h',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    '${((maxBucket / 60) / 2).toStringAsFixed(0)}h',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    '0h',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: const [
                            Text('12 AM', style: TextStyle(fontSize: 9.5)),
                            Text('04 AM', style: TextStyle(fontSize: 9.5)),
                            Text('08 AM', style: TextStyle(fontSize: 9.5)),
                            Text('12 PM', style: TextStyle(fontSize: 9.5)),
                            Text('04 PM', style: TextStyle(fontSize: 9.5)),
                            Text('08 PM', style: TextStyle(fontSize: 9.5)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _LegendDot(
                              color: scheme.primary,
                              label: l10n.translate('legend_mobile_apps'),
                            ),
                            const SizedBox(width: 14),
                            _LegendDot(
                              color: scheme.secondary,
                              label: l10n.translate('legend_web_browsing'),
                            ),
                            const Spacer(),
                            Text(
                              '${l10n.translate('total_usage')}: ${_formatMinutes(totalMinutes)}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 11,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    isAr ? 'نظرة عامة على الاستخدام' : 'Usage Overview',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        ),
        if (_hasUsagePerm)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.builder(
              itemCount: filteredUsageApps.length,
              itemBuilder: (context, index) {
                final app = filteredUsageApps[index];
                final pct = totalMinutes > 0
                    ? ((app.usedMinutesToday / totalMinutes) * 100)
                        .toStringAsFixed(1)
                    : '0.0';
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _showUsageAppSheet(app),
                      child: Row(
                        children: [
                          _buildAppAvatar(app, isDark),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        app.appName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13.8,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _formatMinutes(app.usedMinutesToday),
                                      style: const TextStyle(
                                        fontSize: 12.8,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: LinearProgressIndicator(
                                          value: totalMinutes > 0
                                              ? (app.usedMinutesToday /
                                                      totalMinutes)
                                                  .clamp(0.04, 1.0)
                                              : 0.04,
                                          minHeight: 5,
                                          backgroundColor: isDark
                                              ? MizanColors.borderDark
                                              : MizanColors.borderLight,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '$pct%',
                                      style: GoogleFonts.robotoMono(
                                        fontSize: 10.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            icon: Icon(
                              Icons.more_vert_rounded,
                              size: 19,
                              color: scheme.onSurfaceVariant,
                            ),
                            onSelected: (value) async {
                              if (value == 'limit') {
                                _showAppLimitDialog(app);
                              } else if (value == 'exclude') {
                                await _confirmExcludeApp(app);
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'limit',
                                child: Text(
                                  isAr ? 'تحديد حد يومي' : 'Set Daily Limit',
                                ),
                              ),
                              PopupMenuItem(
                                value: 'exclude',
                                child: Text(
                                  isAr ? 'استبعاد من الإحصاء' : 'Exclude App',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        if (_hasUsagePerm && _excludedApps.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.translate('excluded_apps_section'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? MizanColors.textSecondaryDark
                          : MizanColors.textSecondaryLight,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ..._excludedApps.map(
                    (app) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: _buildAppAvatar(app, isDark),
                        title: Text(
                          app.appName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(_formatMinutes(app.usedMinutesToday)),
                        trailing: TextButton(
                          onPressed: () async {
                            await widget.wellbeingService
                                .restorePackage(app.packageName);
                            await _loadAll();
                          },
                          child: Text(l10n.translate('restore_count_btn')),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SliverPadding(padding: EdgeInsets.only(bottom: 108)),
      ],
    );
  }

  Widget _buildLimitsTab(AppLocalizations l10n, bool isDark) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    final query = _limitsSearchQuery.trim().toLowerCase();
    final filtered = _installedApps.where((app) {
      if (_limitsOnlyConfigured &&
          !app.hasLimit &&
          !app.isFocusLocked &&
          app.protectionMode != ProtectionMode.mindfulPause) {
        return false;
      }
      if (query.isEmpty) return true;
      return app.appName.toLowerCase().contains(query) ||
          app.packageName.toLowerCase().contains(query);
    }).toList();

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.wellbeingService.isAndroidNative)
                  _buildPermissionsCard(l10n, isDark),
                TextField(
                  decoration: InputDecoration(
                    hintText: isAr
                        ? 'ابحث عن تطبيق لتقييده...'
                        : 'Search apps to limit...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    filled: true,
                    fillColor:
                        scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (v) => setState(() => _limitsSearchQuery = v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilterChip(
                      label: Text(isAr ? 'المقيّدة فقط' : 'Active Limits'),
                      selected: _limitsOnlyConfigured,
                      onSelected: (v) =>
                          setState(() => _limitsOnlyConfigured = v),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l10n.translate('tap_to_customize'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.builder(
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              final app = filtered[index];
              final hasConfig = app.hasLimit ||
                  app.isFocusLocked ||
                  app.protectionMode == ProtectionMode.mindfulPause;
              final progress = app.hasLimit && app.dailyLimitMinutes > 0
                  ? (app.usedMinutesToday / app.dailyLimitMinutes)
                      .clamp(0.04, 1.0)
                  : 0.0;

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _showAppLimitDialog(app),
                    child: Row(
                      children: [
                        _buildAppAvatar(app, isDark),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      app.appName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.8,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  if (hasConfig)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: (app.hasLimit
                                                ? MizanColors.clayTerracotta
                                                : scheme.primary)
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        app.hasLimit
                                            ? _formatMinutes(
                                                app.dailyLimitMinutes)
                                            : (app.isFocusLocked
                                                ? (isAr ? 'مقفل' : 'Locked')
                                                : '${app.pauseSeconds}s'),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: app.hasLimit
                                              ? MizanColors.clayTerracotta
                                              : scheme.primary,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                app.hasLimit
                                    ? '${_formatMinutes(app.usedMinutesToday)} / ${_formatMinutes(app.dailyLimitMinutes)}'
                                    : l10n.translate('no_limit'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: app.hasLimit
                                      ? MizanColors.clayTerracotta
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                              if (app.hasLimit) ...[
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 4,
                                    color: MizanColors.clayTerracotta,
                                    backgroundColor: isDark
                                        ? MizanColors.borderDark
                                        : MizanColors.borderLight,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.more_vert_rounded,
                            size: 19,
                            color: scheme.onSurfaceVariant,
                          ),
                          onPressed: () => _showAppLimitDialog(app),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SliverPadding(padding: EdgeInsets.only(bottom: 108)),
      ],
    );
  }
}

class _CompactRangeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _CompactRangeChip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender)
              : (isDark ? MizanColors.darkSurface : MizanColors.lightSurface),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: selected
                ? Colors.white
                : (isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight),
          ),
        ),
      ),
    );
  }
}

class _DurationCounter extends StatelessWidget {
  final String label;
  final int value;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  const _DurationCounter({
    required this.label,
    required this.value,
    required this.max,
    this.step = 1,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? MizanColors.darkSurface : MizanColors.lightSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            icon: const Icon(Icons.remove_rounded, size: 18),
            onPressed: value >= step ? () => onChanged(value - step) : null,
          ),
          Column(
            children: [
              Text('$value', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              Text(label, style: const TextStyle(fontSize: 10)),
            ],
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            icon: const Icon(Icons.add_rounded, size: 18),
            onPressed: value + step <= max ? () => onChanged(value + step) : null,
          ),
        ],
      ),
    );
  }
}

class _CatmullRomAreaPainter extends CustomPainter {
  final List<double> buckets;
  final bool isDark;
  final Color primaryColor;

  _CatmullRomAreaPainter({
    required this.buckets,
    required this.isDark,
    required this.primaryColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty) return;
    final maxVal = math.max(10.0, buckets.reduce(math.max));
    final count = buckets.length;
    final dx = size.width / math.max(1, count - 1);

    final pts = <Offset>[];
    for (int i = 0; i < count; i++) {
      final y = size.height - ((buckets[i] / maxVal) * (size.height - 10));
      pts.add(Offset(i * dx, y.clamp(4.0, size.height)));
    }

    final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (int i = 0; i < pts.length - 1; i++) {
      final p0 = i > 0 ? pts[i - 1] : pts[i];
      final p1 = pts[i];
      final p2 = pts[i + 1];
      final p3 = i + 2 < pts.length ? pts[i + 2] : p2;

      final cp1 = Offset(
        p1.dx + (p2.dx - p0.dx) / 6.0,
        (p1.dy + (p2.dy - p0.dy) / 6.0).clamp(0.0, size.height),
      );
      final cp2 = Offset(
        p2.dx - (p3.dx - p1.dx) / 6.0,
        (p2.dy - (p3.dy - p1.dy) / 6.0).clamp(0.0, size.height),
      );
      linePath.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p2.dx, p2.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          primaryColor.withValues(alpha: 0.35),
          primaryColor.withValues(alpha: 0.02),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = primaryColor
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(linePath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _CatmullRomAreaPainter oldDelegate) {
    return oldDelegate.buckets != buckets || oldDelegate.isDark != isDark;
  }
}

class _ScreenZenPauseDialog extends StatefulWidget {
  final String appName;
  final int initialSeconds;

  const _ScreenZenPauseDialog({
    required this.appName,
    this.initialSeconds = 5,
  });

  @override
  State<_ScreenZenPauseDialog> createState() => _ScreenZenPauseDialogState();
}

class _ScreenZenPauseDialogState extends State<_ScreenZenPauseDialog> {
  late int _secondsLeft;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _secondsLeft = widget.initialSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_secondsLeft > 1) {
        setState(() => _secondsLeft--);
      } else {
        _timer?.cancel();
        setState(() => _secondsLeft = 0);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark
          ? MizanColors.darkBg.withValues(alpha: 0.96)
          : MizanColors.lightBg.withValues(alpha: 0.98),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 900),
                width: _secondsLeft > 0 ? 100 : 70,
                height: _secondsLeft > 0 ? 100 : 70,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: MizanColors.oliveSagePrimary.withValues(alpha: 0.18),
                  border: Border.all(color: MizanColors.oliveSagePrimary, width: 2),
                ),
                child: Center(
                  child: Text(
                    _secondsLeft > 0 ? '$_secondsLeft' : '✓',
                    style: GoogleFonts.cairo(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      color: MizanColors.oliveSagePrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                _secondsLeft > 0
                    ? l10n.translate('breathe_deeply_title')
                    : l10n.translate('mindful_open_ready', params: {'app': widget.appName}),
                textAlign: TextAlign.center,
                style: GoogleFonts.elMessiri(fontSize: 21, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.translate('screenzen_pause_desc'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 28),
              if (_secondsLeft == 0)
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.translate('proceed_to_app', params: {'app': widget.appName})),
                ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.translate('cancel_return_mizan')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UsageSubTabPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _UsageSubTabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary
              : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _HourlyBarChartPainter extends CustomPainter {
  final List<double> buckets;
  final double avgValue;
  final bool isDark;
  final Color primaryColor;
  final Color accentColor;

  const _HourlyBarChartPainter({
    required this.buckets,
    required this.avgValue,
    required this.isDark,
    required this.primaryColor,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty) return;
    final maxVal = math.max(1.0, buckets.reduce(math.max));
    final count = buckets.length;
    final step = size.width / count;
    final barWidth = math.max(2.5, step * 0.58);

    final gridPaint = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06)
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = size.height * (i / 2);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    for (var i = 0; i < count; i++) {
      final val = buckets[i];
      if (val <= 0) continue;
      final barHeight = ((val / maxVal) * (size.height - 6)).clamp(3.0, size.height);
      final left = i * step + (step - barWidth) / 2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, size.height - barHeight, barWidth, barHeight),
        const Radius.circular(3),
      );
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [primaryColor, accentColor],
        ).createShader(rect.outerRect);
      canvas.drawRRect(rect, paint);
    }

    if (avgValue > 0) {
      final avgY = size.height -
          ((avgValue / maxVal) * (size.height - 6)).clamp(3.0, size.height);
      final dashPaint = Paint()
        ..color = accentColor.withValues(alpha: 0.75)
        ..strokeWidth = 1.2;
      const dashW = 4.0;
      const gapW = 4.0;
      double x = 0;
      while (x < size.width) {
        canvas.drawLine(
          Offset(x, avgY),
          Offset(math.min(x + dashW, size.width), avgY),
          dashPaint,
        );
        x += dashW + gapW;
      }
    }
  }

  @override
  bool shouldRepaint(_HourlyBarChartPainter oldDelegate) =>
      oldDelegate.buckets != buckets ||
      oldDelegate.avgValue != avgValue ||
      oldDelegate.isDark != isDark ||
      oldDelegate.primaryColor != primaryColor;
}
