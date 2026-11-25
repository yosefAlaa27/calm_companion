import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_localizations.dart';
import 'screens/main_navigation_shell.dart';
import 'services/notification_service.dart';
import 'services/storage_service.dart';
import 'services/wellbeing_service.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.instance.init();
  final storageService = await StorageService.init();
  final wellbeingService = await WellbeingService.init();

  final initialThemeMode = storageService.loadThemeMode();
  final initialLocale = storageService.loadLocale();

  runApp(Mizan360App(
    storageService: storageService,
    wellbeingService: wellbeingService,
    initialThemeMode: initialThemeMode,
    initialLocale: initialLocale,
  ));
}

class Mizan360App extends StatefulWidget {
  final StorageService storageService;
  final WellbeingService wellbeingService;
  final ThemeMode initialThemeMode;
  final Locale initialLocale;

  const Mizan360App({
    super.key,
    required this.storageService,
    required this.wellbeingService,
    required this.initialThemeMode,
    required this.initialLocale,
  });

  @override
  State<Mizan360App> createState() => _Mizan360AppState();
}

class _Mizan360AppState extends State<Mizan360App> {
  late final ValueNotifier<ThemeMode> _themeModeNotifier;
  late final ValueNotifier<Locale> _localeNotifier;

  @override
  void initState() {
    super.initState();
    _themeModeNotifier = ValueNotifier<ThemeMode>(widget.initialThemeMode);
    _localeNotifier = ValueNotifier<Locale>(widget.initialLocale);
  }

  @override
  void dispose() {
    _themeModeNotifier.dispose();
    _localeNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: _themeModeNotifier,
      builder: (context, currentThemeMode, _) {
        return ValueListenableBuilder<Locale>(
          valueListenable: _localeNotifier,
          builder: (context, currentLocale, _) {
            return MaterialApp(
              title: 'Mizan 360 (ميزان 360)',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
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
              home: MainNavigationShell(
                storageService: widget.storageService,
                wellbeingService: widget.wellbeingService,
                themeModeNotifier: _themeModeNotifier,
                localeNotifier: _localeNotifier,
              ),
            );
          },
        );
      },
    );
  }
}
