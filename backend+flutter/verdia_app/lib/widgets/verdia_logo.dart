import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';

/// Logo vert « الجنينة ELJNINAA » avec feuille d'olivier / serre.
class VerdiaLogo extends StatelessWidget {
  final double size;
  final bool showText;

  const VerdiaLogo({
    super.key,
    this.size = 32,
    this.showText = true,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * 0.3),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.emerald, Color(0xFF0F6B45)],
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.emerald.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: CustomPaint(
            painter: _LeafMarkPainter(),
          ),
        ),
        if (showText) ...[
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'ELJNINAA',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2.0,
                  color: AppColors.textPrimary,
                  shadows: [
                    Shadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
              const Text(
                'الجنينة',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.6,
                  color: AppColors.emeraldLight,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _LeafMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final leaf = Path()
      ..moveTo(4 * s, 20 * s)
      ..cubicTo(4 * s, 10 * s, 10 * s, 4 * s, 20 * s, 4 * s)
      ..cubicTo(20 * s, 14 * s, 14 * s, 20 * s, 4 * s, 20 * s);
    canvas.drawPath(leaf, stroke);

    final stem = Path()
      ..moveTo(4 * s, 20 * s)
      ..lineTo(9 * s, 15 * s)
      ..lineTo(11 * s, 17 * s)
      ..lineTo(15 * s, 12 * s);
    canvas.drawPath(stem, stroke);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
