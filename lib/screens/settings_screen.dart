import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';
import '../services/storage_service.dart';
import '../theme/colors.dart';
import '../theme/tokens.dart';
import '../widgets/mizan_logo.dart';
import 'more_customization_screen.dart';
import 'permissions_screen.dart';

class SettingsScreen extends StatefulWidget {
  final StorageService storageService;
  final AuthRepository authRepository;
  final ValueNotifier<ThemeMode> themeModeNotifier;
  final ValueNotifier<Locale> localeNotifier;
  final ValueNotifier<MizanPaletteId>? paletteNotifier;
  final VoidCallback onSettingsChanged;

  const SettingsScreen({
    super.key,
    required this.storageService,
    required this.authRepository,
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

  Future<void> _onSignedIn(AuthUser user) async {
    if (widget.storageService.hasGuestData() && mounted) {
      final migrate = await showDialog<bool>(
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
      if (migrate == true && mounted) {
        await widget.storageService.migrateGuestDataToUser(user.uid);
      }
    }

    await widget.storageService.setCurrentUserUid(user.uid);
    if (mounted) {
      setState(() => _authUser = user);
      widget.onSettingsChanged();
    }
  }

  Future<void> _handleSignOut() async {
    await widget.authRepository.signOut();
    await widget.storageService.setCurrentUserUid(null);
    if (mounted) {
      setState(() => _authUser = null);
      widget.onSettingsChanged();
    }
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                        backgroundColor: (isDark
                                ? MizanColors.primaryLavenderDark
                                : MizanColors.primaryLavender)
                            .withValues(alpha: 0.16),
                        child: Icon(
                          Icons.person_outline_rounded,
                          color: isDark
                              ? MizanColors.primaryLavenderDark
                              : MizanColors.primaryLavender,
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
                  activeColor: MizanColors.clayTerracotta,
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
                  trailing: DropdownButton<int>(
                    value: widget.storageService.loadSnoozeMinutes(),
                    underline: const SizedBox.shrink(),
                    items: [5, 10, 15, 30, 60]
                        .map((m) => DropdownMenuItem<int>(
                              value: m,
                              child: Text('$m ${l10n.translate('minutes_unit')}'),
                            ))
                        .toList(),
                    onChanged: (val) async {
                      if (val != null) {
                        await widget.storageService.saveSnoozeMinutes(val);
                        setState(() {});
                      }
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
                color: isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender,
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
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: Icon(
                Icons.admin_panel_settings_outlined,
                color: isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender,
              ),
              title: Text(
                l10n.translate('permissions_title'),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                l10n.translate('permissions_subtitle'),
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                ),
              ),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PermissionsScreen(),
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
                  activeColor: MizanColors.primaryLavender,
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
                        TextField(
                          controller: _customQuoteController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            labelText: l10n.translate('my_custom_quote'),
                            hintText: l10n.translate('custom_quote_hint'),
                            suffixIcon: IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () async {
                                _customQuoteController.clear();
                                await widget.storageService.saveCustomQuote(null);
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: ElevatedButton(
                            onPressed: _saveCustomQuote,
                            child: Text(l10n.translate('save')),
                          ),
                        ),
                      ],
                    ),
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
                  widget.storageService.loadPaletteId();
              final isAr = Localizations.localeOf(context).languageCode == 'ar';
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
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.translate('palette_label'),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: MizanTokens.palettes.map((p) {
                              final selected = p.id == activePaletteId;
                              final previewColors = p.colorsFor(
                                Theme.of(context).brightness,
                              );
                              return ChoiceChip(
                                selected: selected,
                                avatar: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: previewColors.primary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: previewColors.accent,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ],
                                ),
                                label: Text(isAr ? p.nameAr : p.nameEn),
                                onSelected: (_) async {
                                  await widget.storageService.savePaletteId(p.id);
                                  widget.paletteNotifier?.value = p.id;
                                  setState(() {});
                                },
                              );
                            }).toList(),
                          ),
                        ],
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
    final activeColor = isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender;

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
              Icon(Icons.verified_rounded,
                  size: 18, color: const Color(0xFF4285F4)),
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
        _GoogleSignInButton(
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

class _GoogleSignInButton extends StatelessWidget {
  final bool loading;
  final String label;
  final VoidCallback? onPressed;

  const _GoogleSignInButton({
    required this.loading,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final buttonBg = isDark ? const Color(0xFF4285F4) : Colors.white;
    final buttonFg = isDark ? Colors.white : const Color(0xFF1F1F1F);
    final borderColor =
        isDark ? Colors.transparent : const Color(0xFFDADADA);

    return SizedBox(
      height: 48,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: buttonBg,
          foregroundColor: buttonFg,
          side: BorderSide(color: borderColor),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: loading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isDark ? Colors.white : const Color(0xFF4285F4),
                  ),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _GoogleGLogo(size: 20),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: buttonFg,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Minimal four-colour Google "G" mark drawn with Canvas.
class _GoogleGLogo extends StatelessWidget {
  final double size;
  const _GoogleGLogo({this.size = 20});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size, size), painter: _GoogleGPainter());
}

class _GoogleGPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final center = Offset(r, r);
    canvas.drawCircle(center, r, Paint()..color = Colors.white);

    final rect = Rect.fromCircle(center: center, radius: r * 0.76);
    final sw = r * 0.38;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.butt;

    p.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -0.52, 1.57, false, p);
    p.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -2.62, 1.57, false, p);
    p.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 2.09, 1.05, false, p);
    p.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 3.14, 1.05, false, p);

    // White horizontal bar of "G"
    canvas.drawRect(
      Rect.fromLTWH(center.dx - sw * 0.1, center.dy - sw / 2, r * 0.76, sw),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => false;
}
