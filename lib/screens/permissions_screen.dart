import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/permission_service.dart';
import '../theme/tokens.dart';

class PermissionsScreen extends StatefulWidget {
  final PermissionService? permissionService;

  const PermissionsScreen({
    super.key,
    this.permissionService,
  });

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen>
    with WidgetsBindingObserver {
  late final PermissionService _service;
  Map<MizanPermission, bool> _status = {
    MizanPermission.notifications: false,
    MizanPermission.exactAlarms: false,
    MizanPermission.fullScreenIntent: false,
    MizanPermission.usageAccess: false,
    MizanPermission.overlayAccess: false,
    MizanPermission.batteryOptimization: false,
    MizanPermission.accessibility: false,
  };
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _service = widget.permissionService ?? PermissionService.instance;
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    final res = await _service.checkAll();
    if (mounted) {
      setState(() {
        _status = res;
        _loading = false;
      });
    }
  }

  Future<void> _grant(MizanPermission perm) async {
    await _service.request(perm);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('permissions_title')),
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  24 + MediaQuery.viewPaddingOf(context).bottom,
                ),
              children: [
                if (!_service.isSupported)
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline_rounded, color: scheme.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              l10n.translate('perm_web_note'),
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                _PermissionTile(
                  icon: Icons.notifications_active_outlined,
                  title: l10n.translate('perm_notifications_title'),
                  subtitle: l10n.translate('perm_notifications_desc'),
                  granted: _status[MizanPermission.notifications] ?? false,
                  enabled: _service.isSupported,
                  onGrant: () => _grant(MizanPermission.notifications),
                ),
                const SizedBox(height: 10),
                _PermissionTile(
                  icon: Icons.alarm_rounded,
                  title: l10n.translate('perm_exact_alarms_title'),
                  subtitle: l10n.translate('perm_exact_alarms_desc'),
                  granted: _status[MizanPermission.exactAlarms] ?? false,
                  enabled: _service.isSupported,
                  onGrant: () => _grant(MizanPermission.exactAlarms),
                ),
                const SizedBox(height: 10),
                _PermissionTile(
                  icon: Icons.bar_chart_rounded,
                  title: l10n.translate('perm_usage_access_title'),
                  subtitle: l10n.translate('perm_usage_access_desc'),
                  granted: _status[MizanPermission.usageAccess] ?? false,
                  enabled: _service.isSupported,
                  onGrant: () => _grant(MizanPermission.usageAccess),
                ),
                const SizedBox(height: 10),
                _PermissionTile(
                  icon: Icons.layers_outlined,
                  title: l10n.translate('perm_overlay_access'),
                  subtitle: l10n.translate('perm_overlay_access_desc'),
                  granted: _status[MizanPermission.overlayAccess] ?? false,
                  enabled: _service.isSupported,
                  onGrant: () => _grant(MizanPermission.overlayAccess),
                ),
                const SizedBox(height: 10),
                _PermissionTile(
                  icon: Icons.fullscreen_rounded,
                  title: l10n.translate('perm_fullscreen_intent'),
                  subtitle: l10n.translate('perm_fullscreen_intent_desc'),
                  granted: _status[MizanPermission.fullScreenIntent] ?? false,
                  enabled: _service.isSupported,
                  onGrant: () => _grant(MizanPermission.fullScreenIntent),
                ),
                const SizedBox(height: 10),
                _PermissionTile(
                  icon: Icons.accessibility_new_rounded,
                  title: l10n.translate('perm_accessibility_title'),
                  subtitle: l10n.translate('perm_accessibility_desc'),
                  granted: _status[MizanPermission.accessibility] ?? false,
                  enabled: _service.isSupported,
                  onGrant: () => _grant(MizanPermission.accessibility),
                ),
                const SizedBox(height: 10),
                _PermissionTile(
                  icon: Icons.battery_saver_outlined,
                  title: l10n.translate('perm_battery_opt'),
                  subtitle: l10n.translate('perm_battery_opt_desc'),
                  granted: _status[MizanPermission.batteryOptimization] ?? false,
                  enabled: _service.isSupported,
                  onGrant: () => _grant(MizanPermission.batteryOptimization),
                ),
                const SizedBox(height: 16),
                _GuideCard(
                  icon: Icons.admin_panel_settings_outlined,
                  title: l10n.translate('perm_restricted_guide_title'),
                  body: l10n.translate('perm_restricted_guide_body'),
                  actionLabel: l10n.translate('perm_restricted_open_app_info'),
                  onAction: _service.isSupported
                      ? () => _service.openAppInfoSettings()
                      : null,
                ),
                const SizedBox(height: 12),
                _GuideCard(
                  icon: Icons.bolt_rounded,
                  title: l10n.translate('perm_samsung_guide_title'),
                  body: l10n.translate('perm_samsung_guide_body'),
                ),
              ],
            ),
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool granted;
  final bool enabled;
  final VoidCallback onGrant;

  const _PermissionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.enabled,
    required this.onGrant,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final statusColor = granted ? MizanTokens.secondary : MizanTokens.warning;

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    granted
                        ? l10n.translate('perm_granted')
                        : l10n.translate('perm_not_granted'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).textTheme.bodyMedium?.color,
              ),
            ),
            if (!granted) ...[
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                  ),
                  onPressed: enabled ? onGrant : null,
                  child: Text(l10n.translate('perm_grant_btn')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GuideCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _GuideCard({
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 22, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              body,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: Theme.of(context).textTheme.bodyMedium?.color,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
