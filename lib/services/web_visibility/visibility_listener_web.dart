import 'dart:js_interop';
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;
import 'visibility_listener.dart';

class _WebVisibilityListenerImpl implements WebVisibilityListener {
  final VoidCallback onHidden;
  final VoidCallback onVisible;

  late final JSFunction _visibilityHandler;
  late final JSFunction _blurHandler;
  late final JSFunction _focusHandler;

  _WebVisibilityListenerImpl({
    required this.onHidden,
    required this.onVisible,
  }) {
    _visibilityHandler = ((web.Event event) {
      if (web.document.hidden) {
        onHidden();
      } else {
        onVisible();
      }
    }).toJS;

    _blurHandler = ((web.Event event) {
      onHidden();
    }).toJS;

    _focusHandler = ((web.Event event) {
      onVisible();
    }).toJS;

    web.document.addEventListener('visibilitychange', _visibilityHandler);
    web.window.addEventListener('blur', _blurHandler);
    web.window.addEventListener('focus', _focusHandler);
  }

  @override
  void dispose() {
    web.document.removeEventListener('visibilitychange', _visibilityHandler);
    web.window.removeEventListener('blur', _blurHandler);
    web.window.removeEventListener('focus', _focusHandler);
  }
}

WebVisibilityListener createWebVisibilityListener({
  required VoidCallback onHidden,
  required VoidCallback onVisible,
}) {
  return _WebVisibilityListenerImpl(
    onHidden: onHidden,
    onVisible: onVisible,
  );
}
