import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../l10n/app_localizations.dart';
import '../services/focus_controller.dart';
import '../services/storage_service.dart';
import 'alarm_reliability_screen.dart';
import 'alarms_list_screen.dart';
import 'focus_analytics_settings_screen.dart';
import 'focus_timer_screen.dart';

/// Host screen for the Timer bottom tab.
///
/// Displays a two-segment switch (`Focus | Alarms`) at the top while keeping
/// [FocusTimerScreen] mounted inside an [IndexedStack] so running focus timers
/// are never disrupted when switching to Alarms.
///
/// `Focus` (`'timer'`) is always the default segment and is never persisted
/// across tab switches or app restarts.
class FocusHubScreen extends StatefulWidget {
  final StorageService storageService;
  final FocusController focusController;
  final bool isActiveTab;

  const FocusHubScreen({
    super.key,
    required this.storageService,
    required this.focusController,
    this.isActiveTab = true,
  });

  @override
  State<FocusHubScreen> createState() => FocusHubScreenState();
}

class FocusHubScreenState extends State<FocusHubScreen> {
  String _segment = 'timer'; // 'timer' | 'alarms'

  @override
  void initState() {
    super.initState();
    _segment = 'timer';
  }

  @override
  void didUpdateWidget(covariant FocusHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.isActiveTab && !widget.isActiveTab) ||
        (!oldWidget.isActiveTab && widget.isActiveTab)) {
      _segment = 'timer';
    }
  }

  /// Resets the top segment toggle back to `Focus` (`'timer'`).
  void resetToFocus() {
    if (!mounted || _segment == 'timer') return;
    setState(() => _segment = 'timer');
  }

  void _selectSegment(String next) {
    if (_segment == next) return;
    setState(() => _segment = next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAlarms = _segment == 'alarms';

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 50,
        title: Text(
          l10n.translate(isAlarms ? 'alarms_title' : 'focus_timer_title'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        actions: [
          if (!isAlarms)
            IconButton(
              key: const Key('focus_analytics_settings_btn'),
              tooltip: l10n.translate('focus_analytics_settings'),
              icon: const Icon(Symbols.analytics, size: 22),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => FocusAnalyticsSettingsScreen(
                      storageService: widget.storageService,
                      focusController: widget.focusController,
                    ),
                  ),
                );
              },
            )
          else
            IconButton(
              key: const Key('alarms_reliability_btn'),
              tooltip: l10n.translate('alarms_reliability_title'),
              icon: const Icon(Icons.verified_user_outlined, size: 21),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const AlarmReliabilityScreen(),
                  ),
                );
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                key: const Key('focus_hub_segment'),
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity(vertical: -2),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: WidgetStatePropertyAll(
                    TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
                segments: [
                  ButtonSegment(
                    value: 'timer',
                    icon: const Icon(Icons.timer_outlined, size: 17),
                    label: Text(l10n.translate('focus_segment_timer')),
                  ),
                  ButtonSegment(
                    value: 'alarms',
                    icon: const Icon(Icons.alarm_rounded, size: 17),
                    label: Text(l10n.translate('focus_segment_alarms')),
                  ),
                ],
                selected: {_segment},
                onSelectionChanged: (s) => _selectSegment(s.first),
              ),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: isAlarms ? 1 : 0,
              children: [
                FocusTimerScreen(
                  storageService: widget.storageService,
                  focusController: widget.focusController,
                  embedded: true,
                ),
                AlarmsListScreen(
                  storageService: widget.storageService,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
