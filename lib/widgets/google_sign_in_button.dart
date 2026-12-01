import 'package:flutter/material.dart';

/// Google Sign-In button following Google's brand guidelines.
class GoogleSignInButton extends StatelessWidget {
  final bool loading;
  final String label;
  final VoidCallback? onPressed;

  const GoogleSignInButton({
    super.key,
    required this.loading,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final buttonBg = isDark ? const Color(0xFF4285F4) : Colors.white;
    final buttonFg = isDark ? Colors.white : const Color(0xFF1F1F1F);
    final buttonBorder = isDark ? Colors.transparent : const Color(0xFFDADADA);

    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: buttonBg,
          foregroundColor: buttonFg,
          side: BorderSide(color: buttonBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          elevation: isDark ? 0 : 1,
        ).copyWith(
          overlayColor: WidgetStateProperty.all(
            cs.primary.withValues(alpha: 0.08),
          ),
        ),
        child: loading
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isDark ? Colors.white : const Color(0xFF4285F4),
                  ),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const _GoogleLogo(size: 22),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: buttonFg,
                        letterSpacing: 0.1,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Draws the Google "G" logo using plain Canvas — no image asset required.
class _GoogleLogo extends StatelessWidget {
  final double size;
  const _GoogleLogo({this.size = 24});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _GoogleLogoPainter(),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final center = Offset(r, r);

    canvas.drawCircle(center, r, Paint()..color = Colors.white);

    const blue = Color(0xFF4285F4);
    const red = Color(0xFFEA4335);
    const yellow = Color(0xFFFBBC05);
    const green = Color(0xFF34A853);

    final rect = Rect.fromCircle(center: center, radius: r * 0.76);
    final strokeW = r * 0.38;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.butt;

    paint.color = blue;
    canvas.drawArc(rect, -0.52, 1.57, false, paint);

    paint.color = red;
    canvas.drawArc(rect, -2.62, 1.57, false, paint);

    paint.color = yellow;
    canvas.drawArc(rect, 2.09, 1.05, false, paint);

    paint.color = green;
    canvas.drawArc(rect, 3.14, 1.05, false, paint);

    final barPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final barRect = Rect.fromLTWH(
      center.dx - strokeW * 0.1,
      center.dy - strokeW * 0.5,
      r * 0.76,
      strokeW,
    );
    canvas.drawRect(barRect, barPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
