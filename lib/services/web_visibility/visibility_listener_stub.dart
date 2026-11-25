import 'package:flutter/foundation.dart';
import 'visibility_listener.dart';

class _StubVisibilityListener implements WebVisibilityListener {
  @override
  void dispose() {}
}

WebVisibilityListener createWebVisibilityListener({
  required VoidCallback onHidden,
  required VoidCallback onVisible,
}) {
  return _StubVisibilityListener();
}
