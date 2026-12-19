import 'package:calm_companion/l10n/app_localizations.dart';
import 'package:calm_companion/models/alarm_mission.dart';
import 'package:calm_companion/models/wake_alarm.dart';
import 'package:calm_companion/screens/alarm_editor_screen.dart';
import 'package:calm_companion/screens/focus_hub_screen.dart';
import 'package:calm_companion/screens/main_navigation_shell.dart';
import 'package:calm_companion/screens/more_customization_screen.dart';
import 'package:calm_companion/screens/wake_alarm_ring_screen.dart';
import 'package:calm_companion/services/auth_service.dart';
import 'package:calm_companion/services/focus_controller.dart';
import 'package:calm_companion/services/storage_service.dart';
import 'package:calm_companion/services/wake_alarm_service.dart';
import 'package:calm_companion/services/wellbeing_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAuthRepository implements AuthRepository {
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

Widget _wrap(Widget child, {Locale locale = const Locale('en')}) {
  return MaterialApp(
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('ar')],
    localizationsDelegates: const [
      AppLocalizationsDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: child,
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SystemChannels.system.setMessageHandler(null);
  });

  tearDown(() {
    WakeAlarmService.instance.testHandler = null;
  });

  testWidgets(
      'FocusHubScreen always defaults to Focus and resets on tab switch without persisting Alarms',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(
      prefs,
      scheduleReminder: (_) async {},
      cancelReminder: (_) async {},
    );
    // Even if legacy prefs contain 'alarms', FocusHubScreen must start on Focus.
    await storage.saveFocusSubTab('alarms');
    final focusController = FocusController(storage);
    WakeAlarmService.instance.testHandler = (m, [a]) async => true;

    await tester.pumpWidget(
      _wrap(
        FocusHubScreen(
          storageService: storage,
          focusController: focusController,
          isActiveTab: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final seg = tester.widget<SegmentedButton<String>>(
      find.byKey(const Key('focus_hub_segment')),
    );
    expect(seg.selected, {'timer'});
    expect(find.byKey(const Key('alarms_next_banner')), findsNothing);

    // User can still switch to Alarms manually while staying inside Timer tab.
    await tester.tap(find.text('Alarms'));
    await tester.pumpAndSettle();
    final segAfterTap = tester.widget<SegmentedButton<String>>(
      find.byKey(const Key('focus_hub_segment')),
    );
    expect(segAfterTap.selected, {'alarms'});
    expect(find.byKey(const Key('alarms_next_banner')), findsOneWidget);
    expect(find.text('No wake-up alarms yet'), findsOneWidget);

    // Switching away and returning resets back to Focus ('timer').
    await tester.pumpWidget(
      _wrap(
        FocusHubScreen(
          storageService: storage,
          focusController: focusController,
          isActiveTab: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _wrap(
        FocusHubScreen(
          storageService: storage,
          focusController: focusController,
          isActiveTab: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final segAfterReturn = tester.widget<SegmentedButton<String>>(
      find.byKey(const Key('focus_hub_segment')),
    );
    expect(segAfterReturn.selected, {'timer'});

    // Also verify switching to Alarms does not overwrite stored sub-tab key.
    await storage.saveFocusSubTab('timer');
    await tester.tap(find.text('Alarms'));
    await tester.pumpAndSettle();
    expect(storage.loadFocusSubTab(), 'timer');

    focusController.dispose();
  });

  testWidgets(
      'MainNavigationShell resets Timer segment to Focus on tab change and app pause/resume',
      (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({'mizan_locale': 'en'});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(
      prefs,
      scheduleReminder: (_) async {},
      cancelReminder: (_) async {},
    );
    final wellbeing = WellbeingService(prefs);
    final focusController = FocusController(storage);
    final themeNotifier = ValueNotifier(ThemeMode.light);
    final localeNotifier = ValueNotifier(const Locale('en'));
    WakeAlarmService.instance.testHandler = (m, [a]) async {
      if (m == 'getActiveRingingAlarm') return null;
      if (m == 'consumeFiredOneShotWakeAlarms') return <String>[];
      return true;
    };

    await tester.pumpWidget(
      _wrap(
        MainNavigationShell(
          storageService: storage,
          wellbeingService: wellbeing,
          authRepository: _TestAuthRepository(),
          focusController: focusController,
          themeModeNotifier: themeNotifier,
          localeNotifier: localeNotifier,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Open Timer tab -> starts on Focus
    await tester.tap(find.byKey(const Key('nav_tab_focus')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester
          .widget<SegmentedButton<String>>(
            find.byKey(const Key('focus_hub_segment')),
          )
          .selected,
      {'timer'},
    );

    // Manually switch to Alarms, navigate to Today, then return to Timer -> resets to Focus
    await tester.tap(find.text('Alarms'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      tester
          .widget<SegmentedButton<String>>(
            find.byKey(const Key('focus_hub_segment')),
          )
          .selected,
      {'alarms'},
    );

    await tester.tap(find.byKey(const Key('nav_tab_today')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('nav_tab_focus')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester
          .widget<SegmentedButton<String>>(
            find.byKey(const Key('focus_hub_segment')),
          )
          .selected,
      {'timer'},
    );

    // Manually switch to Alarms, navigate to Me/Settings, then return to Timer -> resets to Focus
    await tester.tap(find.text('Alarms'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('nav_tab_me')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('nav_tab_focus')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester
          .widget<SegmentedButton<String>>(
            find.byKey(const Key('focus_hub_segment')),
          )
          .selected,
      {'timer'},
    );

    // Manually switch to Alarms, simulate background pause -> resume -> resets to Focus
    await tester.tap(find.text('Alarms'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      tester
          .widget<SegmentedButton<String>>(
            find.byKey(const Key('focus_hub_segment')),
          )
          .selected,
      {'alarms'},
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      tester
          .widget<SegmentedButton<String>>(
            find.byKey(const Key('focus_hub_segment')),
          )
          .selected,
      {'timer'},
    );

    focusController.dispose();
    themeNotifier.dispose();
    localeNotifier.dispose();
  });

  testWidgets('Alarms list uses 3-dot overflow menu for Delete, Preview, Skip once, Duplicate',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(
      prefs,
      scheduleReminder: (_) async {},
      cancelReminder: (_) async {},
    );
    final focusController = FocusController(storage);
    WakeAlarmService.instance.testHandler = (m, [a]) async => true;

    await storage.saveWakeAlarm(
      const WakeAlarm(
        id: 'w1',
        hour: 18,
        minute: 30,
        weekdays: [1, 2, 3, 4, 5],
        label: 'Evening',
        createdAtMs: 1,
        updatedAtMs: 1,
      ),
    );

    await tester.pumpWidget(
      _wrap(
        FocusHubScreen(
          storageService: storage,
          focusController: focusController,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Alarms'));
    await tester.pumpAndSettle();

    expect(find.text('6:30 PM'), findsOneWidget);
    expect(find.text('Evening'), findsOneWidget);

    await tester.tap(find.byKey(const Key('alarm_switch_w1')));
    await tester.pumpAndSettle();
    expect(storage.loadWakeAlarms().first.enabled, isFalse);

    // Open 3-dot menu and test Duplicate
    await tester.tap(find.byKey(const Key('alarm_menu_btn_w1')));
    await tester.pumpAndSettle();
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Preview alarm'), findsOneWidget);
    expect(find.text('Skip once'), findsOneWidget);
    expect(find.text('Duplicate alarm'), findsOneWidget);
    await tester.tap(find.byKey(const Key('alarm_menu_duplicate_w1')));
    await tester.pumpAndSettle();
    expect(storage.loadWakeAlarms(), hasLength(2));

    // Skip once
    await tester.tap(find.byKey(const Key('alarm_menu_btn_w1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('alarm_menu_skip_w1')));
    await tester.pumpAndSettle();
    expect(storage.loadWakeAlarms().firstWhere((a) => a.id == 'w1').skipOnceDateKey, isNotNull);

    // Delete & Undo
    await tester.tap(find.byKey(const Key('alarm_menu_btn_w1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('alarm_menu_delete_w1')));
    await tester.pumpAndSettle();
    expect(storage.loadWakeAlarms(), hasLength(1));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(storage.loadWakeAlarms(), hasLength(2));

    focusController.dispose();
  });

  testWidgets('WakeAlarmRingScreen Start Mission flow -> 10s bar -> Math custom keypad',
      (tester) async {
    WakeAlarmService.instance.testHandler = (m, [a]) async => true;
    const alarm = WakeAlarm(
      id: 'ring1',
      hour: 7,
      minute: 0,
      label: 'Morning',
      missions: [AlarmMission(type: AlarmMissionType.math)],
      createdAtMs: 1,
      updatedAtMs: 1,
    );

    await tester.pumpWidget(
      _wrap(const WakeAlarmRingScreen(alarm: alarm, isPreview: false)),
    );
    await tester.pump();

    // Real alarm with missions: ONLY Start Mission button — NO Snooze, NO direct Stop/Close bypass
    expect(find.byKey(const Key('start_mission_btn')), findsOneWidget);
    expect(find.byKey(const Key('ring_snooze_btn')), findsNothing);
    expect(find.byKey(const Key('preview_ring_close_btn')), findsNothing);
    expect(find.byKey(const Key('mission_10s_progress_bar')), findsNothing);

    // Press Start Mission -> enters Math screen with 10s white bar & custom keypad
    await tester.tap(find.byKey(const Key('start_mission_btn')));
    await tester.pump();
    expect(find.byKey(const Key('mission_10s_progress_bar')), findsOneWidget);
    expect(find.byKey(const Key('math_answer_box')), findsOneWidget);
    expect(find.byKey(const Key('math_key_7')), findsOneWidget);
    expect(find.byKey(const Key('math_key_backspace')), findsOneWidget);
    expect(find.byKey(const Key('math_key_submit')), findsOneWidget);

    await tester.tap(find.byKey(const Key('math_key_4')));
    await tester.tap(find.byKey(const Key('math_key_2')));
    await tester.pump();
    expect(find.text('42'), findsOneWidget);
  });

  testWidgets(
      'WakeAlarmRingScreen shows lock-screen wallpaper while ringing and unmounts it during missions',
      (tester) async {
    WakeAlarmService.instance.testHandler = (m, [a]) async => true;
    // Valid 1x1 transparent PNG data URI
    const png1x1 =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
    const alarm = WakeAlarm(
      id: 'ring_wp_1',
      hour: 6,
      minute: 45,
      label: 'Fajr',
      wallpaperPath: png1x1,
      missions: [AlarmMission(type: AlarmMissionType.math)],
      createdAtMs: 1,
      updatedAtMs: 1,
    );

    await tester.pumpWidget(
      _wrap(const WakeAlarmRingScreen(alarm: alarm, isPreview: true)),
    );
    await tester.pump();

    // Ringing with custom wallpaper: full-bleed wallpaper visible, alarm icon hidden
    expect(find.byKey(const Key('alarm_ring_wallpaper_image')), findsOneWidget);
    expect(find.byIcon(Icons.alarm_rounded), findsNothing);
    expect(find.text('Fajr'), findsOneWidget);
    expect(find.byKey(const Key('start_mission_btn')), findsOneWidget);

    // Entering mission screen unmounts wallpaper completely (single solid dark background)
    await tester.tap(find.byKey(const Key('start_mission_btn')));
    await tester.pump();
    expect(find.byKey(const Key('alarm_ring_wallpaper_image')), findsNothing);
    expect(find.byKey(const Key('mission_10s_progress_bar')), findsOneWidget);
  });

  testWidgets(
      'AlarmEditorScreen uses 12h wheel, clean menu rows, Mission sheet (no badges) & 3s sound preview',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'guest_mizan_start_of_week': DateTime.sunday,
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(
      prefs,
      scheduleReminder: (_) async {},
      cancelReminder: (_) async {},
    );
    final previewCalls = <Map<String, dynamic>>[];
    WakeAlarmService.instance.testHandler = (method, [args]) async {
      if (method == 'previewWakeAlarmSound' && args is Map) {
        previewCalls.add(Map<String, dynamic>.from(args));
      }
      return true;
    };

    await tester.pumpWidget(
      _wrap(AlarmEditorScreen(storageService: storage)),
    );
    await tester.pumpAndSettle();

    // Name at VERY TOP -> Countdown -> 12h Time Wheel -> Repeat -> Missions
    final labelY =
        tester.getTopLeft(find.byKey(const Key('alarm_section_label'))).dy;
    final countdownY =
        tester.getTopLeft(find.byKey(const Key('alarm_countdown_subtitle'))).dy;
    final wheelY =
        tester.getTopLeft(find.byKey(const Key('alarm_section_time_wheel'))).dy;
    expect(labelY, lessThan(countdownY));
    expect(countdownY, lessThan(wheelY));

    // Strictly 12-hour AM/PM period wheel present
    expect(find.byKey(const Key('alarm_wheel_period')), findsOneWidget);
    // Simplified top header: no "Wake-up alarm" title, no sun icon, no pencil edit icon
    expect(find.text('Wake-up alarm'), findsNothing);
    expect(find.byIcon(Icons.wb_sunny_outlined), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    // Removed features must NOT exist
    expect(find.text('Strict mode'), findsNothing);
    expect(find.text('Optional links'), findsNothing);
    expect(find.text('Test alarm in 1 minute'), findsNothing);
    // Mission counter 0/5 and all 5 mission slots strictly equal size
    expect(find.text('0/5'), findsOneWidget);
    final slot0Size = tester.getSize(find.byKey(const Key('alarm_mission_slot_0')));
    final slot4Size = tester.getSize(find.byKey(const Key('alarm_mission_slot_4')));
    expect(slot4Size.width, closeTo(slot0Size.width, 0.5));
    expect(slot4Size.height, closeTo(slot0Size.height, 0.5));

    // Open Mission bottom sheet and verify remaining 5 missions (Step, Squat, Photo removed) + zero badges
    await tester.ensureVisible(find.byKey(const Key('alarm_mission_slot_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('alarm_mission_slot_0')));
    await tester.pumpAndSettle();

    expect(find.text('Mission'), findsOneWidget);
    expect(find.text('Find Color Tiles'), findsOneWidget);
    expect(find.text('Typing'), findsOneWidget);
    expect(find.text('Math'), findsOneWidget);
    expect(find.text('Wake your body'), findsOneWidget);
    expect(find.text('Step'), findsNothing);
    expect(find.text('Squat'), findsNothing);
    expect(find.text('Photo'), findsNothing);
    expect(find.text('PRO'), findsNothing);
    expect(find.text('HOT'), findsNothing);
    expect(find.text('BEST'), findsNothing);

    await tester.tap(find.byKey(const Key('mission_sheet_close')));
    await tester.pumpAndSettle();

    // Scroll to Sound row, open Sound sheet, tap a sound -> triggers 3s preview
    final listFinder = find.byKey(const Key('alarm_editor_list'));
    final listScrollable = tester.state<ScrollableState>(
      find.descendant(of: listFinder, matching: find.byType(Scrollable)).first,
    );
    listScrollable.position.jumpTo(listScrollable.position.maxScrollExtent);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('alarm_row_sound')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('sound_item_alarm_siren')));
    await tester.pump();
    expect(previewCalls, isNotEmpty);
    expect(previewCalls.last['soundId'], 'alarm_siren');
    expect(previewCalls.last['durationMs'], 3000);

    // Close sheet cleanly so 3s timer is cancelled before test ends
    await tester.tap(find.byIcon(Icons.close_rounded).last);
    await tester.pumpAndSettle();
  });

  testWidgets(
      'MoreCustomizationScreen shows Completed Habits Display (Move to Bottom / Keep in Place)',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(
      prefs,
      scheduleReminder: (_) async {},
      cancelReminder: (_) async {},
    );

    await tester.pumpWidget(
      _wrap(MoreCustomizationScreen(storageService: storage)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Completed Habits Display'), findsOneWidget);
    expect(find.text('Move to Bottom'), findsOneWidget);
    expect(find.text('Keep in Place'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const Key('completed_display_inline_radio')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('completed_display_inline_radio')));
    await tester.pumpAndSettle();
    expect(storage.loadCompletedHabitsDisplayMode(), 'inline');
  });
}
