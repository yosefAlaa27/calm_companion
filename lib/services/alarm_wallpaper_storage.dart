import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'alarm_wallpaper_storage_stub.dart'
    if (dart.library.io) 'alarm_wallpaper_storage_io.dart'
    if (dart.library.js_interop) 'alarm_wallpaper_storage_web.dart' as impl;

/// Saves and renders custom alarm wallpapers 100% locally on device
/// (internal app storage on Android/iOS, data URI on Web). Never uploads to cloud.
class AlarmWallpaperStorage {
  static Future<String?> savePickedImage(XFile picked, String alarmId) =>
      impl.savePickedImage(picked, alarmId);

  static Future<void> deleteWallpaper(String? path) =>
      impl.deleteWallpaper(path);

  static ImageProvider? imageProviderFor(String? path) =>
      impl.imageProviderFor(path);
}
