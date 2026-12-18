import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

Future<String?> savePickedImage(XFile picked, String alarmId) async {
  try {
    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) return null;
    return 'data:image/jpeg;base64,${base64Encode(bytes)}';
  } catch (_) {
    return null;
  }
}

Future<void> deleteWallpaper(String? path) async {}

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
  }
  return null;
}
