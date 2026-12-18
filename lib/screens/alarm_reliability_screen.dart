import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import '../l10n/app_localizations.dart';
import '../services/wake_alarm_service.dart';
import '../theme/colors.dart';
import '../widgets/phone_frame.dart';

class AlarmReliabilityStatus {
  final bool exactAlarms;
  final bool fullScreenIntent;
  final bool notifications;
  final bool ignoringBattery;
  final bool isSamsung;

  const AlarmReliabilityStatus({
    required this.exactAlarms,
    required this.fullScreenIntent,
    required this.notifications,
    required this.ignoringBattery,
    required this.isSamsung,
  });

  bool get allGood =>
      exactAlarms && fullScreenIntent && notifications && ignoringBattery;
}

Future<AlarmReliabilityStatus> loadAlarmReliabilityStatus() async {
  final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  if (!isAndroid) {
    return const AlarmReliabilityStatus(
      exactAlarms: true,
      fullScreenIntent: true,
      notifications: true,
      ignoringBattery: true,
      isSamsung: false,
    );
  }

  const wellbeingCh = MethodChannel('com.calmdaily.mizan/wellbeing');
  bool exact = true;
  bool fsi = true;
  bool notif = true;
  bool battery = true;
  bool samsung = false;

  try {
    exact = await WakeAlarmService.instance.canScheduleExactAlarms();
  } catch (_) {}
  try {
    samsung = await WakeAlarmService.instance.isSamsungDevice();
  } catch (_) {}
  try {
    fsi = await wellbeingCh.invokeMethod<bool>('hasFullScreenIntentPermission') ??
        true;
  } catch (_) {}
  try {
    battery =
        await wellbeingCh.invokeMethod<bool>('isIgnoringBatteryOptimizations') ??
            true;
  } catch (_) {}
  try {
    notif = await Permission.notification.isGranted;
  } catch (_) {}

  return AlarmReliabilityStatus(
    exactAlarms: exact,
    fullScreenIntent: fsi,
    notifications: notif,
    ignoringBattery: battery,
    isSamsung: samsung,
  );
}

class AlarmReliabilityScreen extends StatefulWidget {
  const AlarmReliabilityScreen({super.key});

  @override
  State<AlarmReliabilityScreen> createState() => _AlarmReliabilityScreenState();
}

class _AlarmReliabilityScreenState extends State<AlarmReliabilityScreen>
    with WidgetsBindingObserver {
  static const MethodChannel _wellbeingCh =
      MethodChannel('com.calmdaily.mizan/wellbeing');

  AlarmReliabilityStatus? _status;

  @override
  void initState() {
    super.initState();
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
    final s = await loadAlarmReliabilityStatus();
    if (mounted) setState(() => _status = s);
  }

  Future<void> _requestExact() async {
    await WakeAlarmService.instance.requestExactAlarmPermission();
  }

  Future<void> _requestFsi() async {
    try {
      await _wellbeingCh.invokeMethod('requestFullScreenIntentPermission');
    } catch (_) {}
  }

  Future<void> _requestNotif() async {
    try {
      await Permission.notification.request();
      await _refresh();
    } catch (_) {}
  }

  Future<void> _requestBattery() async {
    try {
      await _wellbeingCh.invokeMethod('requestIgnoreBatteryOptimizations');
    } catch (_) {}
  }

  Future<void> _openAppInfo() async {
    try {
      await _wellbeingCh.invokeMethod('openAppInfoSettings');
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final st = _status;

    return PhoneFrame(
      child: Scaffold(
      appBar: AppBar(
        toolbarHeight: 50,
        title: Text(
          l10n.translate('alarms_reliability_title'),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      body: st == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
              children: [
                _PermissionTile(
                  icon: Icons.alarm_on_rounded,
                  title: l10n.translate('alarms_rel_exact_title'),
                  subtitle: l10n.translate('alarms_rel_exact_desc'),
                  granted: st.exactAlarms,
                  onFix: _requestExact,
                ),
                const SizedBox(height: 10),
                _PermissionTile(
                  icon: Icons.fullscreen_rounded,
                  title: l10n.translate('alarms_rel_fsi_title'),
                  subtitle: l10n.translate('alarms_rel_fsi_desc'),
                  granted: st.fullScreenIntent,
                  onFix: _requestFsi,
                ),
                const SizedBox(height: 10),
                _PermissionTile(
                  icon: Icons.notifications_active_outlined,
                  title: l10n.translate('alarms_rel_notif_title'),
                  subtitle: l10n.translate('alarms_rel_notif_desc'),
                  granted: st.notifications,
                  onFix: _requestNotif,
                ),
                const SizedBox(height: 10),
                _PermissionTile(
                  icon: Icons.battery_charging_full_rounded,
                  title: l10n.translate('alarms_rel_battery_title'),
                  subtitle: l10n.translate('alarms_rel_battery_desc'),
                  granted: st.ignoringBattery,
                  onFix: _requestBattery,
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: st.isSamsung
                          ? scheme.primary.withValues(alpha: 0.5)
                          : (isDark
                              ? MizanColors.borderDark
                              : MizanColors.borderLight),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.phone_android_rounded,
                            color: scheme.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l10n.translate('alarms_rel_samsung_title'),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        l10n.translate('alarms_rel_samsung_steps'),
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _openAppInfo,
                          icon: const Icon(Icons.settings_outlined, size: 18),
                          label: Text(
                            l10n.translate('alarms_rel_open_app_info'),
                          ),
                        ),
                      ),
                    ],
                  ),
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
  final VoidCallback onFix;

  const _PermissionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.onFix,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final okColor = isDark
        ? MizanColors.oliveSageDark
        : MizanColors.oliveSagePrimary;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (granted ? okColor : scheme.primary)
                  .withValues(alpha: 0.14),
            ),
            child: Icon(
              granted ? Icons.check_rounded : icon,
              color: granted ? okColor : scheme.primary,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          granted
              ? Chip(
                  label: Text(
                    l10n.translate('alarms_rel_granted'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  visualDensity: VisualDensity.compact,
                )
              : FilledButton(
                  onPressed: onFix,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  child: Text(l10n.translate('alarms_rel_fix')),
                ),
        ],
      ),
    );
  }
}
