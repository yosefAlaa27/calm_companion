import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_localizations.dart';
import '../models/habit.dart';
import '../services/auth_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/focus_controller.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import '../services/wake_alarm_service.dart';
import '../services/wellbeing_service.dart';
import '../theme/tokens.dart';
import '../widgets/animated_nav_icons.dart';
import '../widgets/phone_frame.dart';
import 'focus_hub_screen.dart';
import 'habit_form_screen.dart';
import 'habit_full_screen_alert.dart';
import 'home_screen.dart';
import 'settings_screen.dart';
import 'wake_alarm_ring_screen.dart';
import 'wellbeing_screen.dart';

class MainNavigationShell extends StatefulWidget {
  final StorageService storageService;
  final WellbeingService wellbeingService;
  final AuthRepository authRepository;
  final CloudSyncService? cloudSyncService;
  final FocusController focusController;
  final ValueNotifier<ThemeMode> themeModeNotifier;
  final ValueNotifier<Locale> localeNotifier;
  final ValueNotifier<MizanPaletteId>? paletteNotifier;

  const MainNavigationShell({
    super.key,
    required this.storageService,
    required this.wellbeingService,
    required this.authRepository,
    this.cloudSyncService,
    required this.focusController,
    required this.themeModeNotifier,
    required this.localeNotifier,
    this.paletteNotifier,
  });

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  int _currentIndex = 0;
  bool _wakeRingScreenOpen = false;
  final GlobalKey<State<HomeScreen>> _homeKey = GlobalKey();
  final GlobalKey<FocusHubScreenState> _focusHubKey =
      GlobalKey<FocusHubScreenState>();
  StreamSubscription<AuthUser?>? _authSub;
  Timer? _midnightTimer;
  late final AnimationController _todayAnim;
  late final AnimationController _focusAnim;
  late final AnimationController _wellbeingAnim;
  late final AnimationController _settingsAnim;

  @override
  void initState() {
    super.initState();
    _todayAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _focusAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _wellbeingAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _settingsAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    WidgetsBinding.instance.addObserver(this);
    NotificationService.instance.onHabitsMutatedByNotification = () async {
      await widget.storageService.reloadFromPrefs();
      await widget.storageService.syncHomeWidget();
      await widget.cloudSyncService?.pushCurrentUserSnapshot();
      await NotificationService.instance
          .topUpHabitReminders(widget.storageService.loadHabits());
    };
    NotificationService.instance.onOpenTodayRequested = () {
      if (mounted) setState(() => _currentIndex = 0);
    };
    NotificationService.instance.onOpenFullScreenHabitAlert =
        (habitId, dateKey) {
      _openFullScreenHabitAlert(habitId, dateKey);
    };
    WakeAlarmService.instance.bindRingListener();
    WakeAlarmService.instance.onRealAlarmRing = (payload) {
      _openRealWakeAlarmRing(payload);
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndOpenActiveWakeAlarmRing();
    });
    widget.wellbeingService.syncAllRulesToNative();
    final pendingAlarm =
        NotificationService.instance.consumePendingFullScreenAlarm();
    if (pendingAlarm != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openFullScreenHabitAlert(pendingAlarm.habitId, pendingAlarm.dateKey);
      });
    }
    NotificationService.instance
        .setSnoozeMinutes(widget.storageService.loadSnoozeMinutes());
    SharedPreferences.getInstance().then((prefs) {
      NotificationService.instance.rescheduleOnceAfterUpdate(
        prefs,
        widget.storageService.loadHabits(),
      );
    });
    widget.storageService.applyPendingAlarmActions().then((_) {
      return widget.storageService.applyFiredOneShotWakeAlarms();
    }).then((_) {
      return widget.storageService.applyPendingWidgetToggles();
    }).then((_) {
      widget.storageService.syncHomeWidget();
    });
    _scheduleMidnightWidgetRefresh();

    // Listen to Firebase auth state so the settings card updates automatically
    // when the user signs in/out from any source (e.g. token expiry).
    _authSub = widget.authRepository.authStateChanges.listen((_) {
      if (mounted) setState(() {});
    });

    if (widget.cloudSyncService != null) {
      widget.cloudSyncService!.onSyncError = (message) {
        if (!mounted) return;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(message),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      };
      final currentUser = widget.authRepository.currentUser;
      if (currentUser != null) {
        widget.cloudSyncService!.syncOnSignIn(
          currentUser.uid,
          themeModeNotifier: widget.themeModeNotifier,
          localeNotifier: widget.localeNotifier,
          paletteNotifier: widget.paletteNotifier,
        );
      }
    }
  }

  @override
  void dispose() {
    _todayAnim.dispose();
    _focusAnim.dispose();
    _wellbeingAnim.dispose();
    _settingsAnim.dispose();
    _midnightTimer?.cancel();
    _authSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _scheduleMidnightWidgetRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1, 0, 0, 2);
    _midnightTimer = Timer(nextMidnight.difference(now), () {
      if (!mounted) return;
      widget.storageService.syncHomeWidget();
      _scheduleMidnightWidgetRefresh();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (mounted &&
          !_wakeRingScreenOpen &&
          (ModalRoute.of(context)?.isCurrent ?? true)) {
        _focusHubKey.currentState?.resetToFocus();
      }
      return;
    }
    if (state == AppLifecycleState.resumed) {
      _syncAfterBackgroundResume();
    }
  }

  Future<void> _syncAfterBackgroundResume() async {
    await widget.storageService.reloadFromPrefs();
    await widget.storageService.applyPendingAlarmActions();
    await widget.storageService.applyFiredOneShotWakeAlarms();
    await widget.storageService.applyPendingWidgetToggles();
    await widget.storageService.syncHomeWidget();
    await _checkAndOpenActiveWakeAlarmRing();
    if (mounted &&
        !_wakeRingScreenOpen &&
        (ModalRoute.of(context)?.isCurrent ?? true)) {
      _focusHubKey.currentState?.resetToFocus();
    }
    final habits = widget.storageService.loadHabits();
    await NotificationService.instance.topUpHabitReminders(habits);
    try {
      final prefs = await SharedPreferences.getInstance();
      final prefix = prefs.getString('active_prefix') ?? 'guest_';
      final pendingKey = '${prefix}pending_cloud_sync';
      if (prefs.getBool(pendingKey) == true) {
        await prefs.setBool(pendingKey, false);
        await widget.storageService.syncHomeWidget();
        await widget.cloudSyncService?.pushCurrentUserSnapshot();
      }
    } catch (_) {}
  }

  Future<void> _checkAndOpenActiveWakeAlarmRing() async {
    if (!mounted || _wakeRingScreenOpen) return;
    final payload = await WakeAlarmService.instance.getActiveRingingAlarm();
    if (payload != null && mounted) {
      await _openRealWakeAlarmRing(payload);
    }
  }

  Future<void> _openRealWakeAlarmRing(ActiveWakeRingPayload payload) async {
    if (!mounted || _wakeRingScreenOpen) return;
    _wakeRingScreenOpen = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => WakeAlarmRingScreen(
            alarm: payload.alarm,
            startInWakeUpCheck: payload.isWakeUpCheck,
            isPreview: false,
            rawAlarmJson: payload.rawAlarmJson,
            notifId: payload.notifId,
          ),
        ),
      );
    } finally {
      _wakeRingScreenOpen = false;
    }
    if (mounted) {
      await widget.storageService.applyFiredOneShotWakeAlarms();
      setState(() {});
    }
  }

  void _openFullScreenHabitAlert(String habitId, String? dateKey) {
    if (!mounted) return;
    final habits = widget.storageService.loadHabits();
    final idx = habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;
    final habit = habits[idx];
    final occDate = (dateKey != null ? DateTime.tryParse(dateKey) : null) ??
        DateTime.now();
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => HabitFullScreenAlert(
          habit: habit,
          occurrenceDate: DateTime(occDate.year, occDate.month, occDate.day),
          storageService: widget.storageService,
        ),
      ),
    );
  }

  Future<void> _openCreateHabit() async {
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute(
        builder: (context) => const HabitFormScreen(),
      ),
    );

    if (result is Habit) {
      await widget.storageService.saveHabit(result);
      setState(() {});
    }
  }

  void _onTabTapped(int index) {
    setState(() => _currentIndex = index);
    if (MediaQuery.disableAnimationsOf(context)) return;
    switch (index) {
      case 0:
        _todayAnim.forward(from: 0);
      case 1:
        _focusAnim.forward(from: 0);
      case 2:
        _wellbeingAnim.forward(from: 0);
      case 3:
        _settingsAnim.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;

    final List<Widget> screens = [
      HomeScreen(
        key: _homeKey,
        storageService: widget.storageService,
        focusController: widget.focusController,
        onJumpToFocus: () => _onTabTapped(1),
      ),
      FocusHubScreen(
        key: _focusHubKey,
        storageService: widget.storageService,
        focusController: widget.focusController,
        isActiveTab: _currentIndex == 1,
      ),
      WellbeingScreen(wellbeingService: widget.wellbeingService),
      SettingsScreen(
        storageService: widget.storageService,
        authRepository: widget.authRepository,
        cloudSyncService: widget.cloudSyncService,
        themeModeNotifier: widget.themeModeNotifier,
        localeNotifier: widget.localeNotifier,
        paletteNotifier: widget.paletteNotifier,
        onSettingsChanged: () => setState(() {}),
      ),
    ];

    final navContent = Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      // Centered Docked Floating Action Button
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        elevation: 4,
        onPressed: _openCreateHabit,
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        tooltip: l10n.translate('add_item'),
        child: const Icon(Symbols.add, size: 30),
      ),
      // Translucent blurred Bottom Bar with curved notch cutout on every tab
      bottomNavigationBar: ClipPath(
        clipper: const _NotchedBottomBarClipper(notchMargin: 8),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: BottomAppBar(
            shape: const CircularNotchedRectangle(),
            notchMargin: 8,
            color: scheme.surface.withValues(alpha: 0.72),
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Left Group: Today & Focus
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: _NavButton(
                            key: const Key('nav_tab_today'),
                            label: l10n.translate('nav_today'),
                            isSelected: _currentIndex == 0,
                            onTap: () => _onTabTapped(0),
                            iconBuilder: (color) => TodayCalendarNavIcon(
                              animation: _todayAnim,
                              color: color,
                            ),
                          ),
                        ),
                        Expanded(
                          child: _NavButton(
                            key: const Key('nav_tab_focus'),
                            label: l10n.translate('nav_focus'),
                            isSelected: _currentIndex == 1,
                            onTap: () => _onTabTapped(1),
                            iconBuilder: (color) => FocusClockNavIcon(
                              animation: _focusAnim,
                              color: color,
                              isSelected: _currentIndex == 1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Middle spacing for docked FAB
                  const SizedBox(width: 48),

                  // Right Group: Wellbeing & Me
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: _NavButton(
                            key: const Key('nav_tab_wellbeing'),
                            label: l10n.translate('nav_wellbeing'),
                            isSelected: _currentIndex == 2,
                            onTap: () => _onTabTapped(2),
                            iconBuilder: (color) => AnimatedBuilder(
                              animation: _wellbeingAnim,
                              builder: (context, inner) {
                                final t = _wellbeingAnim.value;
                                if (t == 0.0 || t == 1.0) return inner!;
                                final matrix = Matrix4.identity()
                                  ..setEntry(3, 2, 0.002)
                                  ..rotateY(t * math.pi * 2);
                                return Transform(
                                  alignment: Alignment.center,
                                  transform: matrix,
                                  child: inner,
                                );
                              },
                              child: Icon(
                                _currentIndex == 2
                                    ? Icons.shield_rounded
                                    : Icons.shield_outlined,
                                size: 21,
                                color: color,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: _NavButton(
                            key: const Key('nav_tab_me'),
                            label: l10n.translate('nav_settings'),
                            isSelected: _currentIndex == 3,
                            onTap: () => _onTabTapped(3),
                            iconBuilder: (color) => MeProfileNavIcon(
                              animation: _settingsAnim,
                              color: color,
                              isSelected: _currentIndex == 3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

    return PhoneFrame(child: navContent);
  }
}

class _NavButton extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget Function(Color color) iconBuilder;

  const _NavButton({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
    required this.iconBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeColor = scheme.primary;
    final inactiveColor = scheme.onSurfaceVariant;
    final iconColor = isSelected ? activeColor : inactiveColor;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            iconBuilder(iconColor),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: iconColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotchedBottomBarClipper extends CustomClipper<Path> {
  final double notchMargin;

  const _NotchedBottomBarClipper({this.notchMargin = 8});

  @override
  Path getClip(Size size) {
    const fabDiameter = 56.0;
    final guestRect = Rect.fromCenter(
      center: Offset(size.width / 2, 0),
      width: fabDiameter + notchMargin * 2,
      height: fabDiameter + notchMargin * 2,
    );
    return const CircularNotchedRectangle().getOuterPath(
      Offset.zero & size,
      guestRect,
    );
  }

  @override
  bool shouldReclip(_NotchedBottomBarClipper oldClipper) =>
      oldClipper.notchMargin != notchMargin;
}
