import 'package:flutter/material.dart';

class ExerciseIllustration extends StatelessWidget {
  const ExerciseIllustration({super.key, this.loadType});
  final String? loadType;

  @override
  Widget build(BuildContext context) {
    final (variant, label) = switch (loadType) {
      'cardio' => (1, 'Бег'),
      'warmup' => (2, 'Разминка плеч'),
      'mobility' || 'recovery' => (3, 'Растяжка'),
      _ => (0, 'Силовое упражнение'),
    };
    return Semantics(
      image: true,
      label: 'Учебная иллюстрация: $label',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: CustomPaint(painter: _ExercisePainter(variant)),
        ),
      ),
    );
  }
}

class _ExercisePainter extends CustomPainter {
  const _ExercisePainter(this.variant);
  final int variant;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 320, size.height / 240);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 320, 240),
      Paint()..color = const Color(0xFFFBEAE4),
    );
    canvas.drawCircle(
      const Offset(250, 60),
      64,
      Paint()..color = const Color(0xFFFFF8F3),
    );
    final ink = Paint()
      ..color = const Color(0xFF1B1B18)
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final accent = Paint()
      ..color = const Color(0xFFF53003)
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    final (head, lines) = switch (variant) {
      1 => (
        const Offset(174, 50),
        const [
          [Offset(168, 78), Offset(146, 128)],
          [Offset(161, 94), Offset(192, 110), Offset(212, 84)],
          [Offset(161, 94), Offset(129, 84), Offset(111, 112)],
          [Offset(146, 128), Offset(178, 161), Offset(143, 198)],
          [Offset(146, 128), Offset(112, 163), Offset(73, 162)],
        ],
      ),
      2 => (
        const Offset(160, 48),
        const [
          [Offset(160, 76), Offset(160, 134)],
          [Offset(160, 93), Offset(126, 75), Offset(112, 40)],
          [Offset(160, 93), Offset(194, 75), Offset(208, 40)],
          [Offset(160, 134), Offset(138, 196)],
          [Offset(160, 134), Offset(182, 196)],
        ],
      ),
      3 => (
        const Offset(191, 70),
        const [
          [Offset(178, 94), Offset(141, 133)],
          [Offset(174, 100), Offset(215, 113), Offset(250, 132)],
          [Offset(174, 100), Offset(188, 137), Offset(220, 149)],
          [Offset(141, 133), Offset(105, 177), Offset(64, 192)],
          [Offset(141, 133), Offset(181, 180), Offset(245, 192)],
        ],
      ),
      _ => (
        const Offset(172, 62),
        const [
          [Offset(166, 90), Offset(147, 133)],
          [Offset(160, 105), Offset(208, 106)],
          [Offset(147, 133), Offset(193, 150), Offset(174, 193)],
          [Offset(147, 133), Offset(104, 157), Offset(124, 193)],
        ],
      ),
    };
    canvas.drawLine(const Offset(48, 208), const Offset(272, 208), accent);
    for (final points in lines) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final point in points.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, ink);
    }
    canvas.drawCircle(head, 16, Paint()..color = const Color(0xFF1B1B18));
  }

  @override
  bool shouldRepaint(_ExercisePainter oldDelegate) =>
      variant != oldDelegate.variant;
}
