import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_localizations.dart';
import 'screens/main_navigation_shell.dart';
import 'services/auth_service.dart';
import 'services/cloud_sync_service.dart';
import 'services/focus_controller.dart';
import 'services/launcher_icon_service.dart';
import 'services/notification_service.dart';
import 'services/storage_service.dart';
import 'services/wellbeing_service.dart';
import 'theme/app_theme.dart';
import 'theme/tokens.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint('Firebase.initializeApp fallback: $e');
  }
  await NotificationService.instance.init();
  final storageService = await StorageService.init();
  final wellbeingService = await WellbeingService.init();
  final authRepository = FirebaseAuthRepository();
  await authRepository.init();
  await storageService.setCurrentUserUid(authRepository.currentUser?.uid);
  final cloudSyncService = CloudSyncService(
    storage: storageService,
    wellbeing: wellbeingService,
  );
  await cloudSyncService.init();
  cloudSyncService.attachAutoPush();
  final focusController = FocusController(storageService);

  final initialThemeMode = storageService.loadThemeMode();
  final initialLocale = storageService.loadLocale();
  final initialPaletteId = storageService.loadThemeColorId();
  final initialAppIconKey = storageService.loadAppIconKey();
  await LauncherIconService.instance.syncLauncherIconIfNeeded(initialAppIconKey);

  runApp(Mizan360App(
    storageService: storageService,
    wellbeingService: wellbeingService,
    authRepository: authRepository,
    cloudSyncService: cloudSyncService,
    focusController: focusController,
    initialThemeMode: initialThemeMode,
    initialLocale: initialLocale,
    initialPaletteId: initialPaletteId,
  ));
}

class Mizan360App extends StatefulWidget {
  final StorageService storageService;
  final WellbeingService wellbeingService;
  final AuthRepository? authRepository;
  final CloudSyncService? cloudSyncService;
  final FocusController? focusController;
  final ThemeMode initialThemeMode;
  final Locale initialLocale;
  final MizanPaletteId? initialPaletteId;

  const Mizan360App({
    super.key,
    required this.storageService,
    required this.wellbeingService,
    this.authRepository,
    this.cloudSyncService,
    this.focusController,
    required this.initialThemeMode,
    required this.initialLocale,
    this.initialPaletteId,
  });

  @override
  State<Mizan360App> createState() => _Mizan360AppState();
}

class _Mizan360AppState extends State<Mizan360App> {
  late final ValueNotifier<ThemeMode> _themeModeNotifier;
  late final ValueNotifier<Locale> _localeNotifier;
  late final ValueNotifier<MizanPaletteId> _paletteNotifier;
  late final AuthRepository _authRepository;
  late final FocusController _focusController;

  @override
  void initState() {
    super.initState();
    _themeModeNotifier = ValueNotifier<ThemeMode>(widget.initialThemeMode);
    _localeNotifier = ValueNotifier<Locale>(widget.initialLocale);
    _paletteNotifier = ValueNotifier<MizanPaletteId>(
      widget.initialPaletteId ?? widget.storageService.loadPaletteId(),
    );
    _authRepository = widget.authRepository ?? FirebaseAuthRepository();
    _focusController = widget.focusController ?? FocusController(widget.storageService);
  }

  @override
  void dispose() {
    _themeModeNotifier.dispose();
    _localeNotifier.dispose();
    _paletteNotifier.dispose();
    if (widget.focusController == null) {
      _focusController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: _themeModeNotifier,
      builder: (context, currentThemeMode, _) {
        return ValueListenableBuilder<MizanPaletteId>(
          valueListenable: _paletteNotifier,
          builder: (context, currentPaletteId, _) {
            return ValueListenableBuilder<Locale>(
              valueListenable: _localeNotifier,
              builder: (context, currentLocale, _) {
                return MaterialApp(
                  title: 'Mizan 360',
                  debugShowCheckedModeBanner: false,
                  theme: AppTheme.themeFor(currentPaletteId, Brightness.light),
                  darkTheme: AppTheme.themeFor(currentPaletteId, Brightness.dark),
                  themeMode: currentThemeMode,
                  locale: currentLocale,
                  supportedLocales: const [
                    Locale('en'),
                    Locale('ar'),
                  ],
                  localizationsDelegates: const [
                    AppLocalizationsDelegate(),
                    GlobalMaterialLocalizations.delegate,
                    GlobalWidgetsLocalizations.delegate,
                    GlobalCupertinoLocalizations.delegate,
                  ],
                  builder: (context, child) {
                    if (child == null) return const SizedBox.shrink();
                    return ColoredBox(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      child: SafeArea(
                        top: false,
                        left: false,
                        right: false,
                        bottom: true,
                        child: child,
                      ),
                    );
                  },
                  home: MainNavigationShell(
                    storageService: widget.storageService,
                    wellbeingService: widget.wellbeingService,
                    authRepository: _authRepository,
                    cloudSyncService: widget.cloudSyncService,
                    focusController: _focusController,
                    themeModeNotifier: _themeModeNotifier,
                    localeNotifier: _localeNotifier,
                    paletteNotifier: _paletteNotifier,
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}
