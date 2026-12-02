import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';

enum VerdiaSceneType {
  interior,
  irrigation,
  growLamp,
  ventilation,
  aerial,
}

class VerdiaSceneBackground extends StatefulWidget {
  final VerdiaSceneType type;
  final bool darkOverlay;

  const VerdiaSceneBackground({
    super.key,
    required this.type,
    this.darkOverlay = false,
  });

  @override
  State<VerdiaSceneBackground> createState() => _VerdiaSceneBackgroundState();
}

class _VerdiaSceneBackgroundState extends State<VerdiaSceneBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return CustomPaint(
              painter: _ScenePainter(
                type: widget.type,
                t: _controller.value,
              ),
              size: Size.infinite,
            );
          },
        ),
        if (widget.darkOverlay)
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.0, 0.4, 1.0],
                colors: [
                  Color(0x8C06130F),
                  Color(0xB806130F),
                  Color(0xE606130F),
                ],
              ),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 0.9,
                stops: const [0.5, 1.0],
                colors: [
                  Colors.transparent,
                  const Color(0xFF001A0E).withValues(alpha: 0.55),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ScenePainter extends CustomPainter {
  final VerdiaSceneType type;
  final double t;

  _ScenePainter({required this.type, required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    switch (type) {
      case VerdiaSceneType.interior:
        _paintInterior(canvas, size);
      case VerdiaSceneType.irrigation:
        _paintIrrigation(canvas, size);
      case VerdiaSceneType.growLamp:
        _paintGrowLamp(canvas, size);
      case VerdiaSceneType.ventilation:
        _paintVentilation(canvas, size);
      case VerdiaSceneType.aerial:
        _paintAerial(canvas, size);
    }
  }

  void _paintInterior(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: [0.0, 0.4, 1.0],
        colors: [Color(0xFFF8FFF4), Color(0xFFD3ECD6), Color(0xFF7FB27F)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), skyPaint);

    // Roof perspective beams
    final roofPaint = Paint()
      ..color = const Color(0xFFE9F6EC).withValues(alpha: 0.9)
      ..strokeWidth = 2;
    final vx = w * 0.5;
    final vy = h * 0.35;
    for (final xRatio in [-0.1, 0.15, 0.35, 0.5, 0.65, 0.85, 1.1]) {
      canvas.drawLine(Offset(w * xRatio, 0), Offset(vx, vy), roofPaint);
    }

    // Soil aisle
    final floorPath = Path()
      ..moveTo(w * 0.43, vy)
      ..lineTo(w * 0.57, vy)
      ..lineTo(w * 1.05, h)
      ..lineTo(-w * 0.05, h)
      ..close();
    final floorPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF8A7A62), Color(0xFF3A2F24)],
      ).createShader(Rect.fromLTWH(0, vy, w, h - vy));
    canvas.drawPath(floorPath, floorPaint);

    // Plant rows
    final depths = [0.06, 0.16, 0.28, 0.42, 0.58, 0.76, 0.94];
    final cols = [-1.85, -1.0, 1.0, 1.85];
    for (var i = 0; i < depths.length; i++) {
      final d = depths[i];
      final s = 0.14 + d * 0.9;
      final y = vy + math.pow(d, 1.45) * (h - vy);
      final r = s * (w * 0.075);
      final c = s * (w * 0.28);
      for (var j = 0; j < cols.length; j++) {
        final x = vx + cols[j] * c;
        final sway = math.sin(t * math.pi * 4 + i * 0.7 + j * 1.1) * 0.04;
        _drawPlantCluster(canvas, Offset(x, y), r, sway);
      }
    }

    // Light beams
    _drawBeam(canvas, size, 0.30, 0.42, 0.75, 0.42, 0.22);
    _drawBeam(canvas, size, 0.58, 0.66, 0.98, 0.82, 0.16);
    _paintDust(canvas, size, Colors.white, 26);
  }

  void _drawPlantCluster(Canvas canvas, Offset pos, double r, double sway) {
    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 2), width: r * 2.2, height: r * 0.55),
      Paint()..color = Colors.black.withValues(alpha: 0.25),
    );
    canvas.rotate(sway);
    final leafPaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(0, 0.4),
        radius: 0.9,
        colors: [Color(0xFFB8EE86), Color(0xFF4FAE4F), Color(0xFF1F6B35)],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: r));
    for (final deg in [-58.0, -28.0, 0.0, 28.0, 58.0]) {
      final rad = deg * math.pi / 180;
      canvas.save();
      canvas.translate(math.sin(rad) * r * 0.5, -math.cos(rad) * r * 0.45 - r * 0.2);
      canvas.rotate(rad);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: r * 0.58, height: r * 1.35),
        leafPaint,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  void _paintIrrigation(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF2A6A3C), Color(0xFF0A2415)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), bg);

    // Bokeh circles
    final rng = math.Random(42);
    for (var i = 0; i < 14; i++) {
      final bx = rng.nextDouble() * w + math.sin(t * math.pi * 2 + i) * 10;
      final by = rng.nextDouble() * h * 0.68 + math.cos(t * math.pi * 2 + i) * 8;
      final br = 10.0 + rng.nextDouble() * 20.0;
      canvas.drawCircle(
        Offset(bx, by),
        br,
        Paint()
          ..color = const Color(0xFFB9F08A).withValues(alpha: 0.14 + rng.nextDouble() * 0.16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }

    _drawBeam(canvas, size, 0.62, 0.80, 0.48, 0.22, 0.18);

    // Nozzle
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * 0.5, 4), width: 100, height: 14),
        const Radius.circular(5),
      ),
      Paint()..color = const Color(0xFF161616),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * 0.5, 14), width: 16, height: 12),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFF2B2B2B),
    );

    // Central leaf
    final leafY = h * 0.76 + math.sin(t * math.pi * 6) * 2.5;
    final leafPath = Path()
      ..moveTo(w * 0.18, leafY)
      ..cubicTo(w * 0.32, leafY - 52, w * 0.68, leafY - 52, w * 0.82, leafY)
      ..cubicTo(w * 0.68, leafY + 52, w * 0.32, leafY + 52, w * 0.18, leafY)
      ..close();
    canvas.drawPath(
      leafPath,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFFB8EE86), Color(0xFF4FAE4F), Color(0xFF1F6B35)],
        ).createShader(Rect.fromCenter(center: Offset(w * 0.5, leafY), width: w * 0.64, height: 100)),
    );
    canvas.drawLine(
      Offset(w * 0.2, leafY),
      Offset(w * 0.8, leafY),
      Paint()
        ..color = const Color(0x80DCFFC8)
        ..strokeWidth = 1.4,
    );

    // Falling drops & ripples
    for (final offset in [0.0, 0.5]) {
      final p = (t * 6 + offset) % 1.0;
      final dropY = 22 + p * (leafY - 26);
      canvas.drawCircle(
        Offset(w * 0.5, dropY),
        4.0,
        Paint()..color = const Color(0xFF9AD8FF),
      );
      if (p > 0.85) {
        final rp = (p - 0.85) / 0.15;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(w * 0.5, leafY - 6),
            width: 96 * rp,
            height: 18 * rp,
          ),
          Paint()
            ..color = Colors.white.withValues(alpha: (1 - rp) * 0.85)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }
    }

    _paintDust(canvas, size, Colors.white, 20);
  }

  void _paintGrowLamp(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFF0A0820));

    final roofPaint = Paint()
      ..color = const Color(0xFF2A2A55)
      ..strokeWidth = 2;
    final vx = w * 0.5;
    final vy = h * 0.35;
    for (final xRatio in [-0.1, 0.15, 0.35, 0.5, 0.65, 0.85, 1.1]) {
      canvas.drawLine(Offset(w * xRatio, 0), Offset(vx, vy), roofPaint);
    }

    // Cones
    final glowPulse = 0.7 + math.sin(t * math.pi * 4) * 0.25;
    void drawCone(double x1, double x2, double bx1, double bx2, double topY) {
      final path = Path()
        ..moveTo(w * x1, topY)
        ..lineTo(w * x2, topY)
        ..lineTo(w * bx2, h)
        ..lineTo(w * bx1, h)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFFFF7AE0).withValues(alpha: 0.55 * glowPulse),
              const Color(0xFFD04BFF).withValues(alpha: 0.18 * glowPulse),
              const Color(0xFF9A3CFF).withValues(alpha: 0.03),
            ],
          ).createShader(Rect.fromLTWH(0, topY, w, h - topY)),
      );
    }

    drawCone(0.08, 0.35, -0.1, 0.55, 28);
    drawCone(0.65, 0.92, 0.45, 1.1, 28);
    drawCone(0.41, 0.59, 0.32, 0.68, 70);

    // Lamp bars
    final barPaint = Paint()..color = const Color(0xFFFFE6FB);
    final barGlow = Paint()
      ..color = const Color(0xFFFF6BD6).withValues(alpha: 0.55)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    for (final rect in [
      Rect.fromLTWH(w * 0.08, 18, w * 0.27, 9),
      Rect.fromLTWH(w * 0.65, 18, w * 0.27, 9),
      Rect.fromLTWH(w * 0.41, 64, w * 0.18, 6),
    ]) {
      canvas.drawRRect(RRect.fromRectAndRadius(rect.inflate(4), const Radius.circular(8)), barGlow);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(5)), barPaint);
    }

    _paintDust(canvas, size, const Color(0xFFFFD0F4), 24);
  }

  void _paintVentilation(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF2A6A3C), Color(0xFF0A2415)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), bg);

    final center = Offset(w * 0.5, h * 0.5);
    final radius = math.min(w, h) * 0.33;

    // Housing
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: radius * 2.65, height: radius * 2.5),
        const Radius.circular(22),
      ),
      Paint()..color = const Color(0xFF0D2A1C),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFF0A2016)
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFF9FB2A9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );

    // Expanding air rings
    for (var i = 0; i < 3; i++) {
      final p = (t * 4 + i / 3) % 1.0;
      canvas.drawCircle(
        center,
        radius * (1.0 + p * 0.45),
        Paint()
          ..color = Colors.white.withValues(alpha: (1 - p) * 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    // Spinning blades
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(t * math.pi * 24);
    final bladePaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFF1F5F7), Color(0xFF7D8A91)],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: radius));
    for (var i = 0; i < 5; i++) {
      canvas.save();
      canvas.rotate(i * (2 * math.pi / 5));
      final blade = Path()
        ..moveTo(0, 0)
        ..cubicTo(-radius * 0.12, -radius * 0.4, radius * 0.14, -radius * 0.86, radius * 0.58, -radius * 0.9)
        ..cubicTo(radius * 0.58, -radius * 0.5, radius * 0.38, -radius * 0.1, 0, 0)
        ..close();
      canvas.drawPath(blade, bladePaint);
      canvas.restore();
    }
    canvas.restore();

    // Grille & center hub
    final grillePaint = Paint()
      ..color = const Color(0x59DCEBE4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    for (final r in [radius * 0.92, radius * 0.66, radius * 0.4]) {
      canvas.drawCircle(center, r, grillePaint);
    }
    canvas.drawCircle(center, radius * 0.16, Paint()..color = const Color(0xFF27362F));
    canvas.drawCircle(
      center,
      radius * 0.16,
      Paint()
        ..color = const Color(0xFFB5C4CC)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.drawCircle(center, radius * 0.06, Paint()..color = const Color(0xFFDCEBE4));
  }

  void _paintAerial(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final palette = [
      const Color(0xFF7FB069),
      const Color(0xFF9CC77A),
      const Color(0xFFC9B37A),
      const Color(0xFF5F9A5A),
      const Color(0xFFA8C98A),
      const Color(0xFF8CB86E),
    ];
    final rng = math.Random(12);
    const cols = 8;
    const rows = 6;
    final cw = w / cols;
    final ch = h / rows;
    for (var x = 0; x < cols; x++) {
      for (var y = 0; y < rows; y++) {
        final rect = Rect.fromLTWH(x * cw, y * ch, cw + 1, ch + 1);
        canvas.drawRect(rect, Paint()..color = palette[rng.nextInt(palette.length)]);
        canvas.drawRect(
          rect,
          Paint()
            ..color = Colors.black.withValues(alpha: 0.08)
            ..style = PaintingStyle.stroke,
        );
      }
    }

    // Roads
    final roadPaint = Paint()
      ..color = const Color(0xFFE8DCC0).withValues(alpha: 0.85)
      ..strokeWidth = 7
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
      Path()
        ..moveTo(0, h * 0.42)
        ..quadraticBezierTo(w * 0.5, h * 0.35, w, h * 0.45),
      roadPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.51, 0)
        ..quadraticBezierTo(w * 0.48, h * 0.5, w * 0.54, h),
      roadPaint,
    );

    // 4 Greenhouses + pulsing pins
    final ghRects = [
      Rect.fromLTWH(w * 0.10, h * 0.13, w * 0.37, h * 0.18),
      Rect.fromLTWH(w * 0.54, h * 0.17, w * 0.37, h * 0.18),
      Rect.fromLTWH(w * 0.14, h * 0.50, w * 0.37, h * 0.19),
      Rect.fromLTWH(w * 0.59, h * 0.56, w * 0.32, h * 0.19),
    ];
    for (var i = 0; i < ghRects.length; i++) {
      final r = ghRects[i];
      canvas.drawRRect(
        RRect.fromRectAndRadius(r.shift(const Offset(4, 6)), const Radius.circular(6)),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(6)),
        Paint()..color = const Color(0xFF3F8F55),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(6)),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );

      final pinCenter = r.center;
      final pulse = (t * 4 + i * 0.25) % 1.0;
      canvas.drawCircle(
        pinCenter,
        5 + pulse * 14,
        Paint()
          ..color = Colors.white.withValues(alpha: (1 - pulse) * 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      canvas.drawCircle(pinCenter, 5.5, Paint()..color = VerdiaColors.emerald);
      canvas.drawCircle(
        pinCenter,
        5.5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  void _drawBeam(
    Canvas canvas,
    Size size,
    double tx1,
    double tx2,
    double bx2,
    double bx1,
    double opacity,
  ) {
    final w = size.width;
    final h = size.height;
    final shift = math.sin(t * math.pi * 2) * 10;
    final path = Path()
      ..moveTo(w * tx1 + shift, 0)
      ..lineTo(w * tx2 + shift, 0)
      ..lineTo(w * bx2 + shift, h)
      ..lineTo(w * bx1 + shift, h)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: opacity), Colors.transparent],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
  }

  void _paintDust(Canvas canvas, Size size, Color color, int count) {
    final rng = math.Random(7);
    for (var i = 0; i < count; i++) {
      final p = (t * 1.5 + rng.nextDouble()) % 1.0;
      final x = rng.nextDouble() * size.width + math.sin(p * math.pi * 2 + i) * 14;
      final y = (rng.nextDouble() * size.height - p * 40) % size.height;
      final alpha = math.sin(p * math.pi) * 0.75;
      canvas.drawCircle(
        Offset(x, y),
        0.8 + rng.nextDouble() * 1.2,
        Paint()..color = color.withValues(alpha: alpha.clamp(0.0, 1.0)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ScenePainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.type != type;
}

class FloatingSensorTag extends StatelessWidget {
  final String label;
  final String value;
  final Color dotColor;
  final bool valueFirst;

  const FloatingSensorTag({
    super.key,
    required this.label,
    required this.value,
    this.dotColor = VerdiaColors.emerald,
    this.valueFirst = false,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0x8006130F),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: VerdiaColors.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: dotColor.withValues(alpha: 0.7),
                      blurRadius: 6,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    valueFirst ? value : label,
                    style: TextStyle(
                      fontSize: valueFirst ? 12 : 11,
                      fontWeight: valueFirst ? FontWeight.w600 : FontWeight.w400,
                      color: valueFirst ? VerdiaColors.textPrimary : VerdiaColors.textMuted,
                    ),
                  ),
                  Text(
                    valueFirst ? label : value,
                    style: TextStyle(
                      fontSize: valueFirst ? 11 : 12,
                      fontWeight: valueFirst ? FontWeight.w400 : FontWeight.w600,
                      color: valueFirst ? VerdiaColors.textMuted : VerdiaColors.textPrimary,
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
