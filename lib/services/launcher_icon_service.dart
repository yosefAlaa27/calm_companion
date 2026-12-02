import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../theme/app_icon_catalog.dart';

/// Switches the app's launcher icon on Android (via `<activity-alias>`)
/// and iOS (via `CFBundleAlternateIcons`), safely no-oping on Web/Desktop.
class LauncherIconService {
  LauncherIconService._();
  static final LauncherIconService instance = LauncherIconService._();

  static const MethodChannel _channel =
      MethodChannel('com.calmdaily.mizan/launcher_icon');

  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<String?> getCurrentLauncherIcon() async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<String>('getCurrentLauncherIcon');
    } catch (e) {
      debugPrint('getCurrentLauncherIcon skipped: $e');
      return null;
    }
  }

  /// Applies [iconKey] as the launcher icon only if the active alias differs.
  Future<void> syncLauncherIconIfNeeded(String iconKey) async {
    if (!isSupported) return;
    final normalized = AppIconCatalog.normalizeKey(iconKey);
    try {
      final current = await getCurrentLauncherIcon();
      if (current == normalized) return;
      await _channel.invokeMethod<bool>('setLauncherIcon', {
        'themeKey': normalized,
      });
    } catch (e) {
      debugPrint('syncLauncherIconIfNeeded skipped: $e');
    }
  }
}
