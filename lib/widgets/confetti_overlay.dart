import 'dart:math';
import 'package:flutter/material.dart';

class ConfettiParticle {
  double x;
  double y;
  double vx;
  double vy;
  double size;
  Color color;
  double rotation;
  double rotationSpeed;
  double opacity;

  ConfettiParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.size,
    required this.color,
    required this.rotation,
    required this.rotationSpeed,
    required this.opacity,
  });
}

class GentleConfettiController extends ChangeNotifier {
  final List<ConfettiParticle> particles = [];
  bool isPlaying = false;

  void celebrate({int count = 35}) {
    final rand = Random();
    final colors = [
      const Color(0xFF6F69AF), // Lavender
      const Color(0xFF4C6653), // Sage
      const Color(0xFFC36644), // Clay
      const Color(0xFFB5873E), // Warm Amber
      const Color(0xFF3B7A84), // Teal
      const Color(0xFF7C3AED), // Violet
    ];

    particles.clear();
    for (int i = 0; i < count; i++) {
      particles.add(ConfettiParticle(
        x: 0.2 + rand.nextDouble() * 0.6,
        y: 0.1 + rand.nextDouble() * 0.3,
        vx: (rand.nextDouble() - 0.5) * 1.8,
        vy: 1.2 + rand.nextDouble() * 2.2,
        size: 5 + rand.nextDouble() * 6,
        color: colors[rand.nextInt(colors.length)],
        rotation: rand.nextDouble() * 2 * pi,
        rotationSpeed: (rand.nextDouble() - 0.5) * 4,
        opacity: 0.95,
      ));
    }
    isPlaying = true;
    notifyListeners();
  }

  void update() {
    if (!isPlaying) return;
    bool anyAlive = false;
    for (final p in particles) {
      p.x += p.vx * 0.005;
      p.y += p.vy * 0.012;
      p.rotation += p.rotationSpeed * 0.05;
      p.opacity -= 0.018;
      if (p.opacity > 0 && p.y < 1.1) {
        anyAlive = true;
      }
    }
    if (!anyAlive) {
      isPlaying = false;
      particles.clear();
    }
    notifyListeners();
  }
}

class GentleConfettiOverlay extends StatefulWidget {
  final GentleConfettiController controller;
  final Widget child;

  const GentleConfettiOverlay({
    super.key,
    required this.controller,
    required this.child,
  });

  @override
  State<GentleConfettiOverlay> createState() => _GentleConfettiOverlayState();
}

class _GentleConfettiOverlayState extends State<GentleConfettiOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 16),
    )..addListener(() {
        if (widget.controller.isPlaying) {
          widget.controller.update();
        }
      });

    widget.controller.addListener(_onControllerChange);
  }

  void _onControllerChange() {
    if (widget.controller.isPlaying && !_animController.isAnimating) {
      _animController.repeat();
    } else if (!widget.controller.isPlaying && _animController.isAnimating) {
      _animController.stop();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChange);
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (widget.controller.isPlaying)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _ConfettiPainter(particles: widget.controller.particles),
              ),
            ),
          ),
      ],
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final List<ConfettiParticle> particles;

  _ConfettiPainter({required this.particles});

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      if (p.opacity <= 0) continue;
      final paint = Paint()
        ..color = p.color.withValues(alpha: p.opacity.clamp(0.0, 1.0))
        ..style = PaintingStyle.fill;

      canvas.save();
      final px = p.x * size.width;
      final py = p.y * size.height;
      canvas.translate(px, py);
      canvas.rotate(p.rotation);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.6),
          const Radius.circular(2),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => true;
}
