import 'package:flutter/material.dart';

/// Mizan 360 in-app brand mark:
/// Three interlocking Venn-style circles with a bold check mark in the center
/// on a rounded-square purple gradient background.
class MizanLogo extends StatelessWidget {
  final double size;
  final List<Color>? gradientColors;

  const MizanLogo({super.key, this.size = 40, this.gradientColors});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MizanLogoPainter(gradientColors: gradientColors),
      ),
    );
  }
}

class _MizanLogoPainter extends CustomPainter {
  final List<Color>? gradientColors;

  const _MizanLogoPainter({this.gradientColors});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final rect = Rect.fromLTWH(0, 0, s, s);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.22));

    final colors = gradientColors ??
        const [
          Color(0xFF4C1D95),
          Color(0xFF7C3AED),
          Color(0xFFA78BFA),
        ];

    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ).createShader(rect);
    canvas.drawRRect(rrect, bgPaint);

    final cx = s * 0.5;
    final cy = s * 0.52;
    final r = s * 0.21;
    final offset = s * 0.12;

    final centers = [
      Offset(cx, cy - offset),
      Offset(cx - offset * 0.866, cy + offset * 0.5),
      Offset(cx + offset * 0.866, cy + offset * 0.5),
    ];

    final fillPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.045).clamp(1.2, 4.0);

    for (final c in centers) {
      canvas.drawCircle(c, r, fillPaint);
      canvas.drawCircle(c, r, strokePaint);
    }

    final checkPath = Path()
      ..moveTo(cx - s * 0.08, cy + s * 0.01)
      ..lineTo(cx - s * 0.015, cy + s * 0.075)
      ..lineTo(cx + s * 0.095, cy - s * 0.055);

    final checkPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.075).clamp(1.8, 6.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(checkPath, checkPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
