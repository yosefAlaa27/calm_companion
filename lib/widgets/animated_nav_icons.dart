import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Calendar icon for the Today tab that performs a fast 3D top-edge leaf flip
/// revealing the next day's number during the transition.
class TodayCalendarNavIcon extends StatelessWidget {
  final Animation<double> animation;
  final Color color;
  final int? currentDay;

  const TodayCalendarNavIcon({
    super.key,
    required this.animation,
    required this.color,
    this.currentDay,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final todayNum = currentDay ?? now.day;
    final tomorrowNum = now.add(const Duration(days: 1)).day;

    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = disableAnimations ? 0.0 : animation.value;
        final isAnimating = !disableAnimations && t > 0.0 && t < 1.0;
        final curved = Curves.easeInOutCubic.transform(t);
        final flipAngle = isAnimating ? -curved * math.pi * 0.94 : 0.0;
        final topLeafOpacity =
            isAnimating ? (1.0 - ((t - 0.45) / 0.45).clamp(0.0, 1.0)) : 1.0;

        return SizedBox(
          width: 24,
          height: 24,
          child: Stack(
            alignment: Alignment.bottomCenter,
            clipBehavior: Clip.none,
            children: [
              // Base / next sheet revealed underneath during top-hinged page flip
              _CalendarPageFace(
                dayNumber: isAnimating ? tomorrowNum : todayNum,
                color: color,
              ),
              if (isAnimating && topLeafOpacity > 0.0)
                Opacity(
                  opacity: topLeafOpacity,
                  child: Transform(
                    alignment: Alignment.topCenter,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0045)
                      ..rotateX(flipAngle),
                    child: _CalendarPageFace(
                      dayNumber: todayNum,
                      color: color,
                      fillBackground: Theme.of(context).colorScheme.surface,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CalendarPageFace extends StatelessWidget {
  final int dayNumber;
  final Color color;
  final Color? fillBackground;

  const _CalendarPageFace({
    required this.dayNumber,
    required this.color,
    this.fillBackground,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 22,
      height: 23,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 21,
            height: 20,
            decoration: BoxDecoration(
              color: fillBackground,
              borderRadius: BorderRadius.circular(4.5),
              border: Border.all(color: color, width: 1.6),
            ),
            child: Column(
              children: [
                Container(
                  height: 5.5,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(2.5),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '$dayNumber',
                      style: TextStyle(
                        fontSize: 9.5,
                        height: 1.0,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Tear-off binding rings on top
          Positioned(
            top: 0,
            left: 5.5,
            child: Container(
              width: 2.2,
              height: 5.0,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(1.2),
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 5.5,
            child: Container(
              width: 2.2,
              height: 5.0,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(1.2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Alarm-clock icon for the Focus tab:
/// - Clock body wiggles left/right like a ringing alarm clock.
/// - Clock hand completes one smooth, continuous 360-degree rotation.
/// - Visual only (no sound, no haptics).
class FocusClockNavIcon extends StatelessWidget {
  final Animation<double> animation;
  final Color color;
  final bool isSelected;

  const FocusClockNavIcon({
    super.key,
    required this.animation,
    required this.color,
    required this.isSelected,
  });

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = disableAnimations ? 0.0 : animation.value;
        final isAnimating = !disableAnimations && t > 0.0 && t < 1.0;
        final handAngle = isAnimating
            ? Curves.easeInOutCubic.transform(t) * math.pi * 2
            : 0.0;
        final wiggleAngle =
            isAnimating ? math.sin(t * math.pi * 6) * 0.16 * (1.0 - t) : 0.0;

        return Transform.rotate(
          angle: wiggleAngle,
          child: CustomPaint(
            size: const Size(22, 22),
            painter: _AlarmClockPainter(
              color: color,
              handAngle: handAngle,
              filledCenter: isSelected,
            ),
          ),
        );
      },
    );
  }
}

class _AlarmClockPainter extends CustomPainter {
  final Color color;
  final double handAngle;
  final bool filledCenter;

  const _AlarmClockPainter({
    required this.color,
    required this.handAngle,
    required this.filledCenter,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    final center = Offset(size.width / 2, size.height / 2 + 1.2);
    final radius = size.width * 0.36;

    // Alarm clock ears
    canvas.drawLine(
      Offset(center.dx - radius * 0.9, center.dy - radius * 0.85),
      Offset(center.dx - radius * 0.45, center.dy - radius * 1.18),
      stroke,
    );
    canvas.drawLine(
      Offset(center.dx + radius * 0.9, center.dy - radius * 0.85),
      Offset(center.dx + radius * 0.45, center.dy - radius * 1.18),
      stroke,
    );

    // Clock body
    canvas.drawCircle(center, radius, stroke);
    if (filledCenter) {
      canvas.drawCircle(
        center,
        1.4,
        Paint()..color = color,
      );
    }

    // Short static hour tick + smooth 360-degree rotating minute hand
    final handLength = radius * 0.68;
    final theta = -math.pi / 2 + handAngle;
    final tip = Offset(
      center.dx + math.cos(theta) * handLength,
      center.dy + math.sin(theta) * handLength,
    );
    canvas.drawLine(center, tip, stroke);

    final shortTip = Offset(
      center.dx + radius * 0.42,
      center.dy,
    );
    canvas.drawLine(center, shortTip, stroke);
  }

  @override
  bool shouldRepaint(_AlarmClockPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.handAngle != handAngle ||
      oldDelegate.filledCenter != filledCenter;
}

/// Standard profile avatar icon (circle + person silhouette) for the "Me" tab.
/// On tap, the outer circle stays stationary while the silhouette rises & fades
/// into view from behind/below the lower edge of the circle.
class MeProfileNavIcon extends StatelessWidget {
  final Animation<double> animation;
  final Color color;
  final bool isSelected;

  const MeProfileNavIcon({
    super.key,
    required this.animation,
    required this.color,
    required this.isSelected,
  });

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = disableAnimations ? 0.0 : animation.value;
        final isAnimating = !disableAnimations && t > 0.0 && t < 1.0;
        final curved = isAnimating ? Curves.easeOutCubic.transform(t) : 1.0;
        final offsetY = isAnimating ? (1.0 - curved) * 10.0 : 0.0;
        final opacity = isAnimating ? curved.clamp(0.0, 1.0) : 1.0;

        return Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: color,
              width: isSelected ? 2.0 : 1.7,
            ),
          ),
          child: ClipOval(
            child: Opacity(
              opacity: opacity,
              child: Transform.translate(
                offset: Offset(0, offsetY),
                child: CustomPaint(
                  size: const Size(22, 22),
                  painter: _PersonSilhouettePainter(color: color),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PersonSilhouettePainter extends CustomPainter {
  final Color color;

  const _PersonSilhouettePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final cx = size.width / 2;
    // Head
    canvas.drawCircle(Offset(cx, size.height * 0.36), size.width * 0.17, paint);
    // Shoulders
    final shouldersRect = Rect.fromCenter(
      center: Offset(cx, size.height * 0.86),
      width: size.width * 0.72,
      height: size.height * 0.56,
    );
    canvas.drawOval(shouldersRect, paint);
  }

  @override
  bool shouldRepaint(_PersonSilhouettePainter oldDelegate) =>
      oldDelegate.color != color;
}
