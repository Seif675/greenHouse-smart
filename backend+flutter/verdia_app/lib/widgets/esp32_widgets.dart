import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';

class LivePulseDot extends StatefulWidget {
  final Color color;
  final double size;

  const LivePulseDot({
    super.key,
    this.color = VerdiaColors.emerald,
    this.size = 8,
  });

  @override
  State<LivePulseDot> createState() => _LivePulseDotState();
}

class _LivePulseDotState extends State<LivePulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size * 2.4,
      height: widget.size * 2.4,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final v = _controller.value;
              return Container(
                width: widget.size * (1 + v * 1.4),
                height: widget.size * (1 + v * 1.4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.color.withValues(alpha: (1 - v) * 0.75),
                    width: 1.5,
                  ),
                ),
              );
            },
          ),
          Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}

/// Ventilateur animé dont la vitesse dépend du pourcentage (0-100 %).
class AnimatedFanWidget extends StatefulWidget {
  final bool active;
  final int speedPercent;
  final double size;

  const AnimatedFanWidget({
    super.key,
    required this.active,
    required this.speedPercent,
    this.size = 56,
  });

  @override
  State<AnimatedFanWidget> createState() => _AnimatedFanWidgetState();
}

class _AnimatedFanWidgetState extends State<AnimatedFanWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _durationForSpeed(),
    );
    if (widget.active && widget.speedPercent > 0) {
      _controller.repeat();
    }
  }

  Duration _durationForSpeed() {
    final p = widget.speedPercent.clamp(10, 100);
    final ms = (1800 - (p * 14)).clamp(320, 1800);
    return Duration(milliseconds: ms);
  }

  @override
  void didUpdateWidget(covariant AnimatedFanWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.speedPercent != widget.speedPercent ||
        oldWidget.active != widget.active) {
      _controller.duration = _durationForSpeed();
      if (widget.active && widget.speedPercent > 0) {
        if (!_controller.isAnimating) {
          _controller.repeat();
        } else {
          _controller.repeat();
        }
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Transform.rotate(
            angle: _controller.value * math.pi * 2,
            child: CustomPaint(
              painter: _FanBladesPainter(
                color: widget.active
                    ? VerdiaColors.emeraldLight
                    : VerdiaColors.textMuted.withValues(alpha: 0.45),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FanBladesPainter extends CustomPainter {
  final Color color;

  _FanBladesPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.44;

    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = color.withValues(alpha: 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    final bladePaint = Paint()..color = color;
    for (var i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(i * math.pi / 2);
      final path = Path()
        ..moveTo(0, 0)
        ..cubicTo(-r * 0.18, -r * 0.45, r * 0.25, -r * 0.9, r * 0.55, -r * 0.85)
        ..cubicTo(r * 0.52, -r * 0.4, r * 0.3, -r * 0.1, 0, 0)
        ..close();
      canvas.drawPath(path, bladePaint);
      canvas.restore();
    }

    canvas.drawCircle(center, r * 0.18, Paint()..color = VerdiaColors.bg);
    canvas.drawCircle(
      center,
      r * 0.18,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _FanBladesPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Jauge circulaire animée pour Température / Humidité.
class AnimatedGaugeRing extends StatelessWidget {
  final double progress;
  final Color color;
  final String valueText;
  final String unitText;
  final double size;

  const AnimatedGaugeRing({
    super.key,
    required this.progress,
    required this.color,
    required this.valueText,
    required this.unitText,
    this.size = 86,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: progress.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        builder: (context, val, _) {
          return CustomPaint(
            painter: _GaugePainter(progress: val, color: color),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    valueText,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: VerdiaColors.textPrimary,
                    ),
                  ),
                  Text(
                    unitText,
                    style: const TextStyle(
                      fontSize: 11,
                      color: VerdiaColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double progress;
  final Color color;

  _GaugePainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 10) / 2;
    const startAngle = math.pi * 0.75;
    const sweepMax = math.pi * 1.5;

    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.1)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 7;

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 7;

    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(rect, startAngle, sweepMax, false, trackPaint);
    canvas.drawArc(rect, startAngle, sweepMax * progress, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

/// Graphique de courbes 24h (Température & Humidité du sol).
class SensorHistoryChart extends StatelessWidget {
  final List<double> values;
  final Color lineColor;
  final double minY;
  final double maxY;

  const SensorHistoryChart({
    super.key,
    required this.values,
    required this.lineColor,
    required this.minY,
    required this.maxY,
  });

  @override
  Widget build(BuildContext context) {
    if (values.length < 2) {
      return const SizedBox(
        height: 130,
        width: double.infinity,
        child: Center(
          child: Text(
            'Pas encore assez de mesures reçues de l’ESP32',
            style: TextStyle(fontSize: 12.5, color: Colors.white54),
          ),
        ),
      );
    }
    return SizedBox(
      height: 130,
      width: double.infinity,
      child: CustomPaint(
        painter: _HistoryChartPainter(
          values: values,
          lineColor: lineColor,
          minY: minY,
          maxY: maxY,
        ),
      ),
    );
  }
}

class _HistoryChartPainter extends CustomPainter {
  final List<double> values;
  final Color lineColor;
  final double minY;
  final double maxY;

  _HistoryChartPainter({
    required this.values,
    required this.lineColor,
    required this.minY,
    required this.maxY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;

    // Grid lines
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..strokeWidth = 1;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * (i / 4);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final points = <Offset>[];
    final range = (maxY - minY).abs().clamp(1.0, 200.0);
    for (var i = 0; i < values.length; i++) {
      final x = (i / (values.length - 1)) * size.width;
      final norm = ((values[i] - minY) / range).clamp(0.0, 1.0);
      final y = size.height - (norm * (size.height - 16)) - 8;
      points.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.35),
            lineColor.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    // Highlight last point
    final last = points.last;
    canvas.drawCircle(
      last,
      5,
      Paint()..color = lineColor,
    );
    canvas.drawCircle(
      last,
      5,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _HistoryChartPainter oldDelegate) => true;
}
