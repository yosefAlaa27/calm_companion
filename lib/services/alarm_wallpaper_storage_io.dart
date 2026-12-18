import 'dart:convert';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

Future<String?> savePickedImage(XFile picked, String alarmId) async {
  try {
    final baseDir = await getApplicationSupportDirectory();
    final dir = Directory('${baseDir.path}${Platform.pathSeparator}alarm_wallpapers');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final safeId = alarmId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final rawName = picked.name;
    final dotIdx = rawName.lastIndexOf('.');
    final ext = (dotIdx >= 0 && rawName.length - dotIdx <= 5)
        ? rawName.substring(dotIdx).toLowerCase()
        : '.jpg';
    final dest = File('${dir.path}${Platform.pathSeparator}${safeId}_$stamp$ext');
    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) return null;
    await dest.writeAsBytes(bytes, flush: true);
    return dest.path;
  } catch (_) {
    return null;
  }
}

Future<void> deleteWallpaper(String? path) async {
  if (path == null || path.trim().isEmpty || path.startsWith('data:')) return;
  try {
    final f = File(path);
    if (await f.exists()) {
      await f.delete();
    }
  } catch (_) {}
}

ImageProvider? imageProviderFor(String? path) {
  if (path == null || path.trim().isEmpty) return null;
  if (path.startsWith('data:image')) {
    final comma = path.indexOf(',');
    if (comma > 0) {
      try {
        return MemoryImage(base64Decode(path.substring(comma + 1)));
      } catch (_) {
        return null;
      }
    }
    return null;
  }
  final f = File(path);
  if (!f.existsSync()) return null;
  return FileImage(f);
}
