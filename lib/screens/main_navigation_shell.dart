import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../l10n/app_localizations.dart';
import '../models/habit.dart';
import '../services/auth_service.dart';
import '../services/focus_controller.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import '../services/wellbeing_service.dart';
import '../theme/colors.dart';
import '../theme/tokens.dart';
import '../widgets/phone_frame.dart';
import 'focus_timer_screen.dart';
import 'habit_form_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';
import 'wellbeing_screen.dart';

class MainNavigationShell extends StatefulWidget {
  final StorageService storageService;
  final WellbeingService wellbeingService;
  final AuthRepository authRepository;
  final FocusController focusController;
  final ValueNotifier<ThemeMode> themeModeNotifier;
  final ValueNotifier<Locale> localeNotifier;
  final ValueNotifier<MizanPaletteId>? paletteNotifier;

  const MainNavigationShell({
    super.key,
    required this.storageService,
    required this.wellbeingService,
    required this.authRepository,
    required this.focusController,
    required this.themeModeNotifier,
    required this.localeNotifier,
    this.paletteNotifier,
  });

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell>
    with WidgetsBindingObserver {
  int _currentIndex = 0;
  final GlobalKey<State<HomeScreen>> _homeKey = GlobalKey();
  StreamSubscription<AuthUser?>? _authSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.instance.onHabitsMutatedByNotification = () async {
      await widget.storageService.reloadFromPrefs();
      await NotificationService.instance
          .topUpHabitReminders(widget.storageService.loadHabits());
    };
    NotificationService.instance.onOpenTodayRequested = () {
      if (mounted) setState(() => _currentIndex = 0);
    };
    NotificationService.instance
        .topUpHabitReminders(widget.storageService.loadHabits());

    // Listen to Firebase auth state so the settings card updates automatically
    // when the user signs in/out from any source (e.g. token expiry).
    _authSub = widget.authRepository.authStateChanges.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.storageService.reloadFromPrefs().then((_) {
        NotificationService.instance
            .topUpHabitReminders(widget.storageService.loadHabits());
      });
    }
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final List<Widget> screens = [
      HomeScreen(
        key: _homeKey,
        storageService: widget.storageService,
        focusController: widget.focusController,
        onJumpToFocus: () => setState(() => _currentIndex = 1),
      ),
      FocusTimerScreen(
        storageService: widget.storageService,
        focusController: widget.focusController,
      ),
      WellbeingScreen(wellbeingService: widget.wellbeingService),
      SettingsScreen(
        storageService: widget.storageService,
        authRepository: widget.authRepository,
        themeModeNotifier: widget.themeModeNotifier,
        localeNotifier: widget.localeNotifier,
        paletteNotifier: widget.paletteNotifier,
        onSettingsChanged: () => setState(() {}),
      ),
    ];

    final navContent = Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      // Centered Docked Floating Action Button
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        elevation: 4,
        onPressed: _openCreateHabit,
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
        tooltip: l10n.translate('add_item'),
        child: const Icon(Symbols.add, size: 30),
      ),
      // Sleek Bottom Bar with 2 items left, 2 items right, and center dock notch
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        color: Theme.of(context).colorScheme.surfaceContainer,
        elevation: 6,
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
                      onTap: () => setState(() => _currentIndex = 0),
                    ),
                  ),
                  Expanded(
                    child: _NavButton(
                      icon: Icons.timer_outlined,
                      selectedIcon: Icons.timer_rounded,
                      label: l10n.translate('nav_focus'),
                      isSelected: _currentIndex == 1,
                      onTap: () => setState(() => _currentIndex = 1),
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
                      onTap: () => setState(() => _currentIndex = 2),
                    ),
                  ),
                  Expanded(
                    child: _NavButton(
                      icon: Icons.tune_rounded,
                      label: l10n.translate('nav_settings'),
                      isSelected: _currentIndex == 3,
                      onTap: () => setState(() => _currentIndex = 3),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return PhoneFrame(child: navContent);
  }
}

class _NavButton extends StatelessWidget {
  final IconData icon;
  final IconData? selectedIcon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavButton({
    required this.icon,
    this.selectedIcon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColor = isDark
        ? MizanColors.primaryLavenderDark
        : MizanColors.primaryLavender;
    final inactiveColor = isDark
        ? MizanColors.textMutedDark
        : MizanColors.textMutedLight;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? (selectedIcon ?? icon) : icon,
              size: 21,
              color: isSelected ? activeColor : inactiveColor,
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
