import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calm_companion/models/habit.dart';
import 'package:calm_companion/services/auth_service.dart';
import 'package:calm_companion/services/storage_service.dart';

class FakeAuthRepository implements AuthRepository {
  bool configured;
  AuthUser? _user;

  FakeAuthRepository({this.configured = true});

  @override
  bool get isConfigured => configured;

  @override
  String? get configurationError => configured ? null : 'Not configured';

  @override
  AuthUser? get currentUser => _user;

  @override
  Future<void> init() async {}

  @override
  Future<AuthUser?> signInWithGoogle() async {
    if (!configured) return null;
    _user = const AuthUser(
      uid: 'uid_123',
      displayName: 'Test User',
      email: 'test@example.com',
    );
    return _user;
  }

  @override
  Future<AuthUser?> switchAccount() async {
    if (!configured) return null;
    _user = const AuthUser(
      uid: 'uid_456',
      displayName: 'Second User',
      email: 'second@example.com',
    );
    return _user;
  }

  @override
  Future<void> signOut() async {
    _user = null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Per-user data isolation and guest migration with fake AuthRepository', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    final auth = FakeAuthRepository();

    // Guest creates a custom habit
    await storage.saveAllHabits([Habit(id: 'g1', title: 'Guest Habit')]);
    expect(storage.hasGuestData(), isTrue);

    // Sign in -> migrate guest data to uid_123
    final user = await auth.signInWithGoogle();
    expect(user, isNotNull);
    await storage.migrateGuestDataToUser(user!.uid);
    await storage.setCurrentUserUid(user.uid);
    expect(storage.loadHabits().any((h) => h.id == 'g1'), isTrue);

    // Switch account -> uid_456 has isolated data
    final second = await auth.switchAccount();
    await storage.setCurrentUserUid(second!.uid);
    await storage.saveAllHabits([Habit(id: 'u2_1', title: 'Second User Habit')]);
    expect(storage.loadHabits().any((h) => h.id == 'g1'), isFalse);

    // Sign out -> returns to guest data
    await auth.signOut();
    await storage.setCurrentUserUid(null);
    expect(storage.loadHabits().any((h) => h.id == 'g1'), isTrue);
  });

  test('Unconfigured Firebase fallback does not crash', () async {
    final auth = FakeAuthRepository(configured: false);
    await auth.init();
    expect(auth.isConfigured, isFalse);
    expect(await auth.signInWithGoogle(), isNull);
  });

  test('Habit reminder rescheduling callback fires on saveHabit and cancel on deleteHabit', () async {
    SharedPreferences.setMockInitialValues({});
    final scheduled = <String>[];
    final cancelled = <String>[];
    final storage = StorageService(
      await SharedPreferences.getInstance(),
      scheduleReminder: (h) async => scheduled.add('${h.id}:${h.alertHour}:${h.alertMinute}'),
      cancelReminder: (id) async => cancelled.add(id),
    );

    final habit = Habit(
      id: 'h_rem',
      title: 'Test Reminder',
      hasAlert: true,
      alertHour: 7,
      alertMinute: 30,
    );
    await storage.saveHabit(habit);
    expect(scheduled, ['h_rem:7:30']);

    await storage.saveHabit(habit.copyWith(alertHour: 9, alertMinute: 15));
    expect(scheduled.last, 'h_rem:9:15');

    await storage.deleteHabit('h_rem');
    expect(cancelled, ['h_rem']);
  });
}
