import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calm_companion/models/habit.dart';
import 'package:calm_companion/services/storage_service.dart';
import 'package:calm_companion/widgets/numeric_progress_dialog.dart';

void main() {
  group('Numeric habit quantity entry', () {
    test('parses Latin and Arabic-Indic digits and rejects invalid inputs', () {
      expect(parseNumericHabitInput('1000'), 1000);
      expect(parseNumericHabitInput('١٠٠٠'), 1000);
      expect(parseNumericHabitInput('٠'), 0);
      expect(parseNumericHabitInput(''), isNull);
      expect(parseNumericHabitInput('   '), isNull);
      expect(parseNumericHabitInput('-5'), isNull);
      expect(parseNumericHabitInput('abc'), isNull);
      expect(parseNumericHabitInput('12.5'), isNull);
      expect(parseNumericHabitInput('12.5', allowDecimal: true), 13);
      expect(parseNumericHabitInput('999999999'), 100000);
    });

    test('setHabitProgressForDate replaces value, marks done at target, unmarks below target, and +/- still work', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();
      final today = DateTime(2026, 12, 1);
      final habit = Habit(
        id: 'qty_1',
        title: 'خطوات',
        isMeasurable: true,
        targetValue: 1000,
        unit: 'خطوة',
      );
      await storage.saveHabit(habit);

      // Entering 1000 from 0 sets value to 1000 and marks done
      final afterSet = await storage.setHabitProgressForDate('qty_1', today, 1000);
      expect(afterSet, isNotNull);
      expect(afterSet!.progressOn(today), 1000);
      expect(afterSet.isCompletedOn(today), isTrue);

      // Lowering below target unmarks done
      final afterLower = await storage.setHabitProgressForDate('qty_1', today, 400);
      expect(afterLower!.progressOn(today), 400);
      expect(afterLower.isCompletedOn(today), isFalse);

      // +/- delta still works on top of the set value
      final afterPlus = await storage.updateHabitProgressForDate('qty_1', today, 1);
      expect(afterPlus!.progressOn(today), 401);
      final afterMinus = await storage.updateHabitProgressForDate('qty_1', today, -1);
      expect(afterMinus!.progressOn(today), 400);
    });
  });
}
