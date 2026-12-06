import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import '../l10n/app_localizations.dart';

enum MizanPermission {
  notifications,
  exactAlarms,
  fullScreenIntent,
  usageAccess,
  overlayAccess,
  batteryOptimization,
  accessibility,
}

abstract class PermissionGateway {
  bool get isSupported;
  Future<bool> isGranted(MizanPermission permission);
  Future<bool> request(MizanPermission permission);
  Future<void> openAppInfoSettings();
}

class WebNoOpPermissionGateway implements PermissionGateway {
  @override
  bool get isSupported => false;

  @override
  Future<bool> isGranted(MizanPermission permission) async => false;

  @override
  Future<bool> request(MizanPermission permission) async => false;

  @override
  Future<void> openAppInfoSettings() async {}
}

class AndroidPermissionGateway implements PermissionGateway {
  static const MethodChannel _wellbeingChannel =
      MethodChannel('com.calmdaily.mizan/wellbeing');

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<bool> isGranted(MizanPermission permission) async {
    if (!isSupported) return false;
    try {
      switch (permission) {
        case MizanPermission.notifications:
          return await Permission.notification.isGranted;
        case MizanPermission.exactAlarms:
          return await Permission.scheduleExactAlarm.isGranted;
        case MizanPermission.fullScreenIntent:
          final res = await _wellbeingChannel
              .invokeMethod<bool>('hasFullScreenIntentPermission');
          return res ?? true;
        case MizanPermission.usageAccess:
          final res =
              await _wellbeingChannel.invokeMethod<bool>('hasUsagePermission');
          return res ?? false;
        case MizanPermission.overlayAccess:
          final res = await _wellbeingChannel
              .invokeMethod<bool>('hasOverlayPermission');
          return res ?? false;
        case MizanPermission.batteryOptimization:
          final res = await _wellbeingChannel
              .invokeMethod<bool>('isIgnoringBatteryOptimizations');
          return res ?? true;
        case MizanPermission.accessibility:
          final res = await _wellbeingChannel
              .invokeMethod<bool>('hasAccessibilityPermission');
          return res ?? false;
      }
    } catch (e) {
      debugPrint('Permission isGranted error ($permission): $e');
      return false;
    }
  }

  @override
  Future<bool> request(MizanPermission permission) async {
    if (!isSupported) return false;
    try {
      switch (permission) {
        case MizanPermission.notifications:
          final status = await Permission.notification.request();
          if (status.isPermanentlyDenied) {
            await openAppSettings();
          }
          return status.isGranted;
        case MizanPermission.exactAlarms:
          final status = await Permission.scheduleExactAlarm.request();
          return status.isGranted;
        case MizanPermission.fullScreenIntent:
          await _wellbeingChannel
              .invokeMethod('requestFullScreenIntentPermission');
          return await isGranted(MizanPermission.fullScreenIntent);
        case MizanPermission.usageAccess:
          await _wellbeingChannel.invokeMethod('requestUsagePermission');
          return await isGranted(MizanPermission.usageAccess);
        case MizanPermission.overlayAccess:
          await _wellbeingChannel.invokeMethod('requestOverlayPermission');
          return await isGranted(MizanPermission.overlayAccess);
        case MizanPermission.batteryOptimization:
          await _wellbeingChannel
              .invokeMethod('requestIgnoreBatteryOptimizations');
          return await isGranted(MizanPermission.batteryOptimization);
        case MizanPermission.accessibility:
          await _wellbeingChannel
              .invokeMethod('requestAccessibilityPermission');
          return await isGranted(MizanPermission.accessibility);
      }
    } catch (e) {
      debugPrint('Permission request error ($permission): $e');
      return false;
    }
  }

  @override
  Future<void> openAppInfoSettings() async {
    if (!isSupported) return;
    try {
      await _wellbeingChannel.invokeMethod('openAppInfoSettings');
    } catch (e) {
      debugPrint('openAppInfoSettings error: $e');
    }
  }
}

class PermissionService {
  PermissionService({PermissionGateway? gateway})
      : _gateway = gateway ?? _defaultGateway();

  static final PermissionService instance = PermissionService();

  final PermissionGateway _gateway;
  final Set<MizanPermission> _askedThisSession = {};

  static PermissionGateway _defaultGateway() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidPermissionGateway();
    }
    return WebNoOpPermissionGateway();
  }

  bool get isSupported => _gateway.isSupported;

  Future<bool> isGranted(MizanPermission permission) =>
      _gateway.isGranted(permission);

  Future<bool> request(MizanPermission permission) =>
      _gateway.request(permission);

  Future<void> openAppInfoSettings() => _gateway.openAppInfoSettings();

  Future<Map<MizanPermission, bool>> checkAll() async {
    return {
      MizanPermission.notifications:
          await _gateway.isGranted(MizanPermission.notifications),
      MizanPermission.exactAlarms:
          await _gateway.isGranted(MizanPermission.exactAlarms),
      MizanPermission.fullScreenIntent:
          await _gateway.isGranted(MizanPermission.fullScreenIntent),
      MizanPermission.usageAccess:
          await _gateway.isGranted(MizanPermission.usageAccess),
      MizanPermission.overlayAccess:
          await _gateway.isGranted(MizanPermission.overlayAccess),
      MizanPermission.batteryOptimization:
          await _gateway.isGranted(MizanPermission.batteryOptimization),
      MizanPermission.accessibility:
          await _gateway.isGranted(MizanPermission.accessibility),
    };
  }

  /// Requests [permission] when first needed, after a short localized explanation dialog.
  /// Never nags more than once per session if denied.
  Future<bool> requestWithExplanationIfNeeded(
    BuildContext context,
    MizanPermission permission,
  ) async {
    if (!_gateway.isSupported) return false;
    if (await _gateway.isGranted(permission)) return true;
    if (_askedThisSession.contains(permission)) return false;
    _askedThisSession.add(permission);

    if (!context.mounted) return false;
    final l10n = AppLocalizations.of(context);
    final (titleKey, descKey) = switch (permission) {
      MizanPermission.notifications => (
          'perm_notifications_title',
          'perm_notifications_desc',
        ),
      MizanPermission.exactAlarms => (
          'perm_exact_alarms_title',
          'perm_exact_alarms_desc',
        ),
      MizanPermission.fullScreenIntent => (
          'perm_fullscreen_intent',
          'perm_fullscreen_intent_desc',
        ),
      MizanPermission.usageAccess => (
          'perm_usage_access_title',
          'perm_usage_access_desc',
        ),
      MizanPermission.overlayAccess => (
          'perm_overlay_access',
          'perm_overlay_access_desc',
        ),
      MizanPermission.batteryOptimization => (
          'perm_battery_opt',
          'perm_battery_opt_desc',
        ),
      MizanPermission.accessibility => (
          'perm_accessibility_title',
          'perm_accessibility_desc',
        ),
    };

    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.translate(titleKey)),
        content: Text(l10n.translate(descKey)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.translate('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.translate('perm_grant_btn')),
          ),
        ],
      ),
    );

    if (proceed != true) return false;
    return _gateway.request(permission);
  }
}
