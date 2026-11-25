import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../l10n/app_localizations.dart';
import '../models/app_usage_info.dart';
import '../services/wellbeing_service.dart';
import '../theme/colors.dart';

class WellbeingScreen extends StatefulWidget {
  final WellbeingService wellbeingService;

  const WellbeingScreen({super.key, required this.wellbeingService});

  @override
  State<WellbeingScreen> createState() => _WellbeingScreenState();
}

class _WellbeingScreenState extends State<WellbeingScreen> with WidgetsBindingObserver {
  List<AppUsageInfo> _apps = [];
  bool _isLoading = true;
  String _selectedCategory = 'all';
  int _dateOffset = 0; // 0: Today, -1: Yesterday
  bool _isWeeklyView = false; // Daily vs Weekly switcher
  bool _hasUsagePerm = true;
  bool _hasOverlayPerm = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadUsage();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadUsage();
    }
  }

  Future<void> _loadUsage() async {
    final hasUsage = await widget.wellbeingService.hasUsagePermission();
    final hasOverlay = await widget.wellbeingService.hasOverlayPermission();
    final apps = await widget.wellbeingService.getAppsUsage();
    if (mounted) {
      setState(() {
        _hasUsagePerm = hasUsage;
        _hasOverlayPerm = hasOverlay;
        _apps = apps;
        _isLoading = false;
      });
    }
  }

  String _formatMinutes(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h > 0) {
      return '${h}h ${m}m';
    }
    return '${m}m';
  }

  List<AppUsageInfo> get _filteredApps {
    if (_selectedCategory == 'all') return _apps;
    return _apps.where((a) => a.category.toLowerCase().contains(_selectedCategory)).toList();
  }

  void _showAppLimitDialog(AppUsageInfo app) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    int selectedLimit = app.dailyLimitMinutes;
    bool isLocked = app.isFocusLocked;
    ProtectionMode mode = app.protectionMode;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? MizanColors.cardDark : MizanColors.cardLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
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
                        child: Icon(app.icon,
                            color: isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender),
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
                              '${l10n.translate('used_today')}: ${_formatMinutes(app.usedMinutesToday)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Daily Limit Chips
                  Text(
                    l10n.translate('daily_time_limit'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [0, 15, 30, 45, 60, 90, 120].map((mins) {
                      final isSelected = selectedLimit == mins;
                      return ChoiceChip(
                        label: Text(mins == 0 ? l10n.translate('no_limit') : '$mins min'),
                        selected: isSelected,
                        onSelected: (selected) {
                          if (selected) {
                            setSheetState(() => selectedLimit = mins);
                          }
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),

                  // Protection Mode (ScreenZen Mindful Pause vs Strict Stay Focused Block)
                  Text(
                    l10n.translate('protection_mode_title'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          avatar: const Icon(Icons.self_improvement_rounded, size: 16),
                          label: Text(l10n.translate('mode_screenzen_pause')),
                          selected: mode == ProtectionMode.mindfulPause,
                          onSelected: (s) => setSheetState(() => mode = ProtectionMode.mindfulPause),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          avatar: const Icon(Icons.lock_outline_rounded, size: 16),
                          label: Text(l10n.translate('mode_strict_block')),
                          selected: mode == ProtectionMode.strictBlock,
                          onSelected: (s) => setSheetState(() => mode = ProtectionMode.strictBlock),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Instant Focus Lock Switch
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
                    onChanged: (val) {
                      setSheetState(() => isLocked = val);
                    },
                  ),
                  const SizedBox(height: 22),

                  // Action Buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            if (mode == ProtectionMode.mindfulPause) {
                              _showScreenZenPausePreview(app.appName);
                            } else {
                              _showStrictBlockPreview(app.appName);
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
                            await widget.wellbeingService
                                .saveLimit(app.packageName, selectedLimit);
                            await widget.wellbeingService
                                .toggleFocusLock(app.packageName, isLocked);
                            await widget.wellbeingService
                                .saveProtectionMode(app.packageName, mode);
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            if (mounted) _loadUsage();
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

  // ScreenZen Style 5-Second Mindful Pause Preview
  void _showScreenZenPausePreview(String appName) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      pageBuilder: (ctx, anim1, anim2) {
        return _ScreenZenPauseDialog(appName: appName);
      },
    );
  }

  // Stay Focused Style Strict Block Preview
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
                    'ميزان 360 • Mizan 360',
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
    final allGranted = _hasUsagePerm && _hasOverlayPerm;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: allGranted
              ? MizanColors.oliveSagePrimary.withValues(alpha: 0.45)
              : MizanColors.clayTerracotta.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                allGranted ? Icons.verified_user_rounded : Icons.security_rounded,
                size: 18,
                color: allGranted ? MizanColors.oliveSagePrimary : MizanColors.clayTerracotta,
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
                onPressed: _loadUsage,
              ),
            ],
          ),
          const SizedBox(height: 8),
          _buildPermissionRow(
            title: l10n.translate('perm_usage_access'),
            granted: _hasUsagePerm,
            onTap: () => widget.wellbeingService.requestUsagePermission(),
            l10n: l10n,
            isDark: isDark,
          ),
          const SizedBox(height: 6),
          _buildPermissionRow(
            title: l10n.translate('perm_overlay_access'),
            granted: _hasOverlayPerm,
            onTap: () => widget.wellbeingService.requestOverlayPermission(),
            l10n: l10n,
            isDark: isDark,
          ),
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

    final totalMinutes = _apps.fold<int>(0, (sum, a) => sum + a.usedMinutesToday);
    final apps = _filteredApps;

    final dateLabel = _dateOffset == 0
        ? l10n.translate('today')
        : (_dateOffset == -1
            ? l10n.translate('yesterday')
            : '${_dateOffset.abs()}d ago');

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('wellbeing_title')),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              children: [
                // Android Permissions Setup Card (shown on Android when permissions are needed or for status)
                if (widget.wellbeingService.isAndroidNative)
                  _buildPermissionsCard(l10n, isDark),

                // Daily / Weekly View Switcher (اليوم / الأسبوع)
                Container(
                  height: 38,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: isDark ? MizanColors.borderDark : MizanColors.borderLight),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _isWeeklyView = false),
                          borderRadius: BorderRadius.circular(11),
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: !_isWeeklyView
                                  ? (isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Text(
                              l10n.translate('view_daily'),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: !_isWeeklyView ? Colors.white : (isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _isWeeklyView = true),
                          borderRadius: BorderRadius.circular(11),
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _isWeeklyView
                                  ? (isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Text(
                              l10n.translate('view_weekly'),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: _isWeeklyView ? Colors.white : (isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Top StayFree-Style Filter & Date Bar
                Row(
                  children: [
                    // Date Navigator: < Today 📅 >
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            onTap: () => setState(() => _dateOffset--),
                            child: const Icon(Icons.chevron_left_rounded, size: 20),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            dateLabel,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.calendar_today_outlined, size: 13),
                          const SizedBox(width: 4),
                          InkWell(
                            onTap: _dateOffset < 0 ? () => setState(() => _dateOffset++) : null,
                            child: Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: _dateOffset < 0
                                  ? null
                                  : (isDark ? MizanColors.borderDark : MizanColors.borderLight),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Filter Category Pill
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                        decoration: BoxDecoration(
                          color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _selectedCategory,
                            isExpanded: true,
                            icon: const Icon(Icons.arrow_drop_down_rounded),
                            items: [
                              DropdownMenuItem(value: 'all', child: Text(l10n.translate('filter_all_categories'), style: const TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 'social', child: Text(l10n.translate('filter_social'), style: const TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 'entertainment', child: Text(l10n.translate('filter_entertainment'), style: const TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 'communication', child: Text(l10n.translate('filter_communication'), style: const TextStyle(fontSize: 12))),
                            ],
                            onChanged: (val) {
                              if (val != null) setState(() => _selectedCategory = val);
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // StayFree Hourly Area Chart Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _isWeeklyView
                                ? l10n.translate('screen_time_this_week')
                                : l10n.translate('screen_time_today'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                              letterSpacing: 0.5,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: (isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              _isWeeklyView ? Icons.bar_chart_rounded : Icons.show_chart_rounded,
                              size: 16,
                              color: isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Smooth Hourly Area Chart OR Weekly Bar Chart
                      SizedBox(
                        height: 120,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: _isWeeklyView
                              ? _StayFreeWeeklyChartPainter(
                                  isDark: isDark,
                                  primaryColor: isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender,
                                  secondaryColor: isDark ? MizanColors.oliveSageDark : MizanColors.oliveSagePrimary,
                                )
                              : _StayFreeAreaChartPainter(
                                  isDark: isDark,
                                  primaryColor: isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender,
                                  secondaryColor: isDark ? MizanColors.oliveSageDark : MizanColors.oliveSagePrimary,
                                ),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // X-Axis labels
                      if (_isWeeklyView) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            l10n.translate('day_sat_short'),
                            l10n.translate('day_sun_short'),
                            l10n.translate('day_mon_short'),
                            l10n.translate('day_tue_short'),
                            l10n.translate('day_wed_short'),
                            l10n.translate('day_thu_short'),
                            l10n.translate('day_fri_short'),
                          ].map((d) => Text(d, style: TextStyle(fontSize: 10, color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight))).toList(),
                        ),
                      ] else ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('4am', style: TextStyle(fontSize: 10.5, color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight)),
                            Text(l10n.translate('noon'), style: TextStyle(fontSize: 10.5, color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight)),
                            Text(l10n.translate('midnight'), style: TextStyle(fontSize: 10.5, color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight)),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 12),

                      // Legend
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          _ChartLegendItem(
                            color: isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender,
                            label: l10n.translate('legend_mobile_apps'),
                            time: _isWeeklyView ? '28h 15m' : '5h 16m',
                          ),
                          _ChartLegendItem(
                            color: const Color(0xFF4FA0BE),
                            label: l10n.translate('legend_web_browsing'),
                            time: _isWeeklyView ? '9h 42m' : '1h 53m',
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Total Usage Banner
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isDark ? MizanColors.darkSurface : MizanColors.lightSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.remove_red_eye_outlined, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${l10n.translate('total_usage')}: ${_formatMinutes(_isWeeklyView ? (totalMinutes * 5.2).toInt() : totalMinutes)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                            const Icon(Icons.arrow_forward_ios_rounded, size: 12),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Per-App Usage List Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        l10n.translate('app_limits_title'),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        l10n.translate('tap_to_customize'),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // App Cards
                ...apps.map((app) {
                  final isExceeded = app.isLimitExceeded || app.isFocusLocked;
                  final usedMins = _isWeeklyView ? (app.usedMinutesToday * 5.2).toInt() : app.usedMinutesToday;
                  final effectiveTotal = _isWeeklyView ? (totalMinutes * 5.2).toInt() : totalMinutes;
                  final percentage = effectiveTotal > 0
                      ? ((usedMins / effectiveTotal) * 100).toStringAsFixed(1)
                      : '0';

                  return Card(
                    child: InkWell(
                      onTap: () => _showAppLimitDialog(app),
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 17,
                                  backgroundColor: isDark ? MizanColors.darkSurface : MizanColors.lightSurface,
                                  child: Icon(
                                    app.icon,
                                    size: 19,
                                    color: isExceeded
                                        ? MizanColors.clayTerracotta
                                        : (isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    app.appName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      _formatMinutes(usedMins),
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: isExceeded
                                            ? MizanColors.clayTerracotta
                                            : (isDark ? MizanColors.textPrimaryDark : MizanColors.textPrimaryLight),
                                      ),
                                    ),
                                    Text(
                                      '$percentage%',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: effectiveTotal > 0
                                    ? (usedMins / effectiveTotal).clamp(0.05, 1.0)
                                    : 0.1,
                                minHeight: 4,
                                backgroundColor: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  isExceeded
                                      ? MizanColors.clayTerracotta
                                      : (isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 20),
              ],
            ),
    );
  }
}

// ScreenZen Style Mindful Pause Breathing Dialog
class _ScreenZenPauseDialog extends StatefulWidget {
  final String appName;

  const _ScreenZenPauseDialog({required this.appName});

  @override
  State<_ScreenZenPauseDialog> createState() => _ScreenZenPauseDialogState();
}

class _ScreenZenPauseDialogState extends State<_ScreenZenPauseDialog> {
  int _secondsLeft = 5;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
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
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: MizanColors.oliveSagePrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'ScreenZen • Mindful Pause',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: MizanColors.oliveSagePrimary,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _secondsLeft > 0
                    ? l10n.translate('breathe_deeply_title')
                    : l10n.translate('mindful_open_ready', params: {'app': widget.appName}),
                textAlign: TextAlign.center,
                style: GoogleFonts.elMessiri(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.translate('screenzen_pause_desc'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 30),
              if (_secondsLeft == 0)
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: MizanColors.oliveSagePrimary,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.translate('proceed_to_app', params: {'app': widget.appName})),
                )
              else
                OutlinedButton(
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

class _ChartLegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final String time;

  const _ChartLegendItem({
    required this.color,
    required this.label,
    required this.time,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 5),
        Text('$label ($time)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
      ],
    );
  }
}

class _StayFreeAreaChartPainter extends CustomPainter {
  final bool isDark;
  final Color primaryColor;
  final Color secondaryColor;

  _StayFreeAreaChartPainter({
    required this.isDark,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = (isDark ? MizanColors.borderDark : MizanColors.borderLight).withValues(alpha: 0.5)
      ..strokeWidth = 1;

    final stepX = size.width / 12;
    for (int i = 0; i <= 12; i++) {
      final x = i * stepX;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    // Secondary line (ambient web wave)
    final secondaryPath = Path();
    secondaryPath.moveTo(0, size.height * 0.85);
    secondaryPath.cubicTo(
      size.width * 0.25, size.height * 0.80,
      size.width * 0.35, size.height * 0.70,
      size.width * 0.50, size.height * 0.75,
    );
    secondaryPath.cubicTo(
      size.width * 0.65, size.height * 0.80,
      size.width * 0.75, size.height * 0.65,
      size.width * 0.85, size.height * 0.60,
    );
    secondaryPath.cubicTo(
      size.width * 0.92, size.height * 0.65,
      size.width * 0.98, size.height * 0.82,
      size.width, size.height * 0.88,
    );

    final secondaryLinePaint = Paint()
      ..color = const Color(0xFF4FA0BE).withValues(alpha: 0.8)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawPath(secondaryPath, secondaryLinePaint);

    // Primary wave (StayFree violet/lavender area)
    final mainCurve = Path();
    mainCurve.moveTo(0, size.height * 0.88);
    mainCurve.cubicTo(
      size.width * 0.12, size.height * 0.82,
      size.width * 0.22, size.height * 0.86,
      size.width * 0.35, size.height * 0.84,
    );
    mainCurve.cubicTo(
      size.width * 0.40, size.height * 0.60,
      size.width * 0.45, size.height * 0.20,
      size.width * 0.50, size.height * 0.25,
    );
    mainCurve.cubicTo(
      size.width * 0.55, size.height * 0.80,
      size.width * 0.60, size.height * 0.65,
      size.width * 0.68, size.height * 0.55,
    );
    mainCurve.cubicTo(
      size.width * 0.75, size.height * 0.80,
      size.width * 0.85, size.height * 0.22,
      size.width * 0.92, size.height * 0.40,
    );
    mainCurve.cubicTo(
      size.width * 0.96, size.height * 0.75,
      size.width * 0.98, size.height * 0.85,
      size.width, size.height * 0.90,
    );

    final fillPath = Path.from(mainCurve)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          primaryColor.withValues(alpha: 0.32),
          primaryColor.withValues(alpha: 0.02),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill;

    canvas.drawPath(fillPath, fillPaint);

    final mainLinePaint = Paint()
      ..color = primaryColor
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    canvas.drawPath(mainCurve, mainLinePaint);
  }

  @override
  bool shouldRepaint(covariant _StayFreeAreaChartPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.primaryColor != primaryColor ||
        oldDelegate.secondaryColor != secondaryColor;
  }
}

class _StayFreeWeeklyChartPainter extends CustomPainter {
  final bool isDark;
  final Color primaryColor;
  final Color secondaryColor;

  _StayFreeWeeklyChartPainter({
    required this.isDark,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = (isDark ? MizanColors.borderDark : MizanColors.borderLight).withValues(alpha: 0.4)
      ..strokeWidth = 1;

    // Horizontal baseline
    canvas.drawLine(Offset(0, size.height), Offset(size.width, size.height), gridPaint);
    canvas.drawLine(Offset(0, size.height * 0.5), Offset(size.width, size.height * 0.5), gridPaint);

    final List<double> dayRatios = [0.45, 0.70, 0.55, 0.85, 0.65, 0.92, 0.50];
    final barWidth = (size.width / 7) * 0.45;
    final slotWidth = size.width / 7;

    for (int i = 0; i < 7; i++) {
      final centerX = (i * slotWidth) + (slotWidth / 2);
      final barHeight = size.height * dayRatios[i];
      final topY = size.height - barHeight;

      // Track background
      final trackPaint = Paint()
        ..color = (isDark ? MizanColors.borderDark : MizanColors.borderLight).withValues(alpha: 0.45)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(centerX - (barWidth / 2), 0, barWidth, size.height),
          const Radius.circular(6),
        ),
        trackPaint,
      );

      // Active fill bar
      final barPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            i == 5 ? primaryColor : secondaryColor,
            (i == 5 ? primaryColor : secondaryColor).withValues(alpha: 0.6),
          ],
        ).createShader(Rect.fromLTWH(centerX - (barWidth / 2), topY, barWidth, barHeight))
        ..style = PaintingStyle.fill;

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(centerX - (barWidth / 2), topY, barWidth, barHeight),
          const Radius.circular(6),
        ),
        barPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StayFreeWeeklyChartPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.primaryColor != primaryColor ||
        oldDelegate.secondaryColor != secondaryColor;
  }
}
