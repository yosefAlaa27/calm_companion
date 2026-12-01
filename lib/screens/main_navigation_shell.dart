import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_localizations.dart';
import '../models/habit.dart';
import '../services/auth_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/focus_controller.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import '../services/wellbeing_service.dart';
import '../theme/tokens.dart';
import '../widgets/phone_frame.dart';
import 'focus_timer_screen.dart';
import 'habit_form_screen.dart';
import 'habit_full_screen_alert.dart';
import 'home_screen.dart';
import 'settings_screen.dart';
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
  final GlobalKey<State<HomeScreen>> _homeKey = GlobalKey();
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
      duration: const Duration(milliseconds: 380),
    );
    _focusAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _wellbeingAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _settingsAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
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
    final pendingAlarm =
        NotificationService.instance.consumePendingFullScreenAlarm();
    if (pendingAlarm != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openFullScreenHabitAlert(pendingAlarm.habitId, pendingAlarm.dateKey);
      });
    }
    NotificationService.instance
        .topUpHabitReminders(widget.storageService.loadHabits());
    widget.storageService.applyPendingWidgetToggles().then((_) {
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
    if (state == AppLifecycleState.resumed) {
      _syncAfterBackgroundResume();
    }
  }

  Future<void> _syncAfterBackgroundResume() async {
    await widget.storageService.reloadFromPrefs();
    await widget.storageService.applyPendingWidgetToggles();
    await widget.storageService.syncHomeWidget();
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
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      HapticFeedback.selectionClick();
    }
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
      FocusTimerScreen(
        storageService: widget.storageService,
        focusController: widget.focusController,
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
      // Translucent blurred Bottom Bar with 2 items left, 2 items right, and center dock notch
      bottomNavigationBar: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.55),
                  width: 0.75,
                ),
              ),
            ),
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
                            icon: Icons.calendar_today_rounded,
                            label: l10n.translate('nav_today'),
                            isSelected: _currentIndex == 0,
                            animation: _todayAnim,
                            animKind: _NavAnimKind.popLift,
                            onTap: () => _onTabTapped(0),
                          ),
                        ),
                        Expanded(
                          child: _NavButton(
                            icon: Icons.timer_outlined,
                            selectedIcon: Icons.timer_rounded,
                            label: l10n.translate('nav_focus'),
                            isSelected: _currentIndex == 1,
                            animation: _focusAnim,
                            animKind: _NavAnimKind.tickShake,
                            onTap: () => _onTabTapped(1),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Middle spacing for docked FAB
                  const SizedBox(width: 48),

                  // Right Group: Wellbeing & Settings
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: _NavButton(
                            icon: Icons.shield_outlined,
                            selectedIcon: Icons.shield_rounded,
                            label: l10n.translate('nav_wellbeing'),
                            isSelected: _currentIndex == 2,
                            animation: _wellbeingAnim,
                            animKind: _NavAnimKind.flip3D,
                            onTap: () => _onTabTapped(2),
                          ),
                        ),
                        Expanded(
                          child: _NavButton(
                            icon: Icons.tune_rounded,
                            label: l10n.translate('nav_settings'),
                            isSelected: _currentIndex == 3,
                            animation: _settingsAnim,
                            animKind: _NavAnimKind.rotateHalf,
                            onTap: () => _onTabTapped(3),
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
      ),
    );

    return PhoneFrame(child: navContent);
  }
}

enum _NavAnimKind { popLift, tickShake, flip3D, rotateHalf }

class _NavButton extends StatelessWidget {
  final IconData icon;
  final IconData? selectedIcon;
  final String label;
  final bool isSelected;
  final Animation<double> animation;
  final _NavAnimKind animKind;
  final VoidCallback onTap;

  const _NavButton({
    required this.icon,
    this.selectedIcon,
    required this.label,
    required this.isSelected,
    required this.animation,
    required this.animKind,
    required this.onTap,
  });

  Widget _buildAnimatedIcon(Widget child) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, inner) {
        final t = animation.value;
        if (t == 0.0 || t == 1.0) return inner!;
        switch (animKind) {
          case _NavAnimKind.popLift:
            final wave = math.sin(t * math.pi);
            return Transform.translate(
              offset: Offset(0, -3.0 * wave),
              child: Transform.scale(
                scale: 1.0 + 0.18 * wave,
                child: inner,
              ),
            );
          case _NavAnimKind.tickShake:
            final angle = math.sin(t * math.pi * 4) * 0.16 * (1.0 - t);
            return Transform.rotate(
              angle: angle,
              child: inner,
            );
          case _NavAnimKind.flip3D:
            final matrix = Matrix4.identity()
              ..setEntry(3, 2, 0.002)
              ..rotateY(t * math.pi * 2);
            return Transform(
              alignment: Alignment.center,
              transform: matrix,
              child: inner,
            );
          case _NavAnimKind.rotateHalf:
            return Transform.rotate(
              angle: t * math.pi,
              child: inner,
            );
        }
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeColor = scheme.primary;
    final inactiveColor = scheme.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildAnimatedIcon(
              Icon(
                isSelected ? (selectedIcon ?? icon) : icon,
                size: 21,
                color: isSelected ? activeColor : inactiveColor,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? activeColor : inactiveColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
