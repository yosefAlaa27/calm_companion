import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../l10n/app_localizations.dart';
import '../models/alarm_mission.dart';
import '../models/wake_alarm.dart';
import '../services/alarm_wallpaper_storage.dart';
import '../services/storage_service.dart';
import '../services/wake_alarm_service.dart';
import '../theme/colors.dart';
import '../widgets/alarm_mission_sheet.dart';
import '../widgets/phone_frame.dart';

/// Clean, menu-based "Wake-up alarm" setup screen:
/// - Top bar: Close (X) left, centered title, optional delete right.
/// - Editable alarm name at very top with sun icon (left) & pencil icon (right).
/// - Live countdown subtitle ("Rings in 7 hr 15 min").
/// - Strictly 12-hour AM/PM vertical scroll wheel (Hour : Minute : AM/PM).
/// - Repeat row with Daily toggle + 7 rounded-square weekday pills.
/// - Wake-up mission card (0/5 .. 5/5 slots) opening the Mission bottom sheet.
/// - Clean tappable setting rows (Sound w/ 3s preview, Volume & Fade-in,
///   Wake-Up Check, Snooze) — each opening its own smooth modal bottom sheet.
/// - Fixed primary Save button pinned at the bottom.
class AlarmEditorScreen extends StatefulWidget {
  final StorageService storageService;
  final WakeAlarm? initialAlarm;

  const AlarmEditorScreen({
    super.key,
    required this.storageService,
    this.initialAlarm,
  });

  @override
  State<AlarmEditorScreen> createState() => _AlarmEditorScreenState();
}

class _AlarmEditorScreenState extends State<AlarmEditorScreen>
    with WidgetsBindingObserver {
  late int _hour12; // 1..12
  late int _minute; // 0..59
  late bool _isPm;
  late Set<int> _weekdays;
  late final TextEditingController _labelCtrl;
  late final FocusNode _labelFocus;

  late WakeSoundType _soundType;
  late String _soundId;
  late String _soundTitle;
  String? _soundUri;

  late int _volumePercent;
  late WakeUpStyle _wakeStyle;
  late int _gentleRampSeconds;

  late List<AlarmMission> _missions;

  late bool _wakeUpCheckEnabled;
  late int _wakeUpCheckDelayMinutes;
  late int _wakeUpCheckTimeoutSeconds;

  late bool _snoozeEnabled;
  late int _snoozeDurationMinutes;
  late int _snoozeMaxCount;
  String? _wallpaperPath;

  late final FixedExtentScrollController _hourWheelCtrl;
  late final FixedExtentScrollController _minWheelCtrl;
  late final FixedExtentScrollController _periodWheelCtrl;

  bool get _isEditing => widget.initialAlarm != null;

  int get _hour24 => to24Hour(_hour12, _isPm);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _labelFocus = FocusNode();
    final a = widget.initialAlarm;
    if (a != null) {
      final h12 = to12Hour(a.hour);
      _hour12 = h12.hour12;
      _isPm = h12.isPm;
      _minute = a.minute;
      _weekdays = a.weekdays.toSet();
      _labelCtrl = TextEditingController(text: a.label);
      _soundType = a.soundType;
      _soundId = a.soundId;
      _soundTitle = a.soundTitle;
      _soundUri = a.soundUri;
      _volumePercent = a.volumePercent;
      _wakeStyle = a.wakeStyle;
      _gentleRampSeconds = a.gentleRampSeconds;
      _missions = List<AlarmMission>.from(a.missions);
      _wakeUpCheckEnabled = a.wakeUpCheckEnabled;
      _wakeUpCheckDelayMinutes = a.wakeUpCheckDelayMinutes;
      _wakeUpCheckTimeoutSeconds = a.wakeUpCheckTimeoutSeconds;
      _snoozeEnabled = a.snoozeEnabled;
      _snoozeDurationMinutes = a.snoozeDurationMinutes;
      _snoozeMaxCount = a.snoozeMaxCount;
      _wallpaperPath = a.wallpaperPath;
    } else {
      final now = DateTime.now();
      final h12 = to12Hour((now.hour + 1) % 24);
      _hour12 = h12.hour12;
      _isPm = h12.isPm;
      _minute = 0;
      _weekdays = {1, 2, 3, 4, 5, 6, 7};
      _labelCtrl = TextEditingController();
      _soundType = WakeSoundType.intense;
      _soundId = AlarmSoundCatalog.defaultSoundId;
      _soundTitle = '';
      _soundUri = null;
      _volumePercent = 80;
      _wakeStyle = WakeUpStyle.gentle;
      _gentleRampSeconds = 30;
      _missions = [];
      _wakeUpCheckEnabled = false;
      _wakeUpCheckDelayMinutes = 5;
      _wakeUpCheckTimeoutSeconds = 60;
      _snoozeEnabled = true;
      _snoozeDurationMinutes = 5;
      _snoozeMaxCount = 3;
      _wallpaperPath = null;
    }

    _hourWheelCtrl = FixedExtentScrollController(initialItem: _hour12 - 1);
    _minWheelCtrl = FixedExtentScrollController(initialItem: _minute);
    _periodWheelCtrl = FixedExtentScrollController(initialItem: _isPm ? 1 : 0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    WakeAlarmService.instance.stopPreview();
    _labelCtrl.dispose();
    _labelFocus.dispose();
    _hourWheelCtrl.dispose();
    _minWheelCtrl.dispose();
    _periodWheelCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      WakeAlarmService.instance.stopPreview();
    }
  }

  WakeAlarm _buildDraft() {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final days = _weekdays.toList()..sort();
    final existing = widget.initialAlarm;
    return WakeAlarm(
      id: existing?.id ?? 'wake_$nowMs',
      hour: _hour24,
      minute: _minute,
      weekdays: days,
      enabled: true,
      label: _labelCtrl.text.trim(),
      soundType: _soundType,
      soundId: _soundId,
      soundTitle: _soundTitle,
      soundUri: _soundUri,
      volumePercent: _volumePercent,
      wakeStyle: _gentleRampSeconds > 0 ? WakeUpStyle.gentle : WakeUpStyle.intense,
      gentleRampSeconds: _gentleRampSeconds,
      extraLoudRampSeconds: existing?.extraLoudRampSeconds ?? 60,
      snoozeEnabled: _snoozeEnabled,
      snoozeDurationMinutes: _snoozeDurationMinutes,
      snoozeMaxCount: _snoozeMaxCount,
      maxRingMinutes: existing?.maxRingMinutes ?? 10,
      missions: _missions.take(AlarmMission.maxSlots).toList(),
      wakeUpCheckEnabled: _wakeUpCheckEnabled,
      wakeUpCheckDelayMinutes: _wakeUpCheckDelayMinutes,
      wakeUpCheckTimeoutSeconds: _wakeUpCheckTimeoutSeconds,
      skipOnceDateKey: existing?.skipOnceDateKey,
      wallpaperPath: _wallpaperPath,
      createdAtMs: existing?.createdAtMs ?? nowMs,
      updatedAtMs: nowMs,
    );
  }

  String _currentSoundDisplayName(AppLocalizations l10n) {
    if (_soundType == WakeSoundType.device) {
      return _soundTitle.isNotEmpty
          ? _soundTitle
          : l10n.translate('alarms_sound_device_default');
    }
    final preset = AlarmSoundCatalog.findById(_soundId);
    if (preset != null) return l10n.translate(preset.l10nKey);
    return l10n.translate('alarms_sound_classic_beep');
  }

  Future<void> _openMissionSlot(int slotIndex) async {
    if (slotIndex < _missions.length) {
      final res = await showAlarmMissionConfigSheet(
        context,
        mission: _missions[slotIndex],
        allowRemove: true,
      );
      if (res == null || !mounted) return;
      setState(() {
        if (res.removed) {
          _missions.removeAt(slotIndex);
        } else if (res.mission != null) {
          _missions[slotIndex] = res.mission!;
        }
      });
      return;
    }

    if (_missions.length >= AlarmMission.maxSlots) return;
    final picked = await showAlarmMissionPickerSheet(context);
    if (picked != null && mounted) {
      setState(() => _missions.add(picked));
    }
  }

  Future<void> _openSoundSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _SoundSelectionSheet(
        initialType: _soundType,
        initialSoundId: _soundId,
        initialTitle: _soundTitle,
        initialUri: _soundUri,
        volumePercent: _volumePercent,
        wakeStyle: _wakeStyle,
        onSelected: (type, id, title, uri) {
          setState(() {
            _soundType = type;
            _soundId = id;
            _soundTitle = title;
            _soundUri = uri;
          });
        },
      ),
    );
    await WakeAlarmService.instance.stopPreview();
  }

  Future<void> _openVolumeFadeSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final l10n = AppLocalizations.of(sheetCtx);
          final scheme = Theme.of(sheetCtx).colorScheme;
          return Container(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              24 + MediaQuery.viewPaddingOf(sheetCtx).bottom,
            ),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.translate('alarms_volume_section'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '$_volumePercent%',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.volume_down_rounded,
                        color: scheme.onSurfaceVariant),
                    Expanded(
                      child: Slider(
                        key: const Key('alarm_volume_slider'),
                        value: _volumePercent.toDouble(),
                        min: 10,
                        max: 100,
                        divisions: 18,
                        onChanged: (v) {
                          final pct = v.round();
                          setSheetState(() => _volumePercent = pct);
                          setState(() => _volumePercent = pct);
                        },
                      ),
                    ),
                    Icon(Icons.volume_up_rounded, color: scheme.primary),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.translate('alarms_fade_in_label'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [0, 15, 30, 60].map((sec) {
                    final label = sec == 0
                        ? l10n.translate('alarms_fade_in_off')
                        : l10n.translate(
                            'alarms_fade_in_sec',
                            params: {'sec': '$sec'},
                          );
                    return ChoiceChip(
                      label: Text(label),
                      selected: _gentleRampSeconds == sec,
                      onSelected: (_) {
                        setSheetState(() => _gentleRampSeconds = sec);
                        setState(() {
                          _gentleRampSeconds = sec;
                          _wakeStyle = sec > 0
                              ? WakeUpStyle.gentle
                              : WakeUpStyle.intense;
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.hearing_rounded,
                        size: 16, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.translate('alarms_hearing_safety'),
                        key: const Key('alarm_hearing_safety_note'),
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openWakeUpCheckSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final l10n = AppLocalizations.of(sheetCtx);
          final scheme = Theme.of(sheetCtx).colorScheme;
          return Container(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              24 + MediaQuery.viewPaddingOf(sheetCtx).bottom,
            ),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.translate('alarms_wakeup_check_section'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                    ),
                  ],
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    key: const Key('wakeup_check_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.translate('alarms_wakeup_check_enable'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      l10n.translate('alarms_wakeup_check_desc'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    value: _wakeUpCheckEnabled,
                    onChanged: (v) {
                      setSheetState(() => _wakeUpCheckEnabled = v);
                      setState(() => _wakeUpCheckEnabled = v);
                    },
                  ),
                ),
                if (_wakeUpCheckEnabled) ...[
                  const SizedBox(height: 12),
                  Text(
                    l10n.translate('alarms_wakeup_check_delay'),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [3, 5, 10, 15].map((m) {
                      return ChoiceChip(
                        label: Text('$m ${l10n.translate('unit_min_short')}'),
                        selected: _wakeUpCheckDelayMinutes == m,
                        onSelected: (_) {
                          setSheetState(() => _wakeUpCheckDelayMinutes = m);
                          setState(() => _wakeUpCheckDelayMinutes = m);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l10n.translate('alarms_wakeup_check_timeout'),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [30, 60, 90].map((s) {
                      return ChoiceChip(
                        label: Text('$s ${l10n.translate('unit_sec_short')}'),
                        selected: _wakeUpCheckTimeoutSeconds == s,
                        onSelected: (_) {
                          setSheetState(() => _wakeUpCheckTimeoutSeconds = s);
                          setState(() => _wakeUpCheckTimeoutSeconds = s);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openSnoozeSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final l10n = AppLocalizations.of(sheetCtx);
          final scheme = Theme.of(sheetCtx).colorScheme;
          return Container(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              24 + MediaQuery.viewPaddingOf(sheetCtx).bottom,
            ),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.translate('alarms_snooze_section'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                    ),
                  ],
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.translate('alarms_snooze_enable'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    value: _snoozeEnabled,
                    onChanged: (v) {
                      setSheetState(() => _snoozeEnabled = v);
                      setState(() => _snoozeEnabled = v);
                    },
                  ),
                ),
                if (_snoozeEnabled) ...[
                  const SizedBox(height: 10),
                  Text(
                    l10n.translate('alarms_snooze_duration'),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [5, 10, 15].map((m) {
                      return ChoiceChip(
                        label: Text('$m ${l10n.translate('unit_min_short')}'),
                        selected: _snoozeDurationMinutes == m,
                        onSelected: (_) {
                          setSheetState(() => _snoozeDurationMinutes = m);
                          setState(() => _snoozeDurationMinutes = m);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l10n.translate('alarms_snooze_max'),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [1, 2, 3, 5].map((c) {
                      return ChoiceChip(
                        label: Text('$c×'),
                        selected: _snoozeMaxCount == c,
                        onSelected: (_) {
                          setSheetState(() => _snoozeMaxCount = c);
                          setState(() => _snoozeMaxCount = c);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openWallpaperSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final l10n = AppLocalizations.of(sheetCtx);
          final scheme = Theme.of(sheetCtx).colorScheme;
          final bottomSafe = MediaQuery.viewPaddingOf(sheetCtx).bottom;
          final imgProvider =
              AlarmWallpaperStorage.imageProviderFor(_wallpaperPath);
          return Container(
            padding: EdgeInsets.fromLTRB(20, 14, 20, 22 + bottomSafe),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.translate('alarms_wallpaper_section'),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(sheetCtx).pop(),
                      ),
                    ],
                  ),
                  if (imgProvider != null) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: SizedBox(
                        height: 160,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image(image: imgProvider, fit: BoxFit.cover),
                            Container(
                              color: Colors.black.withValues(alpha: 0.35),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    key: const Key('alarm_wallpaper_pick_btn'),
                    onPressed: () async {
                      try {
                        final picker = ImagePicker();
                        final picked = await picker.pickImage(
                          source: ImageSource.gallery,
                          maxWidth: 1600,
                          imageQuality: 85,
                        );
                        if (picked == null) return;
                        final alarmId = widget.initialAlarm?.id ??
                            'wake_${DateTime.now().millisecondsSinceEpoch}';
                        final saved = await AlarmWallpaperStorage
                            .savePickedImage(picked, alarmId);
                        if (saved != null && mounted) {
                          setState(() => _wallpaperPath = saved);
                          if (sheetCtx.mounted) setSheetState(() {});
                        }
                      } catch (_) {}
                    },
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(
                      l10n.translate(
                        _wallpaperPath != null
                            ? 'alarms_wallpaper_change'
                            : 'alarms_wallpaper_pick',
                      ),
                    ),
                  ),
                  if (_wallpaperPath != null) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      key: const Key('alarm_wallpaper_remove_btn'),
                      onPressed: () {
                        final old = _wallpaperPath;
                        setState(() => _wallpaperPath = null);
                        if (sheetCtx.mounted) setSheetState(() {});
                        AlarmWallpaperStorage.deleteWallpaper(old);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.error,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: Text(l10n.translate('alarms_wallpaper_remove')),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _save() {
    WakeAlarmService.instance.stopPreview();
    Navigator.of(context).pop<AlarmEditorResult>(
      AlarmEditorResult.saved(_buildDraft()),
    );
  }

  void _delete() {
    WakeAlarmService.instance.stopPreview();
    Navigator.of(context).pop<AlarmEditorResult>(
      AlarmEditorResult.deleted(widget.initialAlarm!.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.locale.languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    final startOfWeek = widget.storageService.loadStartOfWeek();
    final isDaily = _weekdays.length == 7;

    final draft = _buildDraft();
    final nextDt = draft.nextTriggerDateTime();
    final countdownStr = formatAlarmCountdown(
      nextDt.difference(DateTime.now()),
      isAr: isAr,
    );

    final fadeSummary = _gentleRampSeconds > 0
        ? l10n.translate(
            'alarms_fade_in_sec',
            params: {'sec': '$_gentleRampSeconds'},
          )
        : l10n.translate('alarms_fade_in_off');

    final wakeCheckSummary = _wakeUpCheckEnabled
        ? l10n.translate(
            'alarms_wakeup_check_after',
            params: {'min': '$_wakeUpCheckDelayMinutes'},
          )
        : l10n.translate('alarms_wakeup_check_off');

    final snoozeSummary = _snoozeEnabled
        ? '$_snoozeDurationMinutes ${l10n.translate('unit_min_short')} • $_snoozeMaxCount×'
        : l10n.translate('alarms_snooze_off');

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return PhoneFrame(
      child: Scaffold(
      appBar: AppBar(
        toolbarHeight: 48,
        leading: IconButton(
          key: const Key('alarm_editor_close_btn'),
          icon: const Icon(Icons.close_rounded),
          onPressed: () {
            WakeAlarmService.instance.stopPreview();
            Navigator.of(context).pop();
          },
        ),
        actions: [
          if (_isEditing)
            IconButton(
              key: const Key('alarm_delete_btn'),
              icon: Icon(Icons.delete_outline_rounded, color: scheme.error),
              onPressed: _delete,
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                key: const Key('alarm_editor_list'),
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 40),
                children: [
                  // 1. Clean minimal editable alarm name at top (no sun icon, no pencil icon, no default name)
                  Container(
                    key: const Key('alarm_section_label'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? MizanColors.cardDark
                          : MizanColors.cardLight,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark
                            ? MizanColors.borderDark
                            : MizanColors.borderLight,
                      ),
                    ),
                    child: TextField(
                      key: const Key('alarm_label_field'),
                      controller: _labelCtrl,
                      focusNode: _labelFocus,
                      textInputAction: TextInputAction.done,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: InputDecoration(
                        hintText: l10n.translate('alarms_label_hint'),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 11),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),

                  // 2. Countdown subtitle right below name
                  Center(
                    child: Text(
                      l10n.translate(
                        'alarms_rings_in',
                        params: {'countdown': countdownStr},
                      ),
                      key: const Key('alarm_countdown_subtitle'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 3. Strictly 12-hour AM/PM vertical scroll wheel with highlight pill
                  _build12HourTimeWheel(l10n, scheme),
                  const SizedBox(height: 12),

                  // 4. Repeat controls (Daily checkbox + 7 responsive rounded-square day pills)
                  _buildRepeatSection(l10n, scheme, startOfWeek, isDaily),
                  const SizedBox(height: 10),

                  // 5. Wake-up mission card (0/5 .. 5/5 slots)
                  _buildMissionCard(l10n, scheme),
                  const SizedBox(height: 10),

                  // 6. Clean tappable setting rows (Sound, Volume & Fade-in, Wake-Up Check, Snooze)
                  _SettingMenuRow(
                    rowKey: const Key('alarm_row_sound'),
                    icon: Icons.music_note_rounded,
                    title: l10n.translate('alarms_sound_section'),
                    value: _currentSoundDisplayName(l10n),
                    onTap: _openSoundSheet,
                  ),
                  const SizedBox(height: 8),
                  _SettingMenuRow(
                    rowKey: const Key('alarm_row_volume'),
                    icon: Icons.volume_up_rounded,
                    title: l10n.translate('alarms_volume_section'),
                    value: '$_volumePercent% • $fadeSummary',
                    onTap: _openVolumeFadeSheet,
                  ),
                  const SizedBox(height: 8),
                  _SettingMenuRow(
                    rowKey: const Key('alarm_row_wakeup_check'),
                    icon: Icons.verified_user_outlined,
                    title: l10n.translate('alarms_wakeup_check_section'),
                    value: wakeCheckSummary,
                    onTap: _openWakeUpCheckSheet,
                  ),
                  const SizedBox(height: 8),
                  _SettingMenuRow(
                    rowKey: const Key('alarm_row_snooze'),
                    icon: Icons.snooze_rounded,
                    title: l10n.translate('alarms_snooze_section'),
                    value: snoozeSummary,
                    onTap: _openSnoozeSheet,
                  ),
                  const SizedBox(height: 8),
                  _SettingMenuRow(
                    rowKey: const Key('alarm_row_wallpaper'),
                    icon: Icons.wallpaper_rounded,
                    title: l10n.translate('alarms_wallpaper_section'),
                    value: _wallpaperPath != null
                        ? l10n.translate('alarms_wallpaper_set')
                        : l10n.translate('alarms_wallpaper_none'),
                    onTap: _openWallpaperSheet,
                  ),
                ],
              ),
            ),

            // Fixed primary Save button pinned at bottom
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
              child: SizedBox(
                width: double.infinity,
                height: 46,
                child: FilledButton(
                  key: const Key('alarm_editor_save_btn'),
                  onPressed: _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    l10n.translate('alarms_save'),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _build12HourTimeWheel(AppLocalizations l10n, ColorScheme scheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final periodLabels = [
      l10n.translate('am_short'),
      l10n.translate('pm_short'),
    ];
    return Container(
      key: const Key('alarm_section_time_wheel'),
      height: 148,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: 42,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 64,
                  child: ListWheelScrollView.useDelegate(
                    key: const Key('alarm_wheel_hour'),
                    controller: _hourWheelCtrl,
                    itemExtent: 42,
                    physics: const FixedExtentScrollPhysics(),
                    diameterRatio: 1.5,
                    onSelectedItemChanged: (idx) {
                      setState(() => _hour12 = (idx % 12) + 1);
                    },
                    childDelegate: ListWheelChildBuilderDelegate(
                      childCount: 12,
                      builder: (context, idx) {
                        final h = idx + 1;
                        final selected = h == _hour12;
                        return Center(
                          child: Text(
                            h.toString(),
                            style: TextStyle(
                              fontSize: selected ? 24 : 17,
                              fontWeight:
                                  selected ? FontWeight.w800 : FontWeight.w500,
                              color: selected
                                  ? scheme.onSurface
                                  : scheme.onSurfaceVariant
                                      .withValues(alpha: 0.50),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    ':',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                SizedBox(
                  width: 64,
                  child: ListWheelScrollView.useDelegate(
                    key: const Key('alarm_wheel_minute'),
                    controller: _minWheelCtrl,
                    itemExtent: 42,
                    physics: const FixedExtentScrollPhysics(),
                    diameterRatio: 1.5,
                    onSelectedItemChanged: (idx) {
                      setState(() => _minute = idx % 60);
                    },
                    childDelegate: ListWheelChildBuilderDelegate(
                      childCount: 60,
                      builder: (context, m) {
                        final selected = m == _minute;
                        return Center(
                          child: Text(
                            m.toString().padLeft(2, '0'),
                            style: TextStyle(
                              fontSize: selected ? 24 : 17,
                              fontWeight:
                                  selected ? FontWeight.w800 : FontWeight.w500,
                              color: selected
                                  ? scheme.onSurface
                                  : scheme.onSurfaceVariant
                                      .withValues(alpha: 0.50),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 58,
                  child: ListWheelScrollView.useDelegate(
                    key: const Key('alarm_wheel_period'),
                    controller: _periodWheelCtrl,
                    itemExtent: 42,
                    physics: const FixedExtentScrollPhysics(),
                    diameterRatio: 1.5,
                    onSelectedItemChanged: (idx) {
                      setState(() => _isPm = idx == 1);
                    },
                    childDelegate: ListWheelChildBuilderDelegate(
                      childCount: 2,
                      builder: (context, idx) {
                        final selected = (idx == 1) == _isPm;
                        return Center(
                          child: Text(
                            periodLabels[idx],
                            style: TextStyle(
                              fontSize: selected ? 17 : 14,
                              fontWeight:
                                  selected ? FontWeight.w800 : FontWeight.w500,
                              color: selected
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant
                                      .withValues(alpha: 0.55),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRepeatSection(
    AppLocalizations l10n,
    ColorScheme scheme,
    int startOfWeek,
    bool isDaily,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final daysOrder = orderedWeekdays(startOfWeek);

    return Container(
      key: const Key('alarm_section_repeat'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                l10n.translate('alarms_repeat_section'),
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              InkWell(
                key: const Key('alarm_daily_toggle'),
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  setState(() {
                    _weekdays = isDaily ? {} : {1, 2, 3, 4, 5, 6, 7};
                  });
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: isDaily,
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: (v) {
                        setState(() {
                          _weekdays =
                              v == true ? {1, 2, 3, 4, 5, 6, 7} : {};
                        });
                      },
                    ),
                    Text(
                      l10n.translate('alarms_repeat_daily'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (int idx = 0; idx < daysOrder.length; idx++) ...[
                if (idx > 0) const SizedBox(width: 6),
                Expanded(
                  child: GestureDetector(
                    key: Key('rule_weekday_${daysOrder[idx]}'),
                    onTap: () {
                      final weekday = daysOrder[idx];
                      setState(() {
                        if (_weekdays.contains(weekday)) {
                          _weekdays.remove(weekday);
                        } else {
                          _weekdays.add(weekday);
                        }
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _weekdays.contains(daysOrder[idx])
                            ? scheme.primary
                            : (isDark
                                ? MizanColors.darkSurface
                                : MizanColors.lightSurface),
                        borderRadius: BorderRadius.circular(10),
                        border: _weekdays.contains(daysOrder[idx])
                            ? null
                            : Border.all(
                                color: isDark
                                    ? MizanColors.borderDark
                                    : MizanColors.borderLight,
                              ),
                      ),
                      child: Text(
                        l10n.translate('weekday_letter_${daysOrder[idx]}'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _weekdays.contains(daysOrder[idx])
                              ? scheme.onPrimary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMissionCard(AppLocalizations l10n, ColorScheme scheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      key: const Key('alarm_section_missions'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                l10n.translate('alarms_missions_section'),
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                '${_missions.length}/${AlarmMission.maxSlots}',
                key: const Key('alarm_missions_count'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (int idx = 0; idx < AlarmMission.maxSlots; idx++) ...[
                if (idx > 0) const SizedBox(width: 8),
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: GestureDetector(
                      key: Key('alarm_mission_slot_$idx'),
                      onTap: () => _openMissionSlot(idx),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        decoration: BoxDecoration(
                          color: idx < _missions.length
                              ? _missions[idx]
                                  .type
                                  .tileColor
                                  .withValues(alpha: isDark ? 0.20 : 0.14)
                              : (isDark
                                  ? MizanColors.darkSurface
                                  : MizanColors.lightSurface),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: idx < _missions.length
                                ? _missions[idx]
                                    .type
                                    .tileColor
                                    .withValues(alpha: 0.55)
                                : (isDark
                                    ? MizanColors.borderDark
                                    : MizanColors.borderLight),
                          ),
                        ),
                        child: Icon(
                          idx < _missions.length
                              ? _missions[idx].type.icon
                              : Icons.add_rounded,
                          color: idx < _missions.length
                              ? _missions[idx].type.tileColor
                              : scheme.onSurfaceVariant,
                          size: 21,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingMenuRow extends StatelessWidget {
  final Key? rowKey;
  final IconData icon;
  final String title;
  final String value;
  final VoidCallback onTap;

  const _SettingMenuRow({
    this.rowKey,
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: rowKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 19, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SoundSelectionSheet extends StatefulWidget {
  final WakeSoundType initialType;
  final String initialSoundId;
  final String initialTitle;
  final String? initialUri;
  final int volumePercent;
  final WakeUpStyle wakeStyle;
  final void Function(
    WakeSoundType type,
    String id,
    String title,
    String? uri,
  ) onSelected;

  const _SoundSelectionSheet({
    required this.initialType,
    required this.initialSoundId,
    required this.initialTitle,
    required this.initialUri,
    required this.volumePercent,
    required this.wakeStyle,
    required this.onSelected,
  });

  @override
  State<_SoundSelectionSheet> createState() => _SoundSelectionSheetState();
}

class _SoundSelectionSheetState extends State<_SoundSelectionSheet> {
  late WakeSoundType _selectedType;
  late String _selectedId;
  late String _selectedTitle;
  String? _selectedUri;
  late String _tab;
  String? _previewingKey;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialType;
    _selectedId = widget.initialSoundId;
    _selectedTitle = widget.initialTitle;
    _selectedUri = widget.initialUri;
    _tab = switch (widget.initialType) {
      WakeSoundType.gentle || WakeSoundType.nature => 'gentle',
      WakeSoundType.device => 'device',
      WakeSoundType.intense => 'intense',
    };
  }

  @override
  void dispose() {
    WakeAlarmService.instance.stopPreview();
    super.dispose();
  }

  Future<void> _tapPreset(AlarmSoundPreset preset) async {
    setState(() {
      _selectedType = preset.type;
      _selectedId = preset.id;
      _selectedTitle = '';
      _selectedUri = null;
      _previewingKey = '${preset.type.name}:${preset.id}';
    });
    widget.onSelected(preset.type, preset.id, '', null);

    await WakeAlarmService.instance.startPreview(
      soundType: preset.type,
      soundId: preset.id,
      soundUri: null,
      volumePercent: widget.volumePercent,
      wakeStyle: widget.wakeStyle,
      duration: WakeAlarmService.previewDuration,
      onPreviewEnded: () {
        if (mounted) setState(() => _previewingKey = null);
      },
    );
  }

  Future<void> _pickDevice() async {
    await WakeAlarmService.instance.stopPreview();
    final picked = await WakeAlarmService.instance.pickDeviceAlarmTone(
      currentUri: _selectedUri,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedType = WakeSoundType.device;
      _selectedId = 'device';
      _selectedTitle = picked.title;
      _selectedUri = picked.uri;
      _previewingKey = 'device';
    });
    widget.onSelected(WakeSoundType.device, 'device', picked.title, picked.uri);
    await WakeAlarmService.instance.startPreview(
      soundType: WakeSoundType.device,
      soundId: 'device',
      soundUri: picked.uri,
      volumePercent: widget.volumePercent,
      wakeStyle: widget.wakeStyle,
      duration: WakeAlarmService.previewDuration,
      onPreviewEnded: () {
        if (mounted) setState(() => _previewingKey = null);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final list = _tab == 'intense'
        ? AlarmSoundCatalog.intense
        : AlarmSoundCatalog.gentle;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.9,
        builder: (context, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.translate('alarms_sound_section'),
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.translate('alarms_sound_preview_hint'),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: 'intense',
                      label: Text(l10n.translate('alarms_sound_cat_intense')),
                    ),
                    ButtonSegment(
                      value: 'gentle',
                      label: Text(l10n.translate('alarms_sound_cat_gentle')),
                    ),
                    ButtonSegment(
                      value: 'device',
                      label: Text(l10n.translate('alarms_sound_cat_device')),
                    ),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (s) => setState(() => _tab = s.first),
                ),
              ),
            ),
            Expanded(
              child: _tab == 'device'
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest
                              .withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.phone_android_rounded,
                                    color: scheme.primary),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _selectedType == WakeSoundType.device &&
                                            _selectedTitle.isNotEmpty
                                        ? _selectedTitle
                                        : l10n.translate(
                                            'alarms_sound_device_default'),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            FilledButton.tonalIcon(
                              onPressed: _pickDevice,
                              icon: const Icon(Icons.library_music_outlined,
                                  size: 18),
                              label: Text(
                                  l10n.translate('alarms_sound_pick_device')),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollCtrl,
                      padding: EdgeInsets.fromLTRB(
                        16,
                        4,
                        16,
                        28 + MediaQuery.viewPaddingOf(context).bottom,
                      ),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) {
                        final p = list[i];
                        final selected =
                            _selectedType == p.type && _selectedId == p.id;
                        final isPlaying =
                            _previewingKey == '${p.type.name}:${p.id}';
                        return Material(
                          color: selected
                              ? scheme.primary.withValues(alpha: 0.14)
                              : scheme.surfaceContainerHighest
                                  .withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            key: Key('sound_item_${p.id}'),
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _tapPreset(p),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    isPlaying
                                        ? Icons.graphic_eq_rounded
                                        : p.icon,
                                    color: selected
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      l10n.translate(p.l10nKey),
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: selected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (selected)
                                    Icon(Icons.check_circle_rounded,
                                        color: scheme.primary, size: 20),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class AlarmEditorResult {
  final WakeAlarm? savedAlarm;
  final String? deletedAlarmId;

  const AlarmEditorResult._({this.savedAlarm, this.deletedAlarmId});

  factory AlarmEditorResult.saved(WakeAlarm alarm) =>
      AlarmEditorResult._(savedAlarm: alarm);

  factory AlarmEditorResult.deleted(String id) =>
      AlarmEditorResult._(deletedAlarmId: id);
}
