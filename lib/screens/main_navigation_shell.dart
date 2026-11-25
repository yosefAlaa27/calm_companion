import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/habit.dart';
import '../services/storage_service.dart';
import '../services/wellbeing_service.dart';
import '../theme/colors.dart';
import '../widgets/phone_frame.dart';
import 'focus_timer_screen.dart';
import 'habit_form_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';
import 'wellbeing_screen.dart';

class MainNavigationShell extends StatefulWidget {
  final StorageService storageService;
  final WellbeingService wellbeingService;
  final ValueNotifier<ThemeMode> themeModeNotifier;
  final ValueNotifier<Locale> localeNotifier;

  const MainNavigationShell({
    super.key,
    required this.storageService,
    required this.wellbeingService,
    required this.themeModeNotifier,
    required this.localeNotifier,
  });

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _currentIndex = 0;
  final GlobalKey<State<HomeScreen>> _homeKey = GlobalKey();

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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final List<Widget> screens = [
      HomeScreen(
        key: _homeKey,
        storageService: widget.storageService,
        onJumpToFocus: () => setState(() => _currentIndex = 1),
      ),
      FocusTimerScreen(storageService: widget.storageService),
      WellbeingScreen(wellbeingService: widget.wellbeingService),
      SettingsScreen(
        storageService: widget.storageService,
        themeModeNotifier: widget.themeModeNotifier,
        localeNotifier: widget.localeNotifier,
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
        backgroundColor: isDark
            ? MizanColors.primaryLavenderDark
            : MizanColors.primaryLavender,
        foregroundColor: Colors.white,
        tooltip: l10n.translate('add_item'),
        child: const Icon(Icons.add_rounded, size: 30),
      ),
      // Sleek Bottom Bar with 2 items left, 2 items right, and center dock notch
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
        elevation: 6,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Left Group: Today & Focus
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _NavButton(
                    icon: Icons.calendar_today_rounded,
                    label: l10n.translate('nav_today'),
                    isSelected: _currentIndex == 0,
                    onTap: () => setState(() => _currentIndex = 0),
                  ),
                  _NavButton(
                    icon: Icons.timer_outlined,
                    selectedIcon: Icons.timer_rounded,
                    label: l10n.translate('nav_focus'),
                    isSelected: _currentIndex == 1,
                    onTap: () => setState(() => _currentIndex = 1),
                  ),
                ],
              ),
            ),

            // Middle spacing for docked FAB
            const SizedBox(width: 56),

            // Right Group: Wellbeing & Settings
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _NavButton(
                    icon: Icons.shield_outlined,
                    selectedIcon: Icons.shield_rounded,
                    label: l10n.translate('nav_wellbeing'),
                    isSelected: _currentIndex == 2,
                    onTap: () => setState(() => _currentIndex = 2),
                  ),
                  _NavButton(
                    icon: Icons.tune_rounded,
                    label: l10n.translate('nav_settings'),
                    isSelected: _currentIndex == 3,
                    onTap: () => setState(() => _currentIndex = 3),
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
