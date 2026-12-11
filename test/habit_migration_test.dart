import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calm_companion/models/habit.dart';
import 'package:calm_companion/models/habit_icon_catalog.dart';
import 'package:calm_companion/services/cloud_sync_service.dart';
import 'package:calm_companion/services/storage_service.dart';
import 'package:calm_companion/services/wellbeing_service.dart';
import 'package:calm_companion/theme/tokens.dart';

class _InMemoryCloudBackend implements CloudSyncBackend {
  final Map<String, Map<String, dynamic>> docs = {};

  @override
  Future<void> init() async {}

  @override
  Future<Map<String, dynamic>?> fetchUserSnapshot(String uid) async => docs[uid];

  @override
  Future<void> saveUserSnapshot(String uid, Map<String, dynamic> data) async {
    docs[uid] = data;
  }
}

void main() {
  test('Additive migration: old habit with only emoji gets iconKey and keeps emoji', () {
    final legacyJson = <String, dynamic>{
      'id': 'legacy_1',
      'title': 'شرب الماء',
      'emoji': '💧',
    };

    final migrated = Habit.fromJson(legacyJson);
    expect(migrated.emoji, '💧');
    expect(migrated.iconKey, 'water');
    expect(migrated.accentColor, isNull);

    final serialized = migrated.toJson();
    expect(serialized['emoji'], '💧');
    expect(serialized['iconKey'], 'water');

    // Unmapped or missing emoji falls back safely to default 'check'
    final emptyEmoji = Habit.fromJson({'id': 'legacy_2', 'title': 'Test'});
    expect(emptyEmoji.emoji, '✅');
    expect(emptyEmoji.iconKey, HabitIconCatalog.defaultIconKey);
  });

  test('Removed palettes fall back silently to default mizan palette', () {
    expect(MizanPaletteId.fromKey('forest'), MizanPaletteId.mizan);
    expect(MizanPaletteId.fromKey('emeraldWhite'), MizanPaletteId.mizan);
    expect(MizanPaletteId.fromKey('olive'), MizanPaletteId.mizan);
    expect(MizanPaletteId.fromKey('green'), MizanPaletteId.mizan);
    expect(MizanPaletteId.fromKey('orange'), MizanPaletteId.orange);
    expect(MizanPaletteId.fromKey('teal'), MizanPaletteId.teal);
  });

  test('CloudSyncService reads and writes iconKey, accentColor, and paletteId per uid', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    final wellbeing = await WellbeingService.init();
    final backend = _InMemoryCloudBackend();
    final sync = CloudSyncService(
      storage: storage,
      wellbeing: wellbeing,
      backend: backend,
    );

    await storage.setCurrentUserUid('user_abc');
    await storage.savePaletteId(MizanPaletteId.teal);
    await storage.saveHabit(
      Habit(
        id: 'h_cloud_1',
        title: 'قراءة',
        iconKey: 'book',
        accentColor: 0xFFEA580C,
      ),
    );
    await sync.pushCurrentUserSnapshot();

    expect(backend.docs['user_abc']?['settings']?['paletteId'], 'teal');
    final pushedHabits = backend.docs['user_abc']?['habits'] as List<dynamic>;
    expect(pushedHabits.first['iconKey'], 'book');
    expect(pushedHabits.first['accentColor'], 0xFFEA580C);

    // Sign out -> guest is isolated, then sign back in -> restores from cloud
    await sync.handleSignOut();
    expect(storage.loadHabits(), isEmpty);

    await sync.syncOnSignIn('user_abc');
    expect(storage.loadPaletteId(), MizanPaletteId.teal);
    final restored = storage.loadHabits();
    expect(restored.length, 1);
    expect(restored.first.iconKey, 'book');
    expect(restored.first.accentColor, 0xFFEA580C);
  });

  test('Every iconKey in HabitIconCatalog has a native drawable and Arabic label, and search normalizes Arabic', () {
    expect(HabitIconCatalog.all.length, greaterThanOrEqualTo(200));
    for (final item in HabitIconCatalog.all) {
      expect(item.labelAr.trim().isNotEmpty, isTrue, reason: 'Missing Arabic label for ${item.iconKey}');
      final drawable = File('android/app/src/main/res/drawable/ic_habit_${item.iconKey}.xml');
      expect(drawable.existsSync(), isTrue, reason: 'Missing Android drawable for ${item.iconKey}');
    }
    // Arabic diacritics & alef/hamza normalization test
    final water = HabitIconCatalog.all.firstWhere((e) => e.iconKey == 'water');
    expect(water.matches('ماء'), isTrue);
    final weights = HabitIconCatalog.all.firstWhere((e) => e.iconKey == 'weights');
    expect(weights.matches('أثقال'), isTrue);
    expect(weights.matches('اثقال'), isTrue);
    expect(weights.matches('جِيم'), isTrue);
  });
}
