import 'package:calm_companion/l10n/app_localizations.dart';
import 'package:calm_companion/models/alarm_mission.dart';
import 'package:calm_companion/models/wake_alarm.dart';
import 'package:calm_companion/screens/alarm_editor_screen.dart';
import 'package:calm_companion/screens/focus_hub_screen.dart';
import 'package:calm_companion/screens/more_customization_screen.dart';
import 'package:calm_companion/screens/wake_alarm_ring_screen.dart';
import 'package:calm_companion/services/focus_controller.dart';
import 'package:calm_companion/services/storage_service.dart';
import 'package:calm_companion/services/wake_alarm_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  tearDown(() {
    WakeAlarmService.instance.testHandler = null;
  });

  testWidgets('FocusHubScreen switches Timer | Alarms and remembers selection',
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

    await tester.pumpWidget(
      _wrap(
        FocusHubScreen(
          storageService: storage,
          focusController: focusController,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(storage.loadFocusSubTab(), 'timer');

    await tester.tap(find.text('Alarms'));
    await tester.pumpAndSettle();

    expect(storage.loadFocusSubTab(), 'alarms');
    expect(find.byKey(const Key('alarms_next_banner')), findsOneWidget);
    expect(find.text('No wake-up alarms yet'), findsOneWidget);

    focusController.dispose();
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
    await storage.saveFocusSubTab('alarms');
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

    await tester.pumpWidget(_wrap(const WakeAlarmRingScreen(alarm: alarm)));
    await tester.pump();

    // Initially ringing with Start Mission button
    expect(find.byKey(const Key('start_mission_btn')), findsOneWidget);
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
    // Removed features must NOT exist
    expect(find.text('Strict mode'), findsNothing);
    expect(find.text('Optional links'), findsNothing);
    expect(find.text('Test alarm in 1 minute'), findsNothing);
    // Mission counter 0/5
    expect(find.text('0/5'), findsOneWidget);

    // Open Mission bottom sheet and verify all 8 missions + zero PRO/HOT/BEST badges
    await tester.ensureVisible(find.byKey(const Key('alarm_mission_slot_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('alarm_mission_slot_0')));
    await tester.pumpAndSettle();

    expect(find.text('Mission'), findsOneWidget);
    expect(find.text('Find Color Tiles'), findsOneWidget);
    expect(find.text('Typing'), findsOneWidget);
    expect(find.text('Math'), findsOneWidget);
    expect(find.text('Wake your body'), findsOneWidget);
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
