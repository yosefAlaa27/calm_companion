import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calm_companion/main.dart';
import 'package:calm_companion/services/storage_service.dart';
import 'package:calm_companion/services/wellbeing_service.dart';
import 'package:calm_companion/theme/colors.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SystemChannels.system.setMessageHandler(null);
  });

  testWidgets('Home screen renders cleanly in Arabic RTL with zero layout exceptions',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storageService = await StorageService.init();
    final wellbeingService = await WellbeingService.init();

    await tester.pumpWidget(
      Mizan360App(
        storageService: storageService,
        wellbeingService: wellbeingService,
        initialThemeMode: ThemeMode.light,
        initialLocale: storageService.loadLocale(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Verify no layout / render exceptions occurred
    expect(tester.takeException(), isNull);

    // Verify Arabic RTL is default
    expect(storageService.loadLocale().languageCode, 'ar');

    // Verify Option C compact header replaces the old Mizan 360 AppBar
    expect(find.byKey(const Key('home_compact_header')), findsOneWidget);
    expect(find.byKey(const Key('home_month_picker_btn')), findsOneWidget);
    expect(find.text('Mizan 360'), findsNothing);

    // Verify Week strip, Focus card & Quote card exist, and Home has NO ReorderableListView
    expect(find.byType(PageView), findsOneWidget);
    expect(find.byKey(const Key('home_focus_card')), findsOneWidget);
    expect(find.byKey(const Key('home_quote_card')), findsOneWidget);
    expect(find.byType(ReorderableListView), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);

    // Verify Quote card is wider than Focus card (7:3) and Focus is on the right (first in RTL)
    final focusRect = tester.getRect(find.byKey(const Key('home_focus_card')));
    final quoteRect = tester.getRect(find.byKey(const Key('home_quote_card')));
    expect(quoteRect.width, greaterThan(focusRect.width * 1.8));
    expect(focusRect.right, greaterThan(quoteRect.right));

    // Verify 16 distinct saturated habit colors exist
    expect(MizanColors.habitPalette16.length, 16);
    expect(MizanColors.habitPalette16.toSet().length, 16);
  });
}
