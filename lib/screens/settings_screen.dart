import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/launcher_icon_service.dart';
import '../services/notification_action_handler.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import '../theme/app_icon_catalog.dart';
import '../theme/colors.dart';
import '../theme/tokens.dart';
import '../widgets/google_sign_in_button.dart';
import '../widgets/mizan_logo.dart';
import 'more_customization_screen.dart';

class SettingsScreen extends StatefulWidget {
  final StorageService storageService;
  final AuthRepository authRepository;
  final CloudSyncService? cloudSyncService;
  final ValueNotifier<ThemeMode> themeModeNotifier;
  final ValueNotifier<Locale> localeNotifier;
  final ValueNotifier<MizanPaletteId>? paletteNotifier;
  final VoidCallback onSettingsChanged;

  const SettingsScreen({
    super.key,
    required this.storageService,
    required this.authRepository,
    this.cloudSyncService,
    required this.themeModeNotifier,
    required this.localeNotifier,
    this.paletteNotifier,
    required this.onSettingsChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _nameController;
  late TextEditingController _customQuoteController;
  late int _startOfWeek;
  late bool _autoDeleteOnce;
  late bool _quotesEnabled;
  late bool _customQuoteOnly;
  AuthUser? _authUser;
  bool _authLoading = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.storageService.loadUserName());
    _customQuoteController = TextEditingController(
      text: widget.storageService.loadCustomQuote() ?? '',
    );
    _startOfWeek = widget.storageService.loadStartOfWeek();
    _autoDeleteOnce = widget.storageService.loadAutoDeleteOnce();
    _quotesEnabled = widget.storageService.loadQuotesEnabled();
    _customQuoteOnly = widget.storageService.loadCustomQuoteOnly();
    _authUser = widget.authRepository.currentUser;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _customQuoteController.dispose();
    super.dispose();
  }

  void _saveProfileName() {
    final text = _nameController.text.trim();
    if (text.isNotEmpty) {
      widget.storageService.saveUserName(text);
      widget.onSettingsChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).translate('profile_saved_toast')),
          backgroundColor: MizanColors.oliveSagePrimary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _handleSignIn({bool switchAcc = false}) async {
    if (_authLoading) return;
    setState(() => _authLoading = true);

    final result = switchAcc
        ? await widget.authRepository.switchAccount()
        : await widget.authRepository.signInWithGoogle();

    if (!mounted) return;
    setState(() => _authLoading = false);

    switch (result) {
      case AuthSuccess(:final user):
        await _onSignedIn(user);

      case AuthCancelled():
        // silent — user dismissed picker
        break;

      case AuthNetworkError(:final message):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );

      case AuthFailure(:final message):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).translate('google_signin_failed')),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
        debugPrint('Sign-in failure: $message');
    }
  }

  void _refreshLocalFieldsFromStorage() {
    _nameController.text = widget.storageService.loadUserName();
    _customQuoteController.text = widget.storageService.loadCustomQuote() ?? '';
    _startOfWeek = widget.storageService.loadStartOfWeek();
    _autoDeleteOnce = widget.storageService.loadAutoDeleteOnce();
    _quotesEnabled = widget.storageService.loadQuotesEnabled();
    _customQuoteOnly = widget.storageService.loadCustomQuoteOnly();
  }

  Future<void> _onSignedIn(AuthUser user) async {
    bool migrate = false;
    if (widget.storageService.hasGuestData() && mounted) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(AppLocalizations.of(ctx).translate('migrate_data_title')),
          content: Text(AppLocalizations.of(ctx).translate('migrate_data_body')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(AppLocalizations.of(ctx).translate('migrate_data_no')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(AppLocalizations.of(ctx).translate('migrate_data_yes')),
            ),
          ],
        ),
      );
      migrate = choice == true;
    }

    if (widget.cloudSyncService != null) {
      await widget.cloudSyncService!.syncOnSignIn(
        user.uid,
        migrateGuestData: migrate,
        themeModeNotifier: widget.themeModeNotifier,
        localeNotifier: widget.localeNotifier,
        paletteNotifier: widget.paletteNotifier,
      );
    } else {
      if (migrate) {
        await widget.storageService.migrateGuestDataToUser(user.uid);
      }
      await widget.storageService.setCurrentUserUid(user.uid);
      await NotificationService.instance
          .rescheduleAllHabitReminders(widget.storageService.loadHabits());
    }

    if (mounted) {
      setState(() {
        _authUser = user;
        _refreshLocalFieldsFromStorage();
      });
      widget.onSettingsChanged();
    }
  }

  Future<void> _handleSignOut() async {
    await widget.authRepository.signOut();
    if (widget.cloudSyncService != null) {
      await widget.cloudSyncService!.handleSignOut();
    } else {
      final previousHabits = widget.storageService.loadHabits();
      await widget.storageService.setCurrentUserUid(null);
      await NotificationService.instance.rescheduleAllHabitReminders(
        widget.storageService.loadHabits(),
        previousHabits: previousHabits,
      );
    }
    if (mounted) {
      setState(() {
        _authUser = null;
        _refreshLocalFieldsFromStorage();
      });
      widget.onSettingsChanged();
    }
  }

  TextDirection? _detectQuoteDirection(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    for (final rune in trimmed.runes) {
      if ((rune >= 0x0600 && rune <= 0x06FF) ||
          (rune >= 0x0750 && rune <= 0x077F) ||
          (rune >= 0x08A0 && rune <= 0x08FF)) {
        return TextDirection.rtl;
      }
      if ((rune >= 0x0041 && rune <= 0x005A) ||
          (rune >= 0x0061 && rune <= 0x007A)) {
        return TextDirection.ltr;
      }
    }
    return null;
  }

  Future<void> _saveCustomQuote() async {
    final text = _customQuoteController.text.trim();
    await widget.storageService.saveCustomQuote(text.isEmpty ? null : text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).translate('save'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('settings_title')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
        children: [
          // Profile & Name Section
          _SectionHeader(title: l10n.translate('profile_title')),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.16),
                        child: Icon(
                          Icons.person_outline_rounded,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _nameController,
                          decoration: InputDecoration(
                            labelText: l10n.translate('display_name'),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          ),
                          onSubmitted: (_) => _saveProfileName(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        icon: const Icon(Icons.check_rounded, size: 20),
                        tooltip: l10n.translate('save'),
                        onPressed: _saveProfileName,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Account Section
          _SectionHeader(title: l10n.translate('account_section')),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _AccountCard(
                authRepository: widget.authRepository,
                authUser: _authUser,
                loading: _authLoading,
                isDark: isDark,
                onSignIn: () => _handleSignIn(),
                onSwitchAccount: () => _handleSignIn(switchAcc: true),
                onSignOut: _handleSignOut,
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Habit & Week Preferences
          _SectionHeader(title: l10n.translate('habit_prefs_title')),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                // Start of week dropdown
                ListTile(
                  leading: const Icon(Icons.calendar_view_week_rounded),
                  title: Text(
                    l10n.translate('start_of_week'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  trailing: DropdownButton<int>(
                    value: _startOfWeek,
                    underline: const SizedBox(),
                    items: [
                      DropdownMenuItem(value: 6, child: Text(l10n.translate('day_sat'))),
                      DropdownMenuItem(value: 7, child: Text(l10n.translate('day_sun'))),
                      DropdownMenuItem(value: 1, child: Text(l10n.translate('day_mon'))),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _startOfWeek = val);
                        widget.storageService.saveStartOfWeek(val);
                        widget.onSettingsChanged();
                      }
                    },
                  ),
                ),
                const Divider(height: 1),

                // Auto-delete once tasks switch
                SwitchListTile(
                  secondary: const Icon(Icons.auto_delete_outlined),
                  title: Text(
                    l10n.translate('auto_delete_once_title'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    l10n.translate('auto_delete_once_desc'),
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                    ),
                  ),
                  value: _autoDeleteOnce,
                  onChanged: (val) {
                    setState(() => _autoDeleteOnce = val);
                    widget.storageService.saveAutoDeleteOnce(val);
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.snooze_rounded),
                  title: Text(
                    l10n.translate('snooze_minutes_title'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    l10n.translate('snooze_minutes_subtitle'),
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                    ),
                  ),
                  trailing: Builder(
                    builder: (context) {
                      final currentSnooze =
                          widget.storageService.loadSnoozeMinutes();
                      final options = <int>{
                        ...kSnoozeMinuteOptions,
                        currentSnooze,
                      }.toList()
                        ..sort();
                      final langCode = l10n.locale.languageCode;
                      return DropdownButton<int>(
                        value: currentSnooze,
                        underline: const SizedBox.shrink(),
                        items: options
                            .map((m) => DropdownMenuItem<int>(
                                  value: m,
                                  child: Text(
                                    formatSnoozeOptionLabel(
                                      m,
                                      localeCode: langCode,
                                    ),
                                  ),
                                ))
                            .toList(),
                        onChanged: (val) async {
                          if (val != null) {
                            await widget.storageService.saveSnoozeMinutes(val);
                            await NotificationService.instance
                                .setSnoozeMinutes(val);
                            await NotificationService.instance
                                .rescheduleAllHabitReminders(
                              widget.storageService.loadHabits(),
                            );
                            if (mounted) setState(() {});
                          }
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // More Customization (تخصيص أكثر)
          _SectionHeader(title: l10n.translate('more_customization_section')),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: Icon(
                Icons.tune_rounded,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(
                l10n.translate('more_customization_title'),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                l10n.translate('more_customization_subtitle'),
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                ),
              ),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => MoreCustomizationScreen(
                      storageService: widget.storageService,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),

          // Quotes Settings Section
          _SectionHeader(title: l10n.translate('quotes_section_title')),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.format_quote_rounded),
                  title: Text(
                    l10n.translate('quotes_enabled_title'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  value: _quotesEnabled,
                  onChanged: (val) async {
                    setState(() => _quotesEnabled = val);
                    await widget.storageService.saveQuotesEnabled(val);
                  },
                ),
                if (_quotesEnabled) ...[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _customQuoteController,
                          builder: (context, value, _) {
                            final dir = _detectQuoteDirection(value.text);
                            return TextField(
                              controller: _customQuoteController,
                              maxLines: 3,
                              minLines: 1,
                              textDirection: dir,
                              textAlign: TextAlign.start,
                              decoration: InputDecoration(
                                labelText: l10n.translate('my_custom_quote'),
                                hintText: l10n.translate('custom_quote_hint'),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            OutlinedButton(
                              onPressed: () async {
                                _customQuoteController.clear();
                                await widget.storageService.saveCustomQuote(null);
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      l10n.locale.languageCode == 'ar'
                                          ? 'تم مسح الاقتباس'
                                          : 'Quote cleared',
                                    ),
                                  ),
                                );
                              },
                              child: Text(
                                l10n.locale.languageCode == 'ar' ? 'مسح' : 'Clear',
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: _saveCustomQuote,
                              child: Text(
                                l10n.locale.languageCode == 'ar' ? 'حفظ' : 'Save',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.star_outline_rounded),
                    title: Text(
                      l10n.locale.languageCode == 'ar'
                          ? 'اعرض اقتباسي فقط'
                          : 'Show my quote only',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    value: _customQuoteOnly,
                    onChanged: (val) async {
                      setState(() => _customQuoteOnly = val);
                      await widget.storageService.saveCustomQuoteOnly(val);
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Visual Theme & Appearance Section
          _SectionHeader(title: l10n.translate('appearance_section')),
          const SizedBox(height: 8),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: widget.themeModeNotifier,
            builder: (context, currentMode, _) {
              final activePaletteId = widget.paletteNotifier?.value ??
                  widget.storageService.loadThemeColorId();
              final activePalette = MizanTokens.paletteFor(activePaletteId);
              final activePaletteColors = activePalette.colorsFor(
                Theme.of(context).brightness,
              );
              final activeAppIconKey = widget.storageService.loadAppIconKey();
              final activeIconOpt = AppIconCatalog.all.firstWhere(
                (e) => e.key == activeAppIconKey,
                orElse: () => AppIconCatalog.all.first,
              );
              final isAr = Localizations.localeOf(context).languageCode == 'ar';
              final scheme = Theme.of(context).colorScheme;
              return Card(
                child: Column(
                  children: [
                    _SettingRadioTile<ThemeMode>(
                      icon: Icons.brightness_auto_rounded,
                      title: l10n.translate('theme_system'),
                      value: ThemeMode.system,
                      groupValue: currentMode,
                      onChanged: (val) {
                        if (val != null) {
                          widget.themeModeNotifier.value = val;
                          widget.storageService.saveThemeMode(val);
                        }
                      },
                    ),
                    const Divider(height: 1),
                    _SettingRadioTile<ThemeMode>(
                      icon: Icons.wb_sunny_outlined,
                      title: l10n.translate('theme_light'),
                      value: ThemeMode.light,
                      groupValue: currentMode,
                      onChanged: (val) {
                        if (val != null) {
                          widget.themeModeNotifier.value = val;
                          widget.storageService.saveThemeMode(val);
                        }
                      },
                    ),
                    const Divider(height: 1),
                    _SettingRadioTile<ThemeMode>(
                      icon: Icons.nights_stay_outlined,
                      title: l10n.translate('theme_dark'),
                      value: ThemeMode.dark,
                      groupValue: currentMode,
                      onChanged: (val) {
                        if (val != null) {
                          widget.themeModeNotifier.value = val;
                          widget.storageService.saveThemeMode(val);
                        }
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      key: const Key('appearance_app_icon_tile'),
                      leading: MizanLogo(
                        size: 32,
                        gradientColors: activeIconOpt.gradientColors,
                      ),
                      title: Text(
                        isAr ? 'أيقونة التطبيق' : 'App Icon',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        isAr ? activeIconOpt.nameAr : activeIconOpt.nameEn,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _showAppIconPickerSheet(
                        context,
                        isAr: isAr,
                        activeAppIconKey: activeAppIconKey,
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      key: const Key('appearance_theme_color_tile'),
                      leading: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: activePaletteColors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: scheme.outlineVariant.withValues(alpha: 0.7),
                            width: 1.5,
                          ),
                        ),
                      ),
                      title: Text(
                        isAr ? 'لون التطبيق' : 'Theme Color',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        isAr ? activePalette.nameAr : activePalette.nameEn,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _showThemeColorPickerSheet(
                        context,
                        isAr: isAr,
                        activePaletteId: activePaletteId,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 20),

          // Language Section
          _SectionHeader(title: l10n.translate('language_title')),
          const SizedBox(height: 8),
          ValueListenableBuilder<Locale>(
            valueListenable: widget.localeNotifier,
            builder: (context, currentLocale, _) {
              return Card(
                child: Column(
                  children: [
                    _SettingRadioTile<String>(
                      icon: Icons.language_rounded,
                      title: l10n.translate('lang_en'),
                      value: 'en',
                      groupValue: currentLocale.languageCode,
                      onChanged: (val) {
                        if (val != null) {
                          const newLocale = Locale('en');
                          widget.localeNotifier.value = newLocale;
                          widget.storageService.saveLocale(newLocale);
                        }
                      },
                    ),
                    const Divider(height: 1),
                    _SettingRadioTile<String>(
                      icon: Icons.translate_rounded,
                      title: l10n.translate('lang_ar'),
                      value: 'ar',
                      groupValue: currentLocale.languageCode,
                      onChanged: (val) {
                        if (val != null) {
                          const newLocale = Locale('ar');
                          widget.localeNotifier.value = newLocale;
                          widget.storageService.saveLocale(newLocale);
                        }
                      },
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 20),

          // About Header with MizanLogo
          _SectionHeader(title: l10n.translate('about_section')),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const MizanLogo(size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.translate('app_title'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.translate('about_subtitle'),
                          style: TextStyle(
                            fontSize: 12,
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
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _showAppIconPickerSheet(
    BuildContext context, {
    required bool isAr,
    required String activeAppIconKey,
  }) async {
    AppIconCategory? selectedCategory;
    var currentKey = activeAppIconKey;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            final scheme = Theme.of(sheetCtx).colorScheme;
            final filteredIcons = selectedCategory == null
                ? AppIconCatalog.all
                : AppIconCatalog.all
                    .where((e) => e.category == selectedCategory)
                    .toList();
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: scheme.outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      isAr ? 'أيقونة التطبيق' : 'App Icon',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: Text(isAr ? 'الكل' : 'All'),
                            selected: selectedCategory == null,
                            onSelected: (_) =>
                                setSheetState(() => selectedCategory = null),
                          ),
                          ...AppIconCategory.values.map((cat) {
                            return Padding(
                              padding:
                                  const EdgeInsetsDirectional.only(start: 6),
                              child: ChoiceChip(
                                label: Text(isAr ? cat.nameAr : cat.nameEn),
                                selected: selectedCategory == cat,
                                onSelected: (_) =>
                                    setSheetState(() => selectedCategory = cat),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(sheetCtx).size.height * 0.45,
                      ),
                      child: GridView.builder(
                        shrinkWrap: true,
                        itemCount: filteredIcons.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.92,
                        ),
                        itemBuilder: (ctx, index) {
                          final opt = filteredIcons[index];
                          final selected = opt.key == currentKey;
                          final dotColor = opt.gradientColors.length > 1
                              ? opt.gradientColors[1]
                              : scheme.primary;
                          return InkWell(
                            key: Key('app_icon_option_${opt.key}'),
                            borderRadius: BorderRadius.circular(16),
                            onTap: () async {
                              currentKey = opt.key;
                              await widget.storageService.saveAppIconKey(opt.key);
                              if (mounted) {
                                setState(() {});
                              }
                              if (sheetCtx.mounted) {
                                Navigator.of(sheetCtx).pop();
                              }
                              await LauncherIconService.instance
                                  .syncLauncherIconIfNeeded(opt.key);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? dotColor.withValues(alpha: 0.14)
                                    : scheme.surfaceContainerHighest
                                        .withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: selected
                                      ? scheme.primary
                                      : scheme.outlineVariant
                                          .withValues(alpha: 0.6),
                                  width: selected ? 2 : 1,
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  MizanLogo(
                                    size: 36,
                                    gradientColors: opt.gradientColors,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    isAr ? opt.nameAr : opt.nameEn,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      isAr
                          ? 'قد يستغرق تحديث أيقونة التطبيق بضع ثوانٍ حسب نوع الهاتف'
                          : 'Updating the app icon may take a few seconds depending on your device.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showThemeColorPickerSheet(
    BuildContext context, {
    required bool isAr,
    required MizanPaletteId activePaletteId,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        final scheme = Theme.of(sheetCtx).colorScheme;
        final brightness = Theme.of(sheetCtx).brightness;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  isAr ? 'لون التطبيق' : 'Theme Color',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: MizanTokens.palettes.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.8,
                  ),
                  itemBuilder: (ctx, index) {
                    final p = MizanTokens.palettes[index];
                    final selected = p.id == activePaletteId;
                    final previewColors = p.colorsFor(brightness);
                    return InkWell(
                      key: Key('theme_color_option_${p.id.name}'),
                      borderRadius: BorderRadius.circular(18),
                      onTap: () async {
                        await widget.storageService.saveThemeColorId(p.id);
                        widget.paletteNotifier?.value = p.id;
                        if (mounted) {
                          setState(() {});
                        }
                        if (sheetCtx.mounted) {
                          Navigator.of(sheetCtx).pop();
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: selected
                              ? previewColors.primary.withValues(alpha: 0.14)
                              : scheme.surfaceContainerHighest
                                  .withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: selected
                                ? previewColors.primary
                                : scheme.outlineVariant.withValues(alpha: 0.6),
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                color: previewColors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: scheme.outlineVariant
                                      .withValues(alpha: 0.6),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isAr ? p.nameAr : p.nameEn,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                            if (selected)
                              Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: previewColors.primary,
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
        ),
      ),
    );
  }
}

class _SettingRadioTile<T> extends StatelessWidget {
  final IconData icon;
  final String title;
  final T value;
  final T groupValue;
  final ValueChanged<T?> onChanged;

  const _SettingRadioTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.groupValue,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSelected = value == groupValue;
    final activeColor = Theme.of(context).colorScheme.primary;

    return ListTile(
      leading: Icon(
        icon,
        color: isSelected
            ? activeColor
            : (isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          color: isDark ? MizanColors.textPrimaryDark : MizanColors.textPrimaryLight,
        ),
      ),
      trailing: isSelected ? Icon(Icons.check_rounded, color: activeColor) : null,
      onTap: () => onChanged(value),
    );
  }
}

// ─────────────────────── Account Card Widget ─────────────────────────────────

class _AccountCard extends StatelessWidget {
  final AuthRepository authRepository;
  final AuthUser? authUser;
  final bool loading;
  final bool isDark;
  final VoidCallback onSignIn;
  final VoidCallback onSwitchAccount;
  final VoidCallback onSignOut;

  const _AccountCard({
    required this.authRepository,
    required this.authUser,
    required this.loading,
    required this.isDark,
    required this.onSignIn,
    required this.onSwitchAccount,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final mutedColor =
        isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight;

    if (!authRepository.isConfigured) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.warning_amber_rounded, color: cs.error, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.translate('auth_not_configured'),
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: cs.error),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          Text(
            authRepository.configurationError ?? '',
            style: TextStyle(fontSize: 11.5, color: mutedColor),
          ),
        ],
      );
    }

    if (authUser != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Profile row ──
          Row(
            children: [
              _ProfileAvatar(user: authUser!),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      authUser!.displayName ?? l10n.translate('google_user_default'),
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (authUser!.email != null)
                      Text(
                        authUser!.email!,
                        style: TextStyle(fontSize: 11.5, color: mutedColor),
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              // Verified badge
              Icon(Icons.verified_rounded, size: 18, color: cs.primary),
            ],
          ),
          const SizedBox(height: 14),
          // ── Action row ──
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: loading ? null : onSwitchAccount,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                  label: Text(l10n.translate('switch_account'),
                      overflow: TextOverflow.ellipsis),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: loading ? null : onSignOut,
                  icon: const Icon(Icons.logout_rounded, size: 16),
                  label: Text(l10n.translate('sign_out'),
                      overflow: TextOverflow.ellipsis),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: cs.error,
                    side: BorderSide(color: cs.error.withValues(alpha: 0.5)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.translate('data_stored_locally'),
            style: TextStyle(fontSize: 11, color: mutedColor),
          ),
        ],
      );
    }

    // ── Signed out — show branded Google button ──
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GoogleSignInButton(
          loading: loading,
          label: l10n.translate('continue_with_google'),
          onPressed: loading ? null : onSignIn,
        ),
        const SizedBox(height: 8),
        Text(
          l10n.translate('data_stored_locally'),
          style: TextStyle(fontSize: 11, color: mutedColor),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

// ─────────────────────── Reusable Widgets ────────────────────────────────────

class _ProfileAvatar extends StatelessWidget {
  final AuthUser user;
  const _ProfileAvatar({required this.user});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: 24,
      backgroundColor: cs.primaryContainer,
      backgroundImage:
          user.photoUrl != null ? NetworkImage(user.photoUrl!) : null,
      child: user.photoUrl == null
          ? Text(
              (user.displayName?.isNotEmpty == true)
                  ? user.displayName![0].toUpperCase()
                  : '?',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: cs.onPrimaryContainer),
            )
          : null,
    );
  }
}
