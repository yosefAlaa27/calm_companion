import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../theme/tokens.dart';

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

  /// Applies [paletteId] as the launcher icon only if the active alias differs.
  Future<void> syncLauncherIconIfNeeded(MizanPaletteId paletteId) async {
    if (!isSupported) return;
    try {
      final current = await getCurrentLauncherIcon();
      if (current == paletteId.name) return;
      await _channel.invokeMethod<bool>('setLauncherIcon', {
        'themeKey': paletteId.name,
      });
    } catch (e) {
      debugPrint('syncLauncherIconIfNeeded skipped: $e');
    }
  }
}
