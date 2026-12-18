import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/alarm_mission.dart';

/// Opens the rounded dark bottom sheet titled "Mission" with Group A (Main
/// Missions, soft teal/cyan icon tiles) and Group B ("Wake your body", soft
/// purple icon tiles). Zero Photo mission, zero PRO/HOT/BEST badges.
Future<AlarmMission?> showAlarmMissionPickerSheet(BuildContext context) {
  return showModalBottomSheet<AlarmMission>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => const _MissionPickerSheet(),
  );
}

/// Opens a clean configuration bottom sheet for a selected or existing mission.
Future<AlarmMissionConfigResult?> showAlarmMissionConfigSheet(
  BuildContext context, {
  required AlarmMission mission,
  bool allowRemove = false,
}) {
  return showModalBottomSheet<AlarmMissionConfigResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _MissionConfigSheet(
      initial: mission,
      allowRemove: allowRemove,
    ),
  );
}

class AlarmMissionConfigResult {
  final AlarmMission? mission;
  final bool removed;

  const AlarmMissionConfigResult._({this.mission, this.removed = false});

  factory AlarmMissionConfigResult.saved(AlarmMission m) =>
      AlarmMissionConfigResult._(mission: m);

  factory AlarmMissionConfigResult.removed() =>
      const AlarmMissionConfigResult._(removed: true);
}

class _MissionPickerSheet extends StatelessWidget {
  const _MissionPickerSheet();

  Future<void> _selectType(BuildContext context, AlarmMissionType type) async {
    final defaults = AlarmMission.defaults(type);
    final res = await showAlarmMissionConfigSheet(
      context,
      mission: defaults,
      allowRemove: false,
    );
    if (res?.mission != null && context.mounted) {
      Navigator.of(context).pop(res!.mission);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final mainMissions = const [
      AlarmMissionType.findColorTiles,
      AlarmMissionType.typing,
      AlarmMissionType.math,
    ];
    final bodyMissions = const [
      AlarmMissionType.step,
      AlarmMissionType.qrBarcode,
      AlarmMissionType.shake,
      AlarmMissionType.squat,
    ];

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.74,
        minChildSize: 0.48,
        maxChildSize: 0.9,
        builder: (context, scrollCtrl) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.translate('alarms_mission_sheet_title'),
                      key: const Key('mission_sheet_title'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('mission_sheet_close'),
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                children: [
                  ...mainMissions.map(
                    (t) => _MissionPickerRow(
                      type: t,
                      onTap: () => _selectType(context, t),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    child: Text(
                      l10n.translate('alarms_mission_group_body'),
                      key: const Key('mission_group_wake_body'),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  ...bodyMissions.map(
                    (t) => _MissionPickerRow(
                      type: t,
                      onTap: () => _selectType(context, t),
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

class _MissionPickerRow extends StatelessWidget {
  final AlarmMissionType type;
  final VoidCallback onTap;

  const _MissionPickerRow({
    required this.type,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final tileAccent = type.tileColor;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.36),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          key: Key('mission_option_${type.name}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: tileAccent.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: tileAccent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(type.icon, color: tileAccent, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.translate(type.l10nKey),
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.translate('${type.l10nKey}_desc'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: scheme.onSurfaceVariant,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MissionConfigSheet extends StatefulWidget {
  final AlarmMission initial;
  final bool allowRemove;

  const _MissionConfigSheet({
    required this.initial,
    required this.allowRemove,
  });

  @override
  State<_MissionConfigSheet> createState() => _MissionConfigSheetState();
}

class _MissionConfigSheetState extends State<_MissionConfigSheet> {
  late int _rounds;
  late int _targetCount;
  late String _sensitivity;
  late final TextEditingController _phraseCtrl;
  late final TextEditingController _codeCtrl;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _rounds = widget.initial.rounds;
    _targetCount = widget.initial.targetCount;
    _sensitivity = widget.initial.sensitivity;
    _phraseCtrl = TextEditingController(text: widget.initial.targetPhrase);
    _codeCtrl = TextEditingController(text: widget.initial.targetLabel);
  }

  @override
  void dispose() {
    _phraseCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _confirm() {
    final l10n = AppLocalizations.of(context);
    final type = widget.initial.type;

    if (type == AlarmMissionType.typing && _phraseCtrl.text.trim().isEmpty) {
      setState(() {
        _validationError = l10n.translate('mission_typing_required');
      });
      return;
    }
    if (type == AlarmMissionType.qrBarcode && _codeCtrl.text.trim().isEmpty) {
      setState(() {
        _validationError = l10n.translate('mission_qr_required');
      });
      return;
    }

    final updated = widget.initial.copyWith(
      rounds: _rounds,
      targetCount: _targetCount,
      sensitivity: _sensitivity,
      targetPhrase: _phraseCtrl.text.trim(),
      targetLabel: _codeCtrl.text.trim(),
    );
    Navigator.of(context).pop(AlarmMissionConfigResult.saved(updated));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final type = widget.initial.type;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: type.tileColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(type.icon, color: type.tileColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.translate(type.l10nKey),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              l10n.translate('${type.l10nKey}_desc'),
              style: TextStyle(fontSize: 13.5, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),

            if (type == AlarmMissionType.findColorTiles) ...[
              Text(
                '${l10n.translate('mission_rounds_label')}: $_rounds',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [1, 2, 3, 4, 5].map((r) {
                  return ChoiceChip(
                    label: Text('$r'),
                    selected: _rounds == r,
                    onSelected: (_) => setState(() => _rounds = r),
                  );
                }).toList(),
              ),
            ] else if (type == AlarmMissionType.typing) ...[
              // Clean empty custom text input — zero presets or default phrases
              TextField(
                key: const Key('mission_typing_phrase_field'),
                controller: _phraseCtrl,
                autofocus: true,
                enableSuggestions: false,
                autocorrect: false,
                onChanged: (_) {
                  if (_validationError != null) {
                    setState(() => _validationError = null);
                  }
                },
                decoration: InputDecoration(
                  hintText: l10n.translate('mission_typing_hint'),
                  errorText: _validationError,
                ),
              ),
            ] else if (type == AlarmMissionType.math) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: type.tileColor.withValues(alpha: 0.4),
                  ),
                ),
                child: const Text(
                  '40+26=   •   83-19=',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
            ] else if (type == AlarmMissionType.step ||
                type == AlarmMissionType.shake ||
                type == AlarmMissionType.squat) ...[
              Text(
                '${l10n.translate('mission_count_label')}: $_targetCount',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Slider(
                value: _targetCount
                    .toDouble()
                    .clamp(
                      type == AlarmMissionType.squat ? 5.0 : 10.0,
                      type == AlarmMissionType.squat ? 40.0 : 80.0,
                    ),
                min: type == AlarmMissionType.squat ? 5 : 10,
                max: type == AlarmMissionType.squat ? 40 : 80,
                divisions: type == AlarmMissionType.squat ? 7 : 14,
                onChanged: (v) => setState(() => _targetCount = v.round()),
              ),
              if (type == AlarmMissionType.shake) ...[
                const SizedBox(height: 6),
                Text(
                  l10n.translate('mission_sensitivity_label'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'low',
                      label: Text(l10n.translate('mission_sens_low')),
                    ),
                    ButtonSegment(
                      value: 'medium',
                      label: Text(l10n.translate('mission_sens_medium')),
                    ),
                    ButtonSegment(
                      value: 'high',
                      label: Text(l10n.translate('mission_sens_high')),
                    ),
                  ],
                  selected: {_sensitivity},
                  onSelectionChanged: (s) =>
                      setState(() => _sensitivity = s.first),
                ),
              ],
            ] else if (type == AlarmMissionType.qrBarcode) ...[
              TextField(
                key: const Key('mission_qr_code_field'),
                controller: _codeCtrl,
                onChanged: (_) => setState(() => _validationError = null),
                decoration: InputDecoration(
                  labelText: l10n.translate('mission_qr_saved_label'),
                  hintText: l10n.translate('mission_qr_enter_hint'),
                  errorText: _validationError,
                  prefixIcon: Icon(Icons.qr_code_2_rounded, color: type.tileColor),
                ),
              ),
              if (_codeCtrl.text.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: type.tileColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: type.tileColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.qr_code_2_rounded,
                          color: type.tileColor, size: 28),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.translate('mission_qr_saved_label'),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              _codeCtrl.text.trim(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],

            const SizedBox(height: 20),
            Row(
              children: [
                if (widget.allowRemove) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context)
                          .pop(AlarmMissionConfigResult.removed()),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.error,
                      ),
                      child: Text(l10n.translate('alarms_mission_remove')),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: FilledButton(
                    key: const Key('mission_config_confirm_btn'),
                    onPressed: _confirm,
                    child: Text(l10n.translate('alarms_mission_done')),
                  ),
                ),
              ],
            ),
            ],
          ),
        ),
      ),
    );
  }
}
