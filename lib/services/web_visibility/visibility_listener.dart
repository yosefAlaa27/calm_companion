import 'package:flutter/foundation.dart';
import 'visibility_listener_stub.dart'
    if (dart.library.js_interop) 'visibility_listener_web.dart' as impl;

abstract class WebVisibilityListener {
  static WebVisibilityListener create({
    required VoidCallback onHidden,
    required VoidCallback onVisible,
  }) {
    return impl.createWebVisibilityListener(
      onHidden: onHidden,
      onVisible: onVisible,
    );
  }

  void dispose();
}
