import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../l10n/app_localizations.dart';
import '../models/app_limit_rule.dart';
import '../models/app_usage_info.dart';
import '../services/permission_service.dart';
import '../services/website_blocker_helper.dart';
import '../services/wellbeing_list_helper.dart';
import '../services/wellbeing_service.dart';
import '../theme/colors.dart';
import '../widgets/limit_rule_widgets.dart';
import 'limit_rule_flow.dart';
import 'strict_block_screen.dart';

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
  bool _hasAccessibilityPerm = false;
  Map<String, AppLimitRule> _rules = {};

  int? _selectedBucketIndex;
  String _limitsSearchQuery = '';
  final TextEditingController _limitsSearchController = TextEditingController();
  bool _limitsShowWebsites = false;
  LimitsSortMode _appsSortMode = LimitsSortMode.byUsage;
  LimitsSortMode _websitesSortMode = LimitsSortMode.byUsage;
  bool _limitsMultiSelectMode = false;
  final Set<String> _selectedGroupPackages = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _appsSortMode = LimitsSortMode.fromKey(
      widget.wellbeingService.loadAppsSortMode(),
    );
    _websitesSortMode = LimitsSortMode.fromKey(
      widget.wellbeingService.loadWebsitesSortMode(),
    );
    WidgetsBinding.instance.addObserver(this);
    _loadAll();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _limitsSearchController.dispose();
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
    final hasAcc = await widget.wellbeingService.hasAccessibilityPermission();
    final rules = widget.wellbeingService.loadLimitRules();
    await widget.wellbeingService.syncAllRulesToNative();
    widget.wellbeingService.preferredFirstWeekday = _deviceFirstWeekday();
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
        _hasAccessibilityPerm = hasAcc;
        _rules = rules;
        _usageApps = rangeRes.apps;
        _excludedApps = rangeRes.excludedApps;
        _chartBuckets = buckets;
        _installedApps = installed;
        _isLoading = false;
      });
    }
  }

  int _deviceFirstWeekday() {
    if (!mounted) return DateTime.sunday;
    final idx = MaterialLocalizations.of(context).firstDayOfWeekIndex;
    return idx == 0 ? DateTime.sunday : idx;
  }

  Future<void> _reloadRange() async {
    widget.wellbeingService.preferredFirstWeekday = _deviceFirstWeekday();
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

  static String _toArabicDigits(String input) {
    const western = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    const arabic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    var out = input;
    for (int i = 0; i < 10; i++) {
      out = out.replaceAll(western[i], arabic[i]);
    }
    return out;
  }

  String _formatMinutes(int minutes, {bool isAr = false}) {
    final safe = minutes < 0 ? 0 : minutes;
    final h = safe ~/ 60;
    final m = safe % 60;
    if (isAr) {
      if (h > 0 && m > 0) {
        return '${_toArabicDigits('$h')} ساعة و${_toArabicDigits('$m')} دقيقة';
      }
      if (h > 0) {
        return '${_toArabicDigits('$h')} ساعة';
      }
      return '${_toArabicDigits('$m')} دقيقة';
    }
    if (h > 0 && m > 0) {
      return '$h hr ${m.toString().padLeft(2, '0')} min';
    }
    if (h > 0) {
      return '$h hr';
    }
    return '$m min';
  }

  String _formatChartDuration(int minutes, {bool isAr = false}) =>
      _formatMinutes(minutes, isAr: isAr);

  String _formatAxisDuration(int minutes) {
    if (minutes <= 0) return '0';
    if (minutes < 60) return '${minutes}m';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }

  String _formatHourLabel(int hour, {bool isAr = false}) {
    final h = hour.clamp(0, 23);
    final h12 = h % 12 == 0 ? 12 : h % 12;
    final period = h < 12 ? (isAr ? 'ص' : 'AM') : (isAr ? 'م' : 'PM');
    return '${h12.toString().padLeft(2, '0')} $period';
  }

  static const List<String> _enMonths = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static const List<String> _arMonths = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];

  String _formatShortDate(DateTime d, bool isAr) {
    final m = isAr ? _arMonths[d.month - 1] : _enMonths[d.month - 1];
    return isAr ? '${d.day} $m' : '$m ${d.day}';
  }

  String _rangeDateLabel(AppLocalizations l10n) {
    final isAr = l10n.locale.languageCode == 'ar';
    final now = DateTime.now();
    if (_selectedRange == 'week') {
      if (_dateOffset == 0) {
        return isAr ? 'هذا الأسبوع' : 'This Week';
      }
      final firstW = _deviceFirstWeekday();
      var start = DateTime(now.year, now.month, now.day);
      while (start.weekday != firstW) {
        start = start.subtract(const Duration(days: 1));
      }
      start = start.add(Duration(days: _dateOffset * 7));
      final end = start.add(const Duration(days: 6));
      return '${_formatShortDate(start, isAr)} – ${_formatShortDate(end, isAr)}';
    }

    if (_dateOffset == 0) {
      return isAr ? 'اليوم' : 'Today';
    }
    if (_dateOffset == -1) {
      return isAr ? 'أمس' : 'Yesterday';
    }
    final target = DateTime(now.year, now.month, now.day).add(
      Duration(days: _dateOffset),
    );
    return _formatShortDate(target, isAr);
  }

  List<String> _weekdayLabels(bool isAr) {
    const enDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const arDays = ['إثن', 'ثلا', 'أرب', 'خمي', 'جمع', 'سبت', 'أحد'];
    final firstW = _deviceFirstWeekday();
    final labels = isAr ? arDays : enDays;
    return List<String>.generate(7, (i) {
      final wd = ((firstW - 1 + i) % 7);
      return labels[wd];
    });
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
                          color: Theme.of(context).colorScheme.primary,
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
                      color: Theme.of(context).colorScheme.primary,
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
    final allGranted = _hasAccessibilityPerm &&
        _hasUsagePerm &&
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
          if (!_hasAccessibilityPerm) ...[
            const SizedBox(height: 8),
            _buildPermissionRow(
              title: l10n.translate('perm_accessibility_title'),
              granted: false,
              onTap: () => widget.wellbeingService.requestAccessibilityPermission(),
              l10n: l10n,
              isDark: isDark,
            ),
          ],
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
          indicatorColor: Theme.of(context).colorScheme.primary,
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
    final filteredUsageApps = _usageApps
        .where((a) => a.usedMinutesToday > 0 || a.usedSecondsToday > 0)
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
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(
                        color: isDark
                            ? MizanColors.borderDark
                            : MizanColors.borderLight,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Total screen time (left) + compact Period Navigator < label > (top-right)
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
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
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        _formatMinutes(totalMinutes, isAr: isAr),
                                        maxLines: 1,
                                        softWrap: false,
                                        style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        isAr
                                            ? 'إجمالي وقت الشاشة'
                                            : 'Total Screen Time',
                                        maxLines: 1,
                                        softWrap: false,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHighest
                                      .withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: isDark
                                        ? MizanColors.borderDark
                                        : MizanColors.borderLight,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 24,
                                      height: 26,
                                      child: IconButton(
                                        key: const Key('wellbeing_prev_period_btn'),
                                        padding: EdgeInsets.zero,
                                        iconSize: 16,
                                        tooltip:
                                            isAr ? 'الفترة السابقة' : 'Previous',
                                        icon: const Icon(
                                          Icons.chevron_left_rounded,
                                        ),
                                        onPressed: () {
                                          setState(() {
                                            _dateOffset--;
                                            _selectedBucketIndex = null;
                                          });
                                          _reloadRange();
                                        },
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      key: const Key(
                                        'wellbeing_period_selector',
                                      ),
                                      initialValue: _selectedRange,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      onSelected: (val) {
                                        setState(() {
                                          _selectedRange = val;
                                          _dateOffset = 0;
                                          _selectedBucketIndex = null;
                                        });
                                        _reloadRange();
                                      },
                                      itemBuilder: (_) => [
                                        PopupMenuItem(
                                          value: 'day',
                                          child: Text(isAr ? 'يوم' : 'Day'),
                                        ),
                                        PopupMenuItem(
                                          value: 'week',
                                          child: Text(isAr ? 'أسبوع' : 'Week'),
                                        ),
                                      ],
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 82,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 3,
                                            vertical: 3,
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              _rangeDateLabel(l10n),
                                              maxLines: 1,
                                              softWrap: false,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 24,
                                      height: 26,
                                      child: IconButton(
                                        key: const Key('wellbeing_next_period_btn'),
                                        padding: EdgeInsets.zero,
                                        iconSize: 16,
                                        tooltip: isAr ? 'الفترة التالية' : 'Next',
                                        icon: Icon(
                                          Icons.chevron_right_rounded,
                                          color: _dateOffset < 0
                                              ? null
                                              : scheme.outline
                                                  .withValues(alpha: 0.4),
                                        ),
                                        onPressed: _dateOffset < 0
                                            ? () {
                                                setState(() {
                                                  _dateOffset++;
                                                  _selectedBucketIndex = null;
                                                });
                                                _reloadRange();
                                              }
                                            : null,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_selectedBucketIndex != null &&
                            _selectedBucketIndex! < _chartBuckets.length) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                _selectedRange == 'week' &&
                                        _chartBuckets.length == 7
                                    ? '${_weekdayLabels(isAr)[_selectedBucketIndex!]} · ${_formatChartDuration(_chartBuckets[_selectedBucketIndex!].round(), isAr: isAr)}'
                                    : '${_formatChartDuration(_chartBuckets[_selectedBucketIndex!].round(), isAr: isAr)} · ${_formatHourLabel(_selectedBucketIndex!, isAr: isAr)}',
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.primary,
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Builder(
                          builder: (context) {
                            final isWeek = _selectedRange == 'week' &&
                                _chartBuckets.length == 7;
                            final scaleMaxMins = isWeek
                                ? math.max(
                                    60.0,
                                    ((maxBucket / 60).ceil()) * 60.0,
                                  )
                                : 60.0;
                            final topLabel =
                                _formatAxisDuration(scaleMaxMins.round());
                            final midLabel = _formatAxisDuration(
                              (scaleMaxMins / 2).round(),
                            );
                            return Directionality(
                              textDirection: TextDirection.ltr,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: SizedBox(
                                      height: 136,
                                      child: LayoutBuilder(
                                        builder: (ctx, constraints) {
                                          void selectAt(double dx) {
                                            if (_chartBuckets.isEmpty ||
                                                constraints.maxWidth <= 0) {
                                              return;
                                            }
                                            final idx = ((dx /
                                                        constraints.maxWidth) *
                                                    _chartBuckets.length)
                                                .floor()
                                                .clamp(
                                                  0,
                                                  _chartBuckets.length - 1,
                                                );
                                            if (_selectedBucketIndex != idx) {
                                              setState(
                                                () =>
                                                    _selectedBucketIndex = idx,
                                              );
                                            }
                                          }

                                          return GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTapDown: (d) =>
                                                selectAt(d.localPosition.dx),
                                            onHorizontalDragUpdate: (d) =>
                                                selectAt(d.localPosition.dx),
                                            child: CustomPaint(
                                              size: Size(
                                                constraints.maxWidth,
                                                136,
                                              ),
                                              painter: _HourlyBarChartPainter(
                                                buckets: _chartBuckets,
                                                maxValue: scaleMaxMins,
                                                avgValue: avgBucket,
                                                selectedIndex:
                                                    _selectedBucketIndex,
                                                isDark: isDark,
                                                primaryColor: scheme.primary,
                                                accentColor: scheme.secondary,
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    height: 136,
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          topLabel,
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                        Text(
                                          midLabel,
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                        Text(
                                          '0',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 6),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: _selectedRange == 'week' &&
                                  _chartBuckets.length == 7
                              ? Padding(
                                  padding: const EdgeInsets.only(right: 26),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceAround,
                                    children: _weekdayLabels(isAr)
                                        .map(
                                          (d) => Text(
                                            d,
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                )
                              : Padding(
                                  padding: const EdgeInsets.only(right: 26),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: const [
                                      Text('12 AM', style: TextStyle(fontSize: 9.5)),
                                      Text('04 AM', style: TextStyle(fontSize: 9.5)),
                                      Text('08 AM', style: TextStyle(fontSize: 9.5)),
                                      Text('12 PM', style: TextStyle(fontSize: 9.5)),
                                      Text('04 PM', style: TextStyle(fontSize: 9.5)),
                                      Text('08 PM', style: TextStyle(fontSize: 9.5)),
                                    ],
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    isAr ? 'نظرة عامة على الاستخدام' : 'Usage Overview',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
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
                                        app.launchCount > 0
                                            ? (isAr
                                                ? '${app.appName} · ${app.launchCount} فتح'
                                                : '${app.appName} · ${app.launchCount} launches')
                                            : app.appName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13.8,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 120,
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: AlignmentDirectional.centerEnd,
                                        child: Text(
                                          _formatMinutes(
                                            app.usedMinutesToday,
                                            isAr: isAr,
                                          ),
                                          maxLines: 1,
                                          softWrap: false,
                                          style: const TextStyle(
                                            fontSize: 12.8,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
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

  Future<void> _openCreateOrEditRule(AppUsageInfo app, {AppLimitRule? existing}) async {
    final isFirstRule = _rules.isEmpty && existing == null;
    final result = await Navigator.of(context).push<AppLimitRule>(
      MaterialPageRoute(
        builder: (_) => LimitRuleFlowScreen(app: app, existingRule: existing),
      ),
    );
    if (result == null) return;
    await widget.wellbeingService.saveLimitRule(result, appName: app.appName);
    await _loadAll();
    if (isFirstRule &&
        widget.wellbeingService.isAndroidNative &&
        !_hasAccessibilityPerm &&
        mounted) {
      await _showAccessibilityExplanationSheet();
    }
  }

  Future<void> _showAccessibilityExplanationSheet() async {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: scheme.primary.withValues(alpha: 0.14),
                  child: Icon(Icons.accessibility_new_rounded, color: scheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isAr ? 'حماية فورية عبر خدمة الوصول' : 'Instant Detection via Accessibility',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              isAr
                  ? 'تُستخدم خدمة الوصول فقط لمعرفة التطبيق المفتوح حالياً لتطبيق قواعدك فوراً. لا يقرأ التطبيق محتوى الشاشة أبداً، وجميع البيانات تبقى على جهازك.'
                  : 'Accessibility is used ONLY to detect which app is currently open so rules trigger instantly. Mizan never reads screen content, and all data stays on your device.',
              style: TextStyle(fontSize: 13.5, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(shape: const StadiumBorder()),
              onPressed: () {
                Navigator.of(ctx).pop();
                widget.wellbeingService.requestAccessibilityPermission();
              },
              child: Text(isAr ? 'فتح إعدادات الوصول' : 'Open Accessibility Settings'),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(isAr ? 'تخطّي الآن (استخدام الاستطلاع)' : 'Skip for now (use polling fallback)'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPausePickerSheet({
    required String title,
    required Future<void> Function(int pausedUntilMs) onTimedPause,
    required Future<void> Function() onIndefinitePause,
  }) async {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.locale.languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    int hours = 0;
    int minutes = 30;
    String? errorMsg;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final totalMinutes = hours * 60 + minutes;
          final durLabel = formatCompactDurationMinutes(
            totalMinutes > 0 ? totalMinutes : 1,
            isAr: isAr,
          );
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                RuleWheelPickerRow(
                  columns: [
                    WheelSpec(
                      min: 0,
                      max: 23,
                      value: hours,
                      unit: l10n.translate('limit_unit_hr'),
                      onChanged: (v) => setSheetState(() {
                        hours = v;
                        errorMsg = null;
                      }),
                    ),
                    WheelSpec(
                      min: 0,
                      max: 59,
                      value: minutes,
                      unit: l10n.translate('limit_unit_min'),
                      onChanged: (v) => setSheetState(() {
                        minutes = v;
                        errorMsg = null;
                      }),
                    ),
                  ],
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMsg!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.error,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const Key('pause_for_duration_btn'),
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  icon: const Icon(Icons.timer_outlined, size: 18),
                  label: Text(
                    l10n.translate(
                      'wellbeing_pause_duration_btn',
                      params: {'duration': durLabel},
                    ),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onPressed: () async {
                    if (totalMinutes <= 0) {
                      setSheetState(() {
                        errorMsg = l10n.translate('wellbeing_pause_duration_required');
                      });
                      return;
                    }
                    final untilMs = DateTime.now().millisecondsSinceEpoch +
                        totalMinutes * 60 * 1000;
                    Navigator.of(ctx).pop();
                    await onTimedPause(untilMs);
                    await _loadAll();
                  },
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('pause_indefinite_btn'),
                  style: OutlinedButton.styleFrom(
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  icon: const Icon(Icons.pause_circle_outline_rounded, size: 18),
                  label: Text(
                    l10n.translate('wellbeing_pause_indefinite_btn'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    await onIndefinitePause();
                    await _loadAll();
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showManageRuleSheet(AppUsageInfo app, AppLimitRule rule) async {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final isPaused = rule.isPausedAt(nowMs);

    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.edit_rounded, color: scheme.primary),
              title: Text(l10n.translate('wellbeing_edit_rule')),
              onTap: () {
                Navigator.of(ctx).pop();
                _openCreateOrEditRule(app, existing: rule);
              },
            ),
            if (isPaused)
              ListTile(
                leading: Icon(
                  Icons.play_circle_outline_rounded,
                  color: scheme.primary,
                ),
                title: Text(l10n.translate('wellbeing_enable_now')),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await widget.wellbeingService.resumeLimitRule(app.packageName);
                  await _loadAll();
                },
              ),
            ListTile(
              leading: const Icon(Icons.pause_circle_outline_rounded),
              title: Text(l10n.translate('wellbeing_pause_rule')),
              onTap: () {
                Navigator.of(ctx).pop();
                _showPausePickerSheet(
                  title: l10n.translate('wellbeing_pause_title'),
                  onTimedPause: (untilMs) => widget.wellbeingService
                      .pauseLimitRule(app.packageName, pausedUntilMs: untilMs),
                  onIndefinitePause: () => widget.wellbeingService
                      .pauseLimitRule(app.packageName, indefinitely: true),
                );
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: scheme.error),
              title: Text(
                l10n.translate('wellbeing_delete_rule'),
                style: TextStyle(color: scheme.error),
              ),
              onTap: () async {
                Navigator.of(ctx).pop();
                await widget.wellbeingService.deleteLimitRule(app.packageName);
                await _loadAll();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showGroupAppsSheet(
    WellbeingRuleGroup group,
    Map<String, AppUsageInfo> usageByPkg,
    bool isDark,
  ) async {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.locale.languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final rule = group.representativeRule;
    final isPaused = rule.isPausedAt(nowMs);
    final pauseLabel = formatRulePauseStatus(rule, l10n, nowMs);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.62,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (ctx, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.layers_rounded,
                          color: scheme.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.translate(
                                'wellbeing_group_apps_sheet_title',
                                params: {'number': '${group.groupNumber}'},
                              ),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              pauseLabel ?? rule.summaryText(isAr: isAr),
                              style: TextStyle(
                                fontSize: 12,
                                color: isPaused
                                    ? scheme.tertiary
                                    : scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (isPaused)
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.play_arrow_rounded, size: 17),
                          label: Text(l10n.translate('wellbeing_enable_now')),
                          onPressed: () async {
                            Navigator.of(ctx).pop();
                            await widget.wellbeingService
                                .resumeGroupRules(group.groupId);
                            await _loadAll();
                          },
                        ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.pause_rounded, size: 17),
                        label: Text(l10n.translate('wellbeing_pause_rule')),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _showPausePickerSheet(
                            title: l10n.translate('wellbeing_pause_title'),
                            onTimedPause: (untilMs) => widget.wellbeingService
                                .pauseGroupRules(
                              group.groupId,
                              pausedUntilMs: untilMs,
                            ),
                            onIndefinitePause: () => widget.wellbeingService
                                .pauseGroupRules(
                              group.groupId,
                              indefinitely: true,
                            ),
                          );
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.edit_rounded, size: 17),
                        label: Text(l10n.translate('wellbeing_edit_rule')),
                        onPressed: () async {
                          Navigator.of(ctx).pop();
                          final updated = await Navigator.of(context)
                              .push<AppLimitRule>(
                            MaterialPageRoute(
                              builder: (_) => LimitRuleFlowScreen(
                                app: group.apps.first,
                                existingRule: rule,
                                groupApps: group.apps,
                              ),
                            ),
                          );
                          if (updated == null) return;
                          for (final app in group.apps) {
                            await widget.wellbeingService.saveLimitRule(
                              updated.copyWith(
                                packageName: app.packageName,
                                groupId: group.groupId,
                                groupNumber: group.groupNumber,
                              ),
                              appName: app.appName,
                            );
                          }
                          await _loadAll();
                        },
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: scheme.error,
                        ),
                        icon: const Icon(Icons.delete_outline_rounded, size: 17),
                        label: Text(l10n.translate('wellbeing_delete_rule')),
                        onPressed: () async {
                          Navigator.of(ctx).pop();
                          await widget.wellbeingService
                              .deleteGroupRules(group.groupId);
                          await _loadAll();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                itemCount: group.apps.length,
                itemBuilder: (ctx, i) {
                  final app = group.apps[i];
                  final usage = usageByPkg[app.packageName];
                  final spentMinutes =
                      usage?.usedMinutesToday ?? app.usedMinutesToday;
                  final launches = usage?.launchCount ?? app.launchCount;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 7),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          _buildAppAvatar(app, isDark),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  app.appName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  l10n.translate(
                                    'wellbeing_spent_launches',
                                    params: {
                                      'time': _formatMinutes(spentMinutes),
                                      'launches': '$launches',
                                    },
                                  ),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openGroupRuleFlow() async {
    final selectedApps = _installedApps
        .where((a) => _selectedGroupPackages.contains(a.packageName))
        .toList();
    if (selectedApps.isEmpty) return;
    if (selectedApps.length == 1) {
      final app = selectedApps.first;
      setState(() {
        _limitsMultiSelectMode = false;
        _selectedGroupPackages.clear();
      });
      await _openCreateOrEditRule(app, existing: _rules[app.packageName]);
      return;
    }
    final template = await Navigator.of(context).push<AppLimitRule>(
      MaterialPageRoute(
        builder: (_) => LimitRuleFlowScreen(
          app: selectedApps.first,
          groupApps: selectedApps,
        ),
      ),
    );
    if (template == null) return;
    final hadRulesBefore = _rules.isNotEmpty;
    final groupNum = await widget.wellbeingService.allocateGroupNumber();
    final groupId = template.groupId ??
        'grp_${DateTime.now().millisecondsSinceEpoch}';
    for (final app in selectedApps) {
      await widget.wellbeingService.saveLimitRule(
        template.copyWith(
          packageName: app.packageName,
          groupId: groupId,
          groupNumber: groupNum,
        ),
        appName: app.appName,
      );
    }
    if (!mounted) return;
    setState(() {
      _limitsMultiSelectMode = false;
      _selectedGroupPackages.clear();
      _rules = widget.wellbeingService.loadLimitRules();
    });
    if (!hadRulesBefore &&
        widget.wellbeingService.isAndroidNative &&
        !_hasAccessibilityPerm) {
      await _showAccessibilityExplanationSheet();
    }
  }

  IconData _ruleMethodIcon(LimitMethod method) {
    switch (method) {
      case LimitMethod.useLimit:
      case LimitMethod.launchCount:
        return Icons.alarm_rounded;
      case LimitMethod.waitTimer:
        return Icons.hourglass_bottom_rounded;
      case LimitMethod.mindfulPause:
        return Icons.spa_rounded;
      case LimitMethod.specificIntervals:
        return Icons.date_range_rounded;
      case LimitMethod.quickBlock:
        return Icons.av_timer_rounded;
    }
  }

  Widget _buildGroupCard(
    WellbeingRuleGroup group,
    Map<String, AppUsageInfo> usageByPkg,
    AppLocalizations l10n,
    bool isDark,
  ) {
    final isAr = l10n.locale.languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final rule = group.representativeRule;
    final isPaused = rule.isPausedAt(nowMs);
    final pauseLabel = formatRulePauseStatus(rule, l10n, nowMs);

    final String? timeLimitText = rule.method == LimitMethod.useLimit
        ? l10n.translate(
            'wellbeing_time_limit_badge',
            params: {
              'time': formatCompactDurationMinutes(
                rule.allowedMinutes,
                isAr: isAr,
              ),
            },
          )
        : null;
    final String? launchLimitText = rule.method == LimitMethod.launchCount
        ? l10n.translate(
            'wellbeing_launch_limit_badge',
            params: {'count': '${rule.allowedLaunches}'},
          )
        : null;

    return Card(
      key: Key('wellbeing_group_card_${group.groupNumber}'),
      margin: const EdgeInsets.only(bottom: 7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _showGroupAppsSheet(group, usageByPkg, isDark),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isPaused
                          ? scheme.outline.withValues(alpha: 0.25)
                          : scheme.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.layers_rounded,
                      color: isPaused ? scheme.onSurfaceVariant : scheme.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              l10n.translate(
                                'wellbeing_group_title',
                                params: {'number': '${group.groupNumber}'},
                              ),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '· ${l10n.translate('wellbeing_group_apps_count', params: {'count': '${group.apps.length}'})}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        if (timeLimitText != null || launchLimitText != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            [timeLimitText, launchLimitText]
                                .whereType<String>()
                                .join(' · '),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (isPaused)
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () async {
                        await widget.wellbeingService
                            .resumeGroupRules(group.groupId);
                        await _loadAll();
                      },
                      child: Text(
                        l10n.translate('wellbeing_enable_now'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  else
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.pause_circle_outline_rounded,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                      tooltip: l10n.translate('wellbeing_pause_rule'),
                      onPressed: () => _showPausePickerSheet(
                        title: l10n.translate('wellbeing_pause_title'),
                        onTimedPause: (untilMs) => widget.wellbeingService
                            .pauseGroupRules(
                          group.groupId,
                          pausedUntilMs: untilMs,
                        ),
                        onIndefinitePause: () => widget.wellbeingService
                            .pauseGroupRules(
                          group.groupId,
                          indefinitely: true,
                        ),
                      ),
                    ),
                  Icon(
                    Directionality.of(context) == TextDirection.rtl
                        ? Icons.chevron_left_rounded
                        : Icons.chevron_right_rounded,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              const Divider(height: 12),
              Row(
                children: [
                  Icon(
                    isPaused
                        ? Icons.pause_circle_filled_rounded
                        : _ruleMethodIcon(rule.method),
                    size: 15,
                    color: isPaused ? scheme.tertiary : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      pauseLabel ?? rule.summaryText(isAr: isAr),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isPaused
                            ? scheme.tertiary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppLimitRow(
    AppUsageInfo app,
    Map<String, AppUsageInfo> usageByPkg,
    AppLocalizations l10n,
    bool isDark,
  ) {
    final isAr = l10n.locale.languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final usage = usageByPkg[app.packageName];
    final spentMinutes = usage?.usedMinutesToday ?? app.usedMinutesToday;
    final launches = usage?.launchCount ?? app.launchCount;
    final rule = _rules[app.packageName];
    final isPaused = rule != null && rule.isPausedAt(nowMs);
    final pauseLabel =
        rule != null ? formatRulePauseStatus(rule, l10n, nowMs) : null;

    final Color lockBg;
    final Color lockFg;
    final IconData lockIcon;
    if (rule == null) {
      lockBg = scheme.surfaceContainerHighest.withValues(alpha: 0.7);
      lockFg = scheme.onSurface;
      lockIcon = Icons.lock_open_rounded;
    } else if (!isPaused) {
      lockBg = scheme.error;
      lockFg = scheme.onError;
      lockIcon = Icons.lock_rounded;
    } else {
      lockBg = scheme.outline.withValues(alpha: 0.35);
      lockFg = scheme.onSurfaceVariant;
      lockIcon = Icons.pause_rounded;
    }

    final isSelectedForGroup = _selectedGroupPackages.contains(app.packageName);
    void toggleGroupSelection() {
      setState(() {
        if (isSelectedForGroup) {
          _selectedGroupPackages.remove(app.packageName);
          if (_selectedGroupPackages.isEmpty) {
            _limitsMultiSelectMode = false;
          }
        } else {
          _selectedGroupPackages.add(app.packageName);
        }
      });
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: _limitsMultiSelectMode && isSelectedForGroup
            ? BorderSide(color: scheme.primary, width: 1.8)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onLongPress: () {
          setState(() {
            _limitsMultiSelectMode = true;
            _selectedGroupPackages.add(app.packageName);
          });
        },
        onTap: () {
          if (_limitsMultiSelectMode) {
            toggleGroupSelection();
          } else if (rule == null) {
            _openCreateOrEditRule(app);
          } else {
            _showManageRuleSheet(app, rule);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            children: [
              Row(
                children: [
                  _buildAppAvatar(app, isDark),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          app.appName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          l10n.translate(
                            'wellbeing_spent_launches',
                            params: {
                              'time': _formatMinutes(spentMinutes),
                              'launches': '$launches',
                            },
                          ),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (!_limitsMultiSelectMode && isPaused)
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () async {
                        await widget.wellbeingService
                            .resumeLimitRule(app.packageName);
                        await _loadAll();
                      },
                      child: Text(
                        l10n.translate('wellbeing_enable_now'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      if (_limitsMultiSelectMode) {
                        toggleGroupSelection();
                      } else if (rule == null) {
                        _openCreateOrEditRule(app);
                      } else {
                        _showManageRuleSheet(app, rule);
                      }
                    },
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: _limitsMultiSelectMode
                            ? (isSelectedForGroup
                                ? scheme.primary
                                : scheme.surfaceContainerHighest
                                    .withValues(alpha: 0.7))
                            : lockBg,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _limitsMultiSelectMode
                            ? (isSelectedForGroup
                                ? Icons.check_rounded
                                : Icons.add_rounded)
                            : lockIcon,
                        color: _limitsMultiSelectMode
                            ? (isSelectedForGroup
                                ? scheme.onPrimary
                                : scheme.onSurfaceVariant)
                            : lockFg,
                        size: 17,
                      ),
                    ),
                  ),
                ],
              ),
              if (rule != null) ...[
                const Divider(height: 12),
                Row(
                  children: [
                    Icon(
                      isPaused
                          ? Icons.pause_circle_filled_rounded
                          : _ruleMethodIcon(rule.method),
                      size: 15,
                      color:
                          isPaused ? scheme.tertiary : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        pauseLabel ?? rule.summaryText(isAr: isAr),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isPaused ? scheme.tertiary : null,
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                      onSelected: (val) async {
                        if (val == 'enable') {
                          await widget.wellbeingService
                              .resumeLimitRule(app.packageName);
                          await _loadAll();
                        } else if (val == 'pause') {
                          await _showPausePickerSheet(
                            title: l10n.translate('wellbeing_pause_title'),
                            onTimedPause: (untilMs) => widget.wellbeingService
                                .pauseLimitRule(
                              app.packageName,
                              pausedUntilMs: untilMs,
                            ),
                            onIndefinitePause: () => widget.wellbeingService
                                .pauseLimitRule(
                              app.packageName,
                              indefinitely: true,
                            ),
                          );
                        } else if (val == 'edit') {
                          await _openCreateOrEditRule(app, existing: rule);
                        } else if (val == 'delete') {
                          await widget.wellbeingService
                              .deleteLimitRule(app.packageName);
                          await _loadAll();
                        }
                      },
                      itemBuilder: (_) => [
                        if (isPaused)
                          PopupMenuItem(
                            value: 'enable',
                            child: Text(l10n.translate('wellbeing_enable_now')),
                          ),
                        PopupMenuItem(
                          value: 'pause',
                          child: Text(l10n.translate('wellbeing_pause_rule')),
                        ),
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(l10n.translate('wellbeing_edit_rule')),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            l10n.translate('wellbeing_delete_rule'),
                            style: TextStyle(color: scheme.error),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _limitsSortLabel(LimitsSortMode mode, AppLocalizations l10n) {
    switch (mode) {
      case LimitsSortMode.byUsage:
        return l10n.translate('limits_sort_usage');
      case LimitsSortMode.blockedFirst:
        return l10n.translate('limits_sort_blocked');
      case LimitsSortMode.byName:
        return l10n.translate('limits_sort_name');
    }
  }

  Future<void> _openStrictBlockScreen() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StrictBlockScreen(
          wellbeingService: widget.wellbeingService,
          installedApps: _installedApps,
        ),
      ),
    );
    if (mounted) {
      await _loadAll();
    }
  }

  Future<void> _openWebsiteRuleFlow(String domain) async {
    final l10n = AppLocalizations.of(context);
    if (widget.wellbeingService.isStrictBlockActive()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.translate('strict_block_locked_hint'))),
      );
      return;
    }
    final key = websiteRuleKey(domain);
    final webApp = AppUsageInfo(
      packageName: key,
      appName: domain,
      icon: Icons.language_rounded,
      usedMinutesToday: 0,
    );
    final saved = await Navigator.of(context).push<AppLimitRule>(
      MaterialPageRoute(
        builder: (_) => LimitRuleFlowScreen(
          app: webApp,
          existingRule: _rules[key],
        ),
      ),
    );
    if (saved != null && mounted) {
      await widget.wellbeingService.saveLimitRule(saved, appName: domain);
      _limitsSearchController.clear();
      setState(() => _limitsSearchQuery = '');
      await _loadAll();
    }
  }

  Widget _buildWebsiteRuleRow(
    AppLimitRule rule,
    AppLocalizations l10n,
    ColorScheme scheme,
    bool strictLocked,
  ) {
    final domain = websiteDomainFromKey(rule.packageName);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final isPaused = rule.isPausedAt(nowMs);
    final isStrictTarget =
        widget.wellbeingService.isTargetLockedByStrictBlock(rule.packageName);

    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isStrictTarget || !isPaused
              ? scheme.primary.withValues(alpha: 0.35)
              : scheme.outline,
        ),
      ),
      child: ListTile(
        dense: true,
        onTap: strictLocked ? null : () => _openWebsiteRuleFlow(domain),
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(Icons.language_rounded, color: scheme.primary, size: 20),
        ),
        title: Text(
          domain,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          (isPaused ? formatRulePauseStatus(rule, l10n, nowMs) : null) ??
              rule.summaryText(isAr: l10n.locale.languageCode == 'ar'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
        ),
        trailing: strictLocked
            ? Icon(Icons.lock_rounded, size: 18, color: scheme.primary)
            : PopupMenuButton<String>(
                onSelected: (action) async {
                  if (action == 'edit') {
                    await _openWebsiteRuleFlow(domain);
                  } else if (action == 'delete') {
                    await widget.wellbeingService.deleteLimitRule(rule.packageName);
                    await _loadAll();
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(l10n.translate('wellbeing_edit_rule')),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      l10n.translate('wellbeing_delete_rule'),
                      style: TextStyle(color: scheme.error),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildLimitsTab(AppLocalizations l10n, bool isDark) {
    final isAr = l10n.locale.languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    final usageByPkg = {for (final u in _usageApps) u.packageName: u};
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final strictActive = widget.wellbeingService.isStrictBlockActive(nowMs: nowMs);
    final hasAnyActiveRules =
        _rules.values.any((r) => !r.isPausedAt(nowMs)) || strictActive;
    final protectionBroken = widget.wellbeingService.isAndroidNative &&
        hasAnyActiveRules &&
        !_hasAccessibilityPerm;

    final query = _limitsSearchQuery.trim().toLowerCase();
    final activeSortMode = _limitsShowWebsites ? _websitesSortMode : _appsSortMode;

    // App list with selected sort mode + search filter
    final mergedInstalled = _installedApps.map((a) {
      final u = usageByPkg[a.packageName];
      if (u == null) return a;
      return AppUsageInfo(
        packageName: a.packageName,
        appName: a.appName,
        icon: a.icon,
        iconBytes: a.iconBytes ?? u.iconBytes,
        usedMinutesToday: u.usedMinutesToday,
        usedSecondsToday: u.usedSecondsToday,
        launchCount: u.launchCount,
      );
    }).toList();

    final appRulesOnly = Map<String, AppLimitRule>.fromEntries(
      _rules.entries.where((e) => !isWebsiteRuleKey(e.key)),
    );

    final sortedApps = sortAppsByLimitsMode(
      mergedInstalled,
      appRulesOnly,
      _appsSortMode,
    ).where((app) {
      if (query.isEmpty) return true;
      return app.appName.toLowerCase().contains(query) ||
          app.packageName.toLowerCase().contains(query);
    }).toList();

    final blockedPartition = partitionBlockedItems(
      installedApps: _installedApps,
      rules: appRulesOnly,
      usageByPkg: usageByPkg,
      searchQuery: _limitsSearchQuery,
    );

    final websiteRules = sortWebsitesByLimitsMode(
      _rules.values.where((r) => isWebsiteRuleKey(r.packageName)).toList(),
      _websitesSortMode,
    ).where((r) {
      if (query.isEmpty) return true;
      return websiteDomainFromKey(r.packageName).contains(query);
    }).toList();

    final parsedWebsiteDomain =
        _limitsShowWebsites ? extractNormalizedDomain(_limitsSearchQuery) : null;

    return PopScope(
      canPop: !_limitsMultiSelectMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _limitsMultiSelectMode) {
          setState(() {
            _limitsMultiSelectMode = false;
            _selectedGroupPackages.clear();
          });
        }
      },
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.wellbeingService.isAndroidNative)
                    _buildPermissionsCard(l10n, isDark),
                  if (widget.wellbeingService.isAndroidNative)
                    Container(
                      key: const Key('blocking_engine_status_card'),
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: _hasAccessibilityPerm
                            ? (isDark
                                    ? MizanColors.oliveSageDark
                                    : MizanColors.oliveSagePrimary)
                                .withValues(alpha: 0.14)
                            : scheme.errorContainer.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _hasAccessibilityPerm
                              ? (isDark
                                      ? MizanColors.oliveSageDark
                                      : MizanColors.oliveSagePrimary)
                                  .withValues(alpha: 0.45)
                              : scheme.error.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _hasAccessibilityPerm
                                ? Icons.verified_user_rounded
                                : Icons.gpp_bad_rounded,
                            color: _hasAccessibilityPerm
                                ? (isDark
                                    ? MizanColors.oliveSageDark
                                    : MizanColors.oliveSagePrimary)
                                : scheme.error,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              l10n.translate(
                                _hasAccessibilityPerm
                                    ? 'blocking_status_active'
                                    : 'blocking_status_inactive',
                              ),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: _hasAccessibilityPerm
                                ? () => widget.wellbeingService.triggerShieldOverlay(
                                      'com.test.preview',
                                      l10n.translate('blocking_test_title'),
                                      ProtectionMode.strictBlock,
                                    )
                                : () => widget.wellbeingService
                                    .requestAccessibilityPermission(),
                            child: Text(
                              l10n.translate(
                                _hasAccessibilityPerm
                                    ? 'blocking_status_test_btn'
                                    : 'blocking_status_enable_btn',
                              ),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (strictActive)
                    Container(
                      key: const Key('strict_block_active_banner'),
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.lock_rounded, color: scheme.primary, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l10n.translate('strict_block_locked_hint'),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (protectionBroken)
                    Container(
                      key: const Key('protection_off_banner'),
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, color: scheme.error),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isAr
                                  ? 'خدمة الوصول مطلوبة لتشغيل حظر التطبيقات والمواقع بدون إشعار مستمر.'
                                  : 'Accessibility is required to run app & website blocking.',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              shape: const StadiumBorder(),
                            ),
                            onPressed: _showAccessibilityExplanationSheet,
                            child: Text(isAr ? 'إصلاح' : 'Fix'),
                          ),
                        ],
                      ),
                    ),

                  // Top Row: (a) Apps | Websites selector + (c) Strict Block button
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: scheme.outline),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  key: const Key('limits_selector_apps'),
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () =>
                                      setState(() => _limitsShowWebsites = false),
                                  child: Container(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    decoration: BoxDecoration(
                                      color: !_limitsShowWebsites
                                          ? scheme.primary
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      l10n.translate('limits_apps'),
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: !_limitsShowWebsites
                                            ? scheme.onPrimary
                                            : scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: InkWell(
                                  key: const Key('limits_selector_websites'),
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () =>
                                      setState(() => _limitsShowWebsites = true),
                                  child: Container(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    decoration: BoxDecoration(
                                      color: _limitsShowWebsites
                                          ? scheme.primary
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      l10n.translate('limits_websites'),
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: _limitsShowWebsites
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
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        key: const Key('limits_strict_block_btn'),
                        onPressed: _openStrictBlockScreen,
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        icon: Icon(
                          strictActive
                              ? Icons.lock_clock_rounded
                              : Icons.lock_outline_rounded,
                          size: 16,
                        ),
                        label: Text(
                          l10n.translate('strict_block_title'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Second Row: Stay Focused style Search field + (b) Sort dropdown (up/down chevron)
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 42,
                          child: TextField(
                            key: const Key('limits_search_field'),
                            controller: _limitsSearchController,
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText: _limitsShowWebsites
                                  ? l10n.translate('limits_search_websites')
                                  : l10n.translate('limits_search_apps'),
                              prefixIcon:
                                  const Icon(Icons.search_rounded, size: 19),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 0,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(13),
                                borderSide: BorderSide(color: scheme.outline),
                              ),
                            ),
                            onChanged: (v) =>
                                setState(() => _limitsSearchQuery = v),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<LimitsSortMode>(
                        key: const Key('limits_sort_dropdown'),
                        onSelected: (mode) {
                          setState(() {
                            if (_limitsShowWebsites) {
                              _websitesSortMode = mode;
                            } else {
                              _appsSortMode = mode;
                            }
                          });
                          if (_limitsShowWebsites) {
                            widget.wellbeingService.saveWebsitesSortMode(mode.name);
                          } else {
                            widget.wellbeingService.saveAppsSortMode(mode.name);
                          }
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
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: scheme.outline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _limitsSortLabel(activeSortMode, l10n),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 2),
                              const Icon(Icons.unfold_more_rounded, size: 17),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),

                  if (_limitsShowWebsites && parsedWebsiteDomain != null) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: const Key('website_add_url_btn'),
                        onPressed: () =>
                            _openWebsiteRuleFlow(parsedWebsiteDomain),
                        icon: const Icon(Icons.add_link_rounded, size: 18),
                        label: Text(
                          '${l10n.translate('website_add_btn')}: $parsedWebsiteDomain',
                        ),
                      ),
                    ),
                  ],

                  if (_limitsMultiSelectMode) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            key: const Key('limits_multi_apply_btn'),
                            style: FilledButton.styleFrom(
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                            ),
                            icon: const Icon(Icons.layers_rounded, size: 18),
                            label: Text(
                              l10n.translate(
                                'limit_multi_apply',
                                params: {
                                  'count': '${_selectedGroupPackages.length}'
                                },
                              ),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            onPressed: _selectedGroupPackages.isEmpty
                                ? null
                                : _openGroupRuleFlow,
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          key: const Key('limits_multi_cancel_btn'),
                          onPressed: () {
                            setState(() {
                              _limitsMultiSelectMode = false;
                              _selectedGroupPackages.clear();
                            });
                          },
                          child: Text(l10n.translate('limit_multi_cancel')),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (_limitsShowWebsites) ...[
            if (websiteRules.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 28, 16, 28),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: Text(
                      l10n.translate('website_empty_hint'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.builder(
                  itemCount: websiteRules.length,
                  itemBuilder: (context, index) => _buildWebsiteRuleRow(
                    websiteRules[index],
                    l10n,
                    scheme,
                    strictActive,
                  ),
                ),
              ),
          ] else ...[
            if (_appsSortMode == LimitsSortMode.blockedFirst &&
                blockedPartition.groups.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.builder(
                  itemCount: blockedPartition.groups.length,
                  itemBuilder: (context, index) => _buildGroupCard(
                    blockedPartition.groups[index],
                    usageByPkg,
                    l10n,
                    isDark,
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.builder(
                itemCount: sortedApps.length,
                itemBuilder: (context, index) => _buildAppLimitRow(
                  sortedApps[index],
                  usageByPkg,
                  l10n,
                  isDark,
                ),
              ),
            ),
          ],
          const SliverPadding(padding: EdgeInsets.only(bottom: 108)),
        ],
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

class _HourlyBarChartPainter extends CustomPainter {
  final List<double> buckets;
  final double maxValue;
  final double avgValue;
  final int? selectedIndex;
  final bool isDark;
  final Color primaryColor;
  final Color accentColor;

  const _HourlyBarChartPainter({
    required this.buckets,
    required this.maxValue,
    required this.avgValue,
    required this.selectedIndex,
    required this.isDark,
    required this.primaryColor,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty) return;
    final maxVal = math.max(1.0, maxValue);
    final count = buckets.length;
    final step = size.width / count;
    final barWidth = count <= 7
        ? math.max(14.0, step * 0.56)
        : math.max(5.0, step * 0.72);

    if (selectedIndex != null &&
        selectedIndex! >= 0 &&
        selectedIndex! < count) {
      final highlightPaint = Paint()
        ..color = primaryColor.withValues(alpha: 0.10);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(selectedIndex! * step, 0, step, size.height),
          const Radius.circular(6),
        ),
        highlightPaint,
      );
    }

    final gridPaint = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06)
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = size.height * (i / 2);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    for (var i = 0; i < count; i++) {
      final val = buckets[i].clamp(0.0, maxVal);
      if (val <= 0) continue;
      final barHeight = ((val / maxVal) * size.height).clamp(3.0, size.height);
      final left = i * step + (step - barWidth) / 2;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, size.height - barHeight, barWidth, barHeight),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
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
      final avgClamped = avgValue.clamp(0.0, maxVal);
      final avgY = size.height - ((avgClamped / maxVal) * size.height);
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
      oldDelegate.maxValue != maxValue ||
      oldDelegate.avgValue != avgValue ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.isDark != isDark ||
      oldDelegate.primaryColor != primaryColor;
}
