import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Custom-drawn geometric Mizan 360 logo:
/// - Open 360-degree outer ring
/// - Central balance pillar
/// - Bold tilted geometric beam
/// - Two filled bowl-shaped pans
class MizanLogo extends StatelessWidget {
  final double size;
  final Color? primaryColor;
  final Color? accentColor;

  const MizanLogo({
    super.key,
    this.size = 48,
    this.primaryColor,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final primary = primaryColor ?? scheme.primary;
    final accent = accentColor ?? scheme.secondary;

    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MizanLogoPainter(
          primary: primary,
          accent: accent,
        ),
      ),
    );
  }
}

class _MizanLogoPainter extends CustomPainter {
  final Color primary;
  final Color accent;

  const _MizanLogoPainter({
    required this.primary,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: s * 0.44);

    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [primary, accent],
    ).createShader(Rect.fromCircle(center: center, radius: s * 0.5));

    // 1. Open "360" ring (300 degrees arc)
    final ringPaint = Paint()
      ..shader = gradient
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.085
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      rect,
      -math.pi * 0.35,
      math.pi * 1.70,
      false,
      ringPaint,
    );

    // 2. Central pillar + base
    final pillarPaint = Paint()
      ..shader = gradient
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.075
      ..strokeCap = StrokeCap.round;

    final topPivot = Offset(center.dx, center.dy - s * 0.16);
    final baseCenter = Offset(center.dx, center.dy + s * 0.25);
    canvas.drawLine(topPivot, baseCenter, pillarPaint);

    // Base bar
    canvas.drawLine(
      Offset(center.dx - s * 0.14, baseCenter.dy),
      Offset(center.dx + s * 0.14, baseCenter.dy),
      pillarPaint,
    );

    // 3. Tilted balance beam (-8 degrees)
    const tiltRad = -0.14;
    final beamHalf = s * 0.27;
    final leftTip = Offset(
      topPivot.dx - beamHalf * math.cos(tiltRad),
      topPivot.dy - beamHalf * math.sin(tiltRad),
    );
    final rightTip = Offset(
      topPivot.dx + beamHalf * math.cos(tiltRad),
      topPivot.dy + beamHalf * math.sin(tiltRad),
    );

    final beamPaint = Paint()
      ..shader = gradient
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.07
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(leftTip, rightTip, beamPaint);

    // Pivot dot
    final fillPaint = Paint()
      ..shader = gradient
      ..style = PaintingStyle.fill;
    canvas.drawCircle(topPivot, s * 0.055, fillPaint);

    // 4. Suspension lines + filled bowl-shaped pans
    final cordPaint = Paint()
      ..shader = gradient
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.036
      ..strokeCap = StrokeCap.round;

    void drawPan(Offset tip) {
      final panY = tip.dy + s * 0.16;
      final panHalfW = s * 0.115;
      final panDepth = s * 0.095;

      canvas.drawLine(tip, Offset(tip.dx - panHalfW * 0.72, panY), cordPaint);
      canvas.drawLine(tip, Offset(tip.dx + panHalfW * 0.72, panY), cordPaint);

      final panPath = Path()
        ..moveTo(tip.dx - panHalfW, panY)
        ..lineTo(tip.dx + panHalfW, panY)
        ..quadraticBezierTo(
          tip.dx + panHalfW * 0.85,
          panY + panDepth,
          tip.dx,
          panY + panDepth,
        )
        ..quadraticBezierTo(
          tip.dx - panHalfW * 0.85,
          panY + panDepth,
          tip.dx - panHalfW,
          panY,
        )
        ..close();
      canvas.drawPath(panPath, fillPaint);
    }

    drawPan(leftTip);
    drawPan(rightTip);
  }

  @override
  bool shouldRepaint(covariant _MizanLogoPainter oldDelegate) =>
      oldDelegate.primary != primary || oldDelegate.accent != accent;
}
