import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:calm_companion/l10n/app_localizations.dart';
import 'package:calm_companion/models/habit.dart';
import 'package:calm_companion/screens/settings_screen.dart';
import 'package:calm_companion/services/auth_service.dart';
import 'package:calm_companion/services/habit_ordering.dart';
import 'package:calm_companion/services/notification_action_handler.dart';
import 'package:calm_companion/services/notification_service.dart';
import 'package:calm_companion/services/storage_service.dart';
import 'package:calm_companion/theme/app_theme.dart';
import 'package:calm_companion/theme/tokens.dart';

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
      const AuthFailure('Not configured');
  @override
  Future<AuthResult> switchAccount() async =>
      const AuthFailure('Not configured');
  @override
  Future<void> signOut() async {}
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Item 2 - Theme recoloring across Settings and codebase', () {
    testWidgets(
      'SettingsScreen uses active palette primary (never purple) under 3 non-purple themes',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = StorageService(prefs);
        final auth = _FakeAuthRepository();

        final testCases = <(MizanPaletteId, Brightness)>[
          (MizanPaletteId.teal, Brightness.dark),
          (MizanPaletteId.orange, Brightness.light),
          (MizanPaletteId.blue, Brightness.dark),
        ];

        for (final (paletteId, brightness) in testCases) {
          final expectedPrimary =
              MizanTokens.paletteFor(paletteId).colorsFor(brightness).primary;
          final themeModeNotifier = ValueNotifier<ThemeMode>(
            brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
          );
          final localeNotifier = ValueNotifier<Locale>(const Locale('en'));
          final paletteNotifier = ValueNotifier<MizanPaletteId>(paletteId);

          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey('$paletteId-$brightness'),
              locale: const Locale('en'),
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: const [
                AppLocalizationsDelegate(),
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: AppTheme.themeFor(paletteId, Brightness.light),
              darkTheme: AppTheme.themeFor(paletteId, Brightness.dark),
              themeMode: themeModeNotifier.value,
              home: SettingsScreen(
                storageService: storage,
                authRepository: auth,
                themeModeNotifier: themeModeNotifier,
                localeNotifier: localeNotifier,
                paletteNotifier: paletteNotifier,
                onSettingsChanged: () {},
              ),
            ),
          );
          await tester.pumpAndSettle();

          final ctx = tester.element(find.byType(SettingsScreen));
          final theme = Theme.of(ctx);
          expect(theme.colorScheme.primary, expectedPrimary);

          // Switch thumb when selected must use active palette primary
          final selectedThumb = theme.switchTheme.thumbColor?.resolve({
            WidgetState.selected,
          });
          expect(selectedThumb, expectedPrimary);

          final listScrollable = find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first;

          // Scroll to "More customization" icon and assert it uses theme primary
          await tester.scrollUntilVisible(
            find.byIcon(Icons.tune_rounded),
            200,
            scrollable: listScrollable,
          );
          final tuneIcon = tester.widget<Icon>(find.byIcon(Icons.tune_rounded));
          expect(tuneIcon.color, expectedPrimary);

          // Scroll to Appearance radio check icon and assert it uses theme primary
          await tester.scrollUntilVisible(
            find.byIcon(Icons.brightness_auto_rounded),
            200,
            scrollable: listScrollable,
          );
          final checkIcons = tester
              .widgetList<Icon>(find.byIcon(Icons.check_rounded))
              .where((i) => i.color != null)
              .toList();
          expect(checkIcons, isNotEmpty);
          for (final icon in checkIcons) {
            expect(icon.color, expectedPrimary);
          }

          themeModeNotifier.dispose();
          localeNotifier.dispose();
          paletteNotifier.dispose();
        }
      },
    );

    test('No hardcoded purple constants appear in screens/widgets outside allowlist', () {
      const allowlist = <String>{
        'confetti_overlay.dart', // multi-color celebration particles
        'mizan_logo.dart', // static brand logo mark
      };
      final forbiddenRx = RegExp(
        r'MizanColors\.primaryLavender|Colors\.(deepPurple|purple|indigo)|0xFF(5B4BDB|8C82F0|7C3AED|6200EA|B388FF)',
      );
      final violations = <String>[];

      for (final dirPath in ['lib/screens', 'lib/widgets']) {
        for (final entity in Directory(dirPath).listSync()) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final name = entity.uri.pathSegments.last;
          if (allowlist.contains(name)) continue;
          final lines = entity.readAsLinesSync();
          for (int i = 0; i < lines.length; i++) {
            final line = lines[i].trim();
            if (line.startsWith('//')) continue;
            if (forbiddenRx.hasMatch(line)) {
              violations.add('$name:${i + 1}: $line');
            }
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason: 'Hardcoded purple colors found:\n${violations.join('\n')}',
      );
    });
  });

  group('Item 3 - Shared habit ordering for Today and Home Widget', () {
    final today = DateTime(2026, 12, 17);

    test('Custom order overrides period sorting, handles new and deleted habits', () {
      final hMorning = Habit(
        id: 'h_morning',
        title: 'Morning',
        periods: const [HabitPeriod.morning],
      );
      final hEvening = Habit(
        id: 'h_evening',
        title: 'Evening',
        periods: const [HabitPeriod.evening],
      );
      final hNew = Habit(
        id: 'h_new',
        title: 'Brand New',
        periods: const [HabitPeriod.afternoon],
      );

      final ordered = orderHabitsForDate(
        [hMorning, hEvening, hNew],
        date: today,
        startOfWeek: 6,
        sortMode: 'custom',
        completedDisplayMode: 'custom',
        customOrder: const ['h_deleted_id', 'h_evening', 'h_morning'],
      );

      expect(
        ordered.map((h) => h.id).toList(),
        ['h_evening', 'h_morning', 'h_new'],
      );
    });

    test('StorageService.syncHomeWidget exports widget_snapshot in exact custom order', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);

      final h1 = Habit(id: 'a', title: 'Alpha', periods: const [HabitPeriod.morning]);
      final h2 = Habit(id: 'b', title: 'Beta', periods: const [HabitPeriod.evening]);
      final h3 = Habit(id: 'c', title: 'Gamma', periods: const [HabitPeriod.afternoon]);

      await storage.saveAllHabits([h1, h2, h3]);
      await storage.saveHabitSortMode('custom');
      await storage.saveCompletedHabitsDisplayMode('custom');
      await storage.saveCustomHabitOrder(['b', 'c', 'a']);

      final raw = prefs.getString('widget_snapshot');
      expect(raw, isNotNull);
      final decoded = (jsonDecode(raw!) as List<dynamic>)
          .map((e) => (e as Map<String, dynamic>)['id'] as String)
          .toList();
      expect(decoded, ['b', 'c', 'a']);
    });
  });

  group('Item 4 - Snooze duration labels (AR/EN) and computed delay', () {
    test('Option and action labels use proper Arabic plural forms and English values', () {
      expect(formatSnoozeOptionLabel(1, localeCode: 'ar'), 'دقيقة');
      expect(formatSnoozeOptionLabel(2, localeCode: 'ar'), 'دقيقتان');
      expect(formatSnoozeOptionLabel(5, localeCode: 'ar'), '5 دقائق');
      expect(formatSnoozeOptionLabel(10, localeCode: 'ar'), '10 دقائق');
      expect(formatSnoozeOptionLabel(15, localeCode: 'ar'), '15 دقيقة');
      expect(formatSnoozeOptionLabel(20, localeCode: 'ar'), '20 دقيقة');
      expect(formatSnoozeOptionLabel(25, localeCode: 'ar'), '25 دقيقة');
      expect(formatSnoozeOptionLabel(30, localeCode: 'ar'), '30 دقيقة');

      for (final m in kSnoozeMinuteOptions) {
        expect(formatSnoozeOptionLabel(m, localeCode: 'en'), '$m min');
        expect(
          formatSnoozeActionLabel(m, localeCode: 'en'),
          'Remind in $m min',
        );
        expect(
          formatSnoozeActionLabel(m, localeCode: 'en', longForm: true),
          'Remind me again in $m minutes',
        );
      }

      expect(formatSnoozeActionLabel(1, localeCode: 'ar'), 'ذكّرني بعد دقيقة');
      expect(formatSnoozeActionLabel(2, localeCode: 'ar'), 'ذكّرني بعد دقيقتين');
      expect(formatSnoozeActionLabel(5, localeCode: 'ar'), 'ذكّرني بعد 5 دقائق');
      expect(formatSnoozeActionLabel(10, localeCode: 'ar'), 'ذكّرني بعد 10 دقائق');
      expect(formatSnoozeActionLabel(15, localeCode: 'ar'), 'ذكّرني بعد 15 دقيقة');
      expect(formatSnoozeActionLabel(20, localeCode: 'ar'), 'ذكّرني بعد 20 دقيقة');
      expect(formatSnoozeActionLabel(25, localeCode: 'ar'), 'ذكّرني بعد 25 دقيقة');
      expect(formatSnoozeActionLabel(30, localeCode: 'ar'), 'ذكّرني بعد 30 دقيقة');

      final actionsAr10 = AndroidNotificationScheduler.habitActionsForLocale(
        'ar',
        snoozeMinutes: 10,
      );
      expect(actionsAr10[1].title, 'ذكّرني بعد 10 دقائق');

      final actionsEn25 = AndroidNotificationScheduler.habitActionsForLocale(
        'en',
        snoozeMinutes: 25,
      );
      expect(actionsEn25[1].title, 'Remind in 25 min');
    });

    test('computeSnoozeTime and habit_later action use persisted snooze setting', () async {
      final base = DateTime(2026, 12, 17, 16, 30);
      expect(computeSnoozeTime(base, 10), DateTime(2026, 12, 17, 16, 40));
      expect(computeSnoozeTime(base, 25), DateTime(2026, 12, 17, 16, 55));

      final habit = Habit(id: 'h1', title: 'Read');
      SharedPreferences.setMockInitialValues({
        'active_prefix': 'guest_',
        'guest_mizan_snooze_minutes': 20,
        'guest_mizan_habits_v4': jsonEncode([habit.toJson()]),
      });
      final prefs = await SharedPreferences.getInstance();
      DateTime? scheduledAt;

      final res = await applyNotificationAction(
        prefs: prefs,
        actionId: 'habit_later',
        payload: jsonEncode({'habitId': 'h1', 'date': '2026-12-17'}),
        now: base,
        scheduleSnooze: ({
          required id,
          required title,
          required body,
          required scheduledTime,
          required payload,
          required isAlarm,
        }) async {
          scheduledAt = scheduledTime;
        },
      );

      expect(res.handled, isTrue);
      expect(res.didScheduleSnooze, isTrue);
      expect(scheduledAt, DateTime(2026, 12, 17, 16, 50));
    });
  });
}
