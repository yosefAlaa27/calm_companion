import 'dart:async';
import 'package:flutter/material.dart';
import '../services/limit_rule_engine.dart';

/// Calm, curvy full-screen block screen shown when an app limit is reached.
class CalmBlockScreen extends StatelessWidget {
  final String appName;
  final String unlockText;
  final VoidCallback onGoHome;

  const CalmBlockScreen({
    super.key,
    required this.appName,
    required this.unlockText,
    required this.onGoHome,
  });

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scheme.primary.withValues(alpha: 0.14),
                  ),
                  child: Icon(
                    Icons.lock_clock_rounded,
                    size: 44,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  isAr ? 'انتهى الوقت لتطبيق $appName' : "Time's up for $appName",
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  unlockText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 36),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    onPressed: onGoHome,
                    child: Text(
                      isAr ? 'العودة للرئيسية' : 'Go home',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Zen-Timer-inspired breathing Mindful Pause screen.
class ZenMindfulPauseScreen extends StatefulWidget {
  final String appName;
  final int pauseSeconds;
  final double remainingSessions;
  final int totalSessions;
  final VoidCallback onEnter;
  final VoidCallback onExit;

  const ZenMindfulPauseScreen({
    super.key,
    required this.appName,
    required this.pauseSeconds,
    required this.remainingSessions,
    required this.totalSessions,
    required this.onEnter,
    required this.onExit,
  });

  @override
  State<ZenMindfulPauseScreen> createState() => _ZenMindfulPauseScreenState();
}

class _ZenMindfulPauseScreenState extends State<ZenMindfulPauseScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breathController;
  late int _secondsLeft;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _secondsLeft = widget.pauseSeconds;
    _breathController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_secondsLeft <= 1) {
        t.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _breathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final scheme = Theme.of(context).colorScheme;
    final remText =
        '${LimitRuleEngine.formatSessionCount(widget.remainingSessions)} ${isAr ? 'من' : 'of'} ${widget.totalSessions}';

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  remText,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 28),
                AnimatedBuilder(
                  animation: _breathController,
                  builder: (context, child) {
                    final scale = 0.92 + (_breathController.value * 0.16);
                    return Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 160,
                        height: 160,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              scheme.primary.withValues(alpha: 0.28),
                              scheme.primary.withValues(alpha: 0.08),
                            ],
                          ),
                        ),
                        child: Container(
                          width: 112,
                          height: 112,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: scheme.primary.withValues(alpha: 0.18),
                          ),
                          child: Text(
                            _secondsLeft > 0 ? '$_secondsLeft' : '✓',
                            style: TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 28),
                Text(
                  _secondsLeft > 0
                      ? (isAr ? 'خذ نفساً هادئاً' : 'Take a calm breath')
                      : (isAr
                          ? 'هل تود الدخول إلى ${widget.appName}؟'
                          : 'Enter ${widget.appName}?'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 36),
                if (_secondsLeft == 0) ...[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      onPressed: widget.onEnter,
                      child: Text(isAr ? 'دخول' : 'Enter'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      onPressed: widget.onExit,
                      child: Text(isAr ? 'خروج' : 'Exit'),
                    ),
                  ),
                ] else
                  const SizedBox(height: 110),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
