import 'dart:math' as math;
import 'package:calm_companion/l10n/app_localizations.dart';
import 'package:calm_companion/main.dart';
import 'package:calm_companion/models/app_usage_info.dart';
import 'package:calm_companion/screens/settings_screen.dart';
import 'package:calm_companion/screens/wellbeing_screen.dart';
import 'package:calm_companion/services/auth_service.dart';
import 'package:calm_companion/services/storage_service.dart';
import 'package:calm_companion/services/wellbeing_service.dart';
import 'package:calm_companion/theme/app_icon_catalog.dart';
import 'package:calm_companion/theme/tokens.dart';
import 'package:calm_companion/widgets/animated_nav_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _relativeLuminance(Color c) {
  double lin(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

double _contrastRatio(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

class _FakeAuthRepository implements AuthRepository {
  @override
  AuthUser? get currentUser => null;

  @override
  Stream<AuthUser?> get authStateChanges => const Stream.empty();

  @override
  bool get isConfigured => false;

  @override
  String? get configurationError => null;

  @override
  Future<void> init() async {}

  @override
  Future<AuthResult> signInWithGoogle() async =>
      const AuthFailure('Not configured in test');

  @override
  Future<AuthResult> switchAccount() async =>
      const AuthFailure('Not configured in test');

  @override
  Future<void> signOut() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SystemChannels.system.setMessageHandler(null);
  });

  group('Decoupled App Icon & Theme Color Persistence + Migration', () {
    test('icon and theme color persist under separate keys independently',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);

      expect(storage.loadAppIconKey(), AppIconCatalog.defaultKey);
      expect(storage.loadThemeColorId(), MizanPaletteId.mizan);

      // Changing app icon does NOT change theme color
      await storage.saveAppIconKey('auroraViolet');
      expect(storage.loadAppIconKey(), 'auroraViolet');
      expect(storage.loadThemeColorId(), MizanPaletteId.mizan);
      expect(
        prefs.getString(StorageService.keySelectedAppIcon),
        'auroraViolet',
      );
      expect(prefs.getString(StorageService.keySelectedThemeColor), isNull);

      // Changing theme color does NOT change app icon
      await storage.saveThemeColorId(MizanPaletteId.teal);
      expect(storage.loadThemeColorId(), MizanPaletteId.teal);
      expect(storage.loadAppIconKey(), 'auroraViolet');
      expect(prefs.getString(StorageService.keySelectedThemeColor), 'teal');
    });

    test('legacy combined mizan_palette_id migrates additively without data loss',
        () async {
      SharedPreferences.setMockInitialValues({
        'mizan_palette_id': 'orange',
      });
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);

      // Both decoupled values inherit legacy selection
      expect(storage.loadAppIconKey(), 'orange');
      expect(storage.loadThemeColorId(), MizanPaletteId.orange);
      // Legacy key is preserved intact (additive migration)
      expect(prefs.getString('mizan_palette_id'), 'orange');
      expect(prefs.getString(StorageService.keySelectedAppIcon), 'orange');
      expect(prefs.getString(StorageService.keySelectedThemeColor), 'orange');

      // Overriding only icon leaves theme color at migrated value
      await storage.saveAppIconKey('midnightObsidian');
      expect(storage.loadAppIconKey(), 'midnightObsidian');
      expect(storage.loadThemeColorId(), MizanPaletteId.orange);
    });

    test('AppIconCatalog has 16+ data-driven options and safe fallback', () {
      expect(AppIconCatalog.all.length, greaterThanOrEqualTo(16));
      final keys = AppIconCatalog.all.map((e) => e.key).toSet();
      expect(keys.length, AppIconCatalog.all.length);
      expect(AppIconCatalog.normalizeKey('nonexistent_key'), 'mizan');
      expect(AppIconCatalog.normalizeKey(null), 'mizan');
      expect(AppIconCatalog.byKey('royalGold').category, AppIconCategory.gradient);
    });

    test('stronger theme colors meet WCAG AA >= 4.5:1 contrast in light & dark',
        () {
      for (final palette in MizanTokens.palettes) {
        for (final brightness in [Brightness.light, Brightness.dark]) {
          final c = palette.colorsFor(brightness);
          expect(
            _contrastRatio(c.textPrimary, c.card),
            greaterThanOrEqualTo(4.5),
            reason: '${palette.id.name} $brightness textPrimary on card',
          );
          expect(
            _contrastRatio(c.textSecondary, c.bg),
            greaterThanOrEqualTo(4.5),
            reason: '${palette.id.name} $brightness textSecondary on bg',
          );
          expect(
            _contrastRatio(c.primary, c.card),
            greaterThanOrEqualTo(4.5),
            reason: '${palette.id.name} $brightness primary on card',
          );
        }
      }
    });
  });

  group('UI & Integration: Me Tab, Tab Animations, Independent Pickers', () {
    testWidgets('SettingsScreen icon picker and color picker work independently',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();
      final themeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);
      final localeNotifier = ValueNotifier<Locale>(const Locale('en'));
      final paletteNotifier =
          ValueNotifier<MizanPaletteId>(MizanPaletteId.mizan);

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: SettingsScreen(
            storageService: storage,
            authRepository: _FakeAuthRepository(),
            themeModeNotifier: themeNotifier,
            localeNotifier: localeNotifier,
            paletteNotifier: paletteNotifier,
            onSettingsChanged: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Title is "Me" in English
      expect(find.text('Me'), findsOneWidget);
      // Permissions and Widget Color were removed from Settings
      expect(find.text('Permissions'), findsNothing);
      expect(find.text('Widget Color'), findsNothing);

      // Scroll to the compact App Icon tile, open bottom sheet, and tap an icon option
      final mainScrollable = find.byType(Scrollable).first;
      final iconTileFinder = find.byKey(const Key('appearance_app_icon_tile'));
      await tester.scrollUntilVisible(
        iconTileFinder,
        300,
        scrollable: mainScrollable,
      );
      await tester.ensureVisible(iconTileFinder);
      await tester.pumpAndSettle();
      await tester.tap(iconTileFinder);
      await tester.pumpAndSettle();

      final iconFinder = find.byKey(const Key('app_icon_option_auroraViolet'));
      await tester.ensureVisible(iconFinder);
      await tester.pumpAndSettle();
      await tester.tap(iconFinder);
      await tester.pumpAndSettle();

      expect(storage.loadAppIconKey(), 'auroraViolet');
      expect(paletteNotifier.value, MizanPaletteId.mizan);
      expect(storage.loadThemeColorId(), MizanPaletteId.mizan);

      // Scroll to compact Theme Color tile, open bottom sheet, and tap a different color
      final colorTileFinder = find.byKey(const Key('appearance_theme_color_tile'));
      await Scrollable.ensureVisible(
        tester.element(colorTileFinder),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(colorTileFinder);
      await tester.pumpAndSettle();

      final colorFinder = find.byKey(const Key('theme_color_option_teal'));
      await Scrollable.ensureVisible(
        tester.element(colorFinder),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(colorFinder);
      await tester.pumpAndSettle();

      expect(paletteNotifier.value, MizanPaletteId.teal);
      expect(storage.loadThemeColorId(), MizanPaletteId.teal);
      // App icon stays untouched
      expect(storage.loadAppIconKey(), 'auroraViolet');

      themeNotifier.dispose();
      localeNotifier.dispose();
      paletteNotifier.dispose();
    });

    testWidgets(
        'Bottom navigation shows Me tab and triggers Today, Focus, Wellbeing, Me animations',
        (tester) async {
      SharedPreferences.setMockInitialValues({'mizan_locale': 'en'});
      final storage = await StorageService.init();
      final wellbeing = await WellbeingService.init();

      await tester.pumpWidget(
        Mizan360App(
          storageService: storage,
          wellbeingService: wellbeing,
          authRepository: _FakeAuthRepository(),
          initialThemeMode: ThemeMode.light,
          initialLocale: const Locale('en'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // "Me" tab replaces "Settings"
      expect(find.byKey(const Key('nav_tab_me')), findsOneWidget);
      expect(find.text('Me'), findsOneWidget);
      expect(find.text('Settings'), findsNothing);

      // 1. Tap Today tab -> triggers calendar page flip revealing next day
      await tester.tap(find.byKey(const Key('nav_tab_today')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(TodayCalendarNavIcon), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 350));

      // 2. Tap Focus tab -> triggers alarm clock 360-deg + wiggle (visual only)
      await tester.tap(find.byKey(const Key('nav_tab_focus')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(FocusClockNavIcon), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 350));

      // 3. Tap Wellbeing tab -> keeps existing 3D flip animation
      await tester.tap(find.byKey(const Key('nav_tab_wellbeing')));
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const Key('nav_tab_wellbeing')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 450));

      // 4. Tap Me tab -> triggers profile silhouette rise animation & opens Me screen
      await tester.tap(find.byKey(const Key('nav_tab_me')));
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byType(MeProfileNavIcon), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));

      // Screen title is "Me"
      expect(find.text('Me'), findsAtLeastNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'WellbeingScreen hides permission card when all granted and shows it when revoked',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fakeWellbeing = _FakeWellbeingService(prefs, hasUsage: false);

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: WellbeingScreen(wellbeingService: fakeWellbeing),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('wellbeing_permissions_card')),
        findsOneWidget,
      );

      fakeWellbeing.hasUsage = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('wellbeing_permissions_card')),
        findsNothing,
      );
      expect(find.text('Total Screen Time'), findsOneWidget);
      expect(find.text('WhatsApp'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _FakeWellbeingService extends WellbeingService {
  bool hasUsage;

  _FakeWellbeingService(super.prefs, {required this.hasUsage});

  @override
  bool get isAndroidNative => true;

  @override
  Future<bool> hasUsagePermission() async => hasUsage;

  @override
  Future<bool> hasOverlayPermission() async => true;

  @override
  Future<bool> hasFullScreenIntentPermission() async => true;

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => true;

  @override
  Future<bool> hasNotificationPermission() async => true;

  @override
  Future<bool> hasExactAlarmPermission() async => true;

  @override
  Future<bool> hasAccessibilityPermission() async => true;

  @override
  Future<UsageRangeResult> getUsageForRange(String range, int offset) async {
    return UsageRangeResult(
      apps: [
        AppUsageInfo(
          packageName: 'com.whatsapp',
          appName: 'WhatsApp',
          icon: Icons.chat_bubble_outline_rounded,
          usedMinutesToday: 45,
        ),
      ],
      excludedApps: const [],
      chartPoints: const [10, 20, 15],
    );
  }

  @override
  Future<List<double>> getUsageBuckets(String range, int offset) async =>
      List<double>.filled(48, 5.0);

  @override
  Future<List<AppUsageInfo>> getInstalledApps() async => [
        AppUsageInfo(
          packageName: 'com.whatsapp',
          appName: 'WhatsApp',
          icon: Icons.chat_bubble_outline_rounded,
          usedMinutesToday: 45,
        ),
      ];

  @override
  Future<List<AppUsageInfo>> getWebsiteUsageToday({DateTime? now}) async =>
      const [];

  @override
  Future<void> syncAllRulesToNative() async {
    await sanitizeGroupedStandaloneConflicts();
  }
}
