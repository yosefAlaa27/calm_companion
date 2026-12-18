import 'dart:async';
import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/wake_alarm.dart';
import '../services/storage_service.dart';
import '../theme/colors.dart';
import 'alarm_editor_screen.dart';
import 'alarm_reliability_screen.dart';
import 'wake_alarm_ring_screen.dart';

enum _AlarmCardMenuAction { delete, preview, skipOnce, duplicate }

class AlarmsListScreen extends StatefulWidget {
  final StorageService storageService;

  const AlarmsListScreen({
    super.key,
    required this.storageService,
  });

  @override
  State<AlarmsListScreen> createState() => _AlarmsListScreenState();
}

class _AlarmsListScreenState extends State<AlarmsListScreen> {
  List<WakeAlarm> _alarms = [];
  Timer? _countdownTimer;
  AlarmReliabilityStatus? _reliability;

  @override
  void initState() {
    super.initState();
    _load();
    widget.storageService.addListener(_onStorageChanged);
    _countdownTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    _checkReliability();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    widget.storageService.removeListener(_onStorageChanged);
    super.dispose();
  }

  void _onStorageChanged() {
    if (mounted) _load();
  }

  void _load() {
    setState(() {
      _alarms = widget.storageService.loadWakeAlarms();
    });
  }

  Future<void> _checkReliability() async {
    final st = await loadAlarmReliabilityStatus();
    if (mounted) setState(() => _reliability = st);
  }

  Future<void> openEditor({WakeAlarm? existing}) async {
    final result = await Navigator.of(context).push<AlarmEditorResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AlarmEditorScreen(
          storageService: widget.storageService,
          initialAlarm: existing,
        ),
      ),
    );
    if (result == null) return;
    if (result.savedAlarm != null) {
      await widget.storageService.saveWakeAlarm(result.savedAlarm!);
    } else if (result.deletedAlarmId != null && existing != null) {
      await _deleteWithUndo(existing);
    }
  }

  Future<void> _toggleAlarm(WakeAlarm alarm, bool enabled) async {
    final updated = alarm.copyWith(
      enabled: enabled,
      clearSkipOnceDateKey: enabled,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await widget.storageService.saveWakeAlarm(updated);
  }

  Future<void> _deleteWithUndo(WakeAlarm alarm) async {
    final l10n = AppLocalizations.of(context);
    await widget.storageService.deleteWakeAlarm(alarm.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.translate('alarms_deleted')),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: l10n.translate('alarms_undo'),
            onPressed: () {
              widget.storageService.saveWakeAlarm(alarm);
            },
          ),
        ),
      );
  }

  Future<void> _skipOnce(WakeAlarm alarm) async {
    final l10n = AppLocalizations.of(context);
    final todayKey = WakeAlarm.formatDateKey(DateTime.now());
    final updated = alarm.copyWith(
      skipOnceDateKey: todayKey,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await widget.storageService.saveWakeAlarm(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.translate('alarms_skipped_snackbar')),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _duplicateAlarm(WakeAlarm alarm) async {
    final l10n = AppLocalizations.of(context);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final copy = alarm.copyWith(
      id: 'wake_dup_$nowMs',
      clearSkipOnceDateKey: true,
      createdAtMs: nowMs,
      updatedAtMs: nowMs,
    );
    await widget.storageService.saveWakeAlarm(copy);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.translate('alarms_duplicated_snackbar')),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _previewAlarm(WakeAlarm alarm) {
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => WakeAlarmRingScreen(alarm: alarm),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.locale.languageCode == 'ar';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final startOfWeek = widget.storageService.loadStartOfWeek();
    final nextInfo = findNextEnabledAlarm(_alarms);

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 108),
      children: [
        // Compact next-ring countdown header
        Container(
          key: const Key('alarms_next_banner'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? scheme.primary.withValues(alpha: 0.35)
                  : MizanColors.borderLight,
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.alarm_rounded, color: scheme.primary, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  nextInfo != null
                      ? l10n.translate(
                          'alarms_ring_in_header',
                          params: {
                            'countdown': formatAlarmCountdown(
                              nextInfo.triggerAt.difference(DateTime.now()),
                              isAr: isAr,
                            ),
                          },
                        )
                      : l10n.translate('alarms_none_enabled'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                key: const Key('alarms_add_btn'),
                onPressed: () => openEditor(),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(
                  l10n.translate('alarms_add'),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
              ),
            ],
          ),
        ),

        if (_reliability != null && !_reliability!.allGood) ...[
          const SizedBox(height: 10),
          InkWell(
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const AlarmReliabilityScreen(),
                ),
              );
              _checkReliability();
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.errorContainer.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded,
                      color: scheme.onErrorContainer, size: 19),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.translate('alarms_reliability_banner'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onErrorContainer,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      color: scheme.onErrorContainer, size: 18),
                ],
              ),
            ),
          ),
        ],

        const SizedBox(height: 10),

        if (_alarms.isEmpty)
          _buildEmptyState(l10n, scheme)
        else
          ..._alarms.map(
            (alarm) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _AlarmCard(
                alarm: alarm,
                isAr: isAr,
                startOfWeek: startOfWeek,
                onTap: () => openEditor(existing: alarm),
                onToggle: (v) => _toggleAlarm(alarm, v),
                onMenuAction: (action) {
                  switch (action) {
                    case _AlarmCardMenuAction.delete:
                      _deleteWithUndo(alarm);
                    case _AlarmCardMenuAction.preview:
                      _previewAlarm(alarm);
                    case _AlarmCardMenuAction.skipOnce:
                      _skipOnce(alarm);
                    case _AlarmCardMenuAction.duplicate:
                      _duplicateAlarm(alarm);
                  }
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildEmptyState(AppLocalizations l10n, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.primary.withValues(alpha: 0.14),
            ),
            child: Icon(Icons.alarm_add_rounded,
                size: 36, color: scheme.primary),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.translate('alarms_empty_title'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.translate('alarms_empty_subtitle'),
            style: TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: scheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const Key('alarms_empty_add_btn'),
            onPressed: () => openEditor(),
            icon: const Icon(Icons.add_rounded),
            label: Text(l10n.translate('alarms_add')),
          ),
        ],
      ),
    );
  }
}

class _AlarmCard extends StatelessWidget {
  final WakeAlarm alarm;
  final bool isAr;
  final int startOfWeek;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;
  final ValueChanged<_AlarmCardMenuAction> onMenuAction;

  const _AlarmCard({
    required this.alarm,
    required this.isAr,
    required this.startOfWeek,
    required this.onTap,
    required this.onToggle,
    required this.onMenuAction,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final timeStr = formatAlarmTime(alarm.hour, alarm.minute, isAr: isAr);
    final daysOrder = orderedWeekdays(startOfWeek);
    final skippedToday = alarm.isSkippedOn(DateTime.now());
    final activeSet = alarm.weekdays.toSet();
    final isDaily = activeSet.length == 7;
    final opacity = alarm.enabled ? 1.0 : 0.56;

    final tealColor =
        isDark ? MizanColors.alarmTealAccent : MizanColors.alarmTealLight;
    final cyanColor =
        isDark ? MizanColors.alarmCyanAccent : MizanColors.alarmCyanLight;
    final amberColor =
        isDark ? MizanColors.alarmAmberAccent : MizanColors.alarmAmberLight;
    final indigoColor =
        isDark ? MizanColors.alarmIndigoAccent : MizanColors.alarmIndigoLight;

    return Material(
      color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: Key('alarm_card_${alarm.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: alarm.enabled
                  ? cyanColor.withValues(alpha: isDark ? 0.35 : 0.30)
                  : (isDark ? MizanColors.borderDark : MizanColors.borderLight),
            ),
          ),
          child: Opacity(
            opacity: opacity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top row: compact day indicators + scaled ON/OFF switch
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: daysOrder.map((d) {
                          final active = isDaily || activeSet.contains(d);
                          return Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: Text(
                              l10n.translate('weekday_letter_$d'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight:
                                    active ? FontWeight.w800 : FontWeight.w500,
                                color: active
                                    ? tealColor
                                    : scheme.onSurfaceVariant
                                        .withValues(alpha: 0.42),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    Transform.scale(
                      scale: 0.80,
                      alignment: AlignmentDirectional.centerEnd,
                      child: Switch(
                        key: Key('alarm_switch_${alarm.id}'),
                        value: alarm.enabled,
                        activeThumbColor: Colors.white,
                        activeTrackColor: cyanColor,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: onToggle,
                      ),
                    ),
                  ],
                ),

                // Middle row: compact 12h time + small mission icon badge(s)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      timeStr,
                      style: const TextStyle(
                        fontSize: 23,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (alarm.missions.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Wrap(
                          spacing: 5,
                          runSpacing: 4,
                          children: alarm.missions.map((m) {
                            return Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: m.type.tileColor
                                    .withValues(alpha: isDark ? 0.20 : 0.14),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Icon(
                                m.type.icon,
                                size: 13,
                                color: m.type.tileColor,
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),

                // Bottom row: optional label (never auto-filled if blank) + skipped badge + 3-dot overflow menu
                Row(
                  children: [
                    if (alarm.label.trim().isNotEmpty) ...[
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                alarm.label.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            if (skippedToday) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: amberColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  l10n.translate('alarms_skipped_today'),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: amberColor,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ] else ...[
                      Expanded(
                        child: skippedToday
                            ? Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: amberColor.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    l10n.translate('alarms_skipped_today'),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: amberColor,
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                    PopupMenuButton<_AlarmCardMenuAction>(
                      key: Key('alarm_menu_btn_${alarm.id}'),
                      padding: EdgeInsets.zero,
                      iconSize: 19,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      icon: Icon(
                        Icons.more_vert_rounded,
                        color: scheme.onSurfaceVariant,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      onSelected: onMenuAction,
                      itemBuilder: (ctx) => [
                        PopupMenuItem(
                          key: Key('alarm_menu_delete_${alarm.id}'),
                          value: _AlarmCardMenuAction.delete,
                          height: 42,
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline_rounded,
                                  size: 18, color: scheme.error),
                              const SizedBox(width: 10),
                              Text(l10n.translate('alarms_menu_delete')),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          key: Key('alarm_menu_preview_${alarm.id}'),
                          value: _AlarmCardMenuAction.preview,
                          height: 42,
                          child: Row(
                            children: [
                              Icon(Icons.graphic_eq_rounded,
                                  size: 18, color: tealColor),
                              const SizedBox(width: 10),
                              Text(l10n.translate('alarms_menu_preview')),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          key: Key('alarm_menu_skip_${alarm.id}'),
                          value: _AlarmCardMenuAction.skipOnce,
                          height: 42,
                          child: Row(
                            children: [
                              Icon(Icons.next_plan_outlined,
                                  size: 18, color: amberColor),
                              const SizedBox(width: 10),
                              Text(l10n.translate('alarms_menu_skip_once')),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          key: Key('alarm_menu_duplicate_${alarm.id}'),
                          value: _AlarmCardMenuAction.duplicate,
                          height: 42,
                          child: Row(
                            children: [
                              Icon(Icons.copy_rounded,
                                  size: 18, color: indigoColor),
                              const SizedBox(width: 10),
                              Text(l10n.translate('alarms_menu_duplicate')),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
