import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';
import '../services/esp32_state.dart';
import '../widgets/esp32_widgets.dart';
import '../widgets/verdia_form_widgets.dart';

class HistoryAlertsPage extends StatelessWidget {
  final Esp32State esp32;

  const HistoryAlertsPage({super.key, required this.esp32});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: esp32,
      builder: (context, _) {
        return ListView(
          padding: EdgeInsets.fromLTRB(
            18,
            MediaQuery.of(context).padding.top + 16,
            18,
            110,
          ),
          children: [
            const Text(
              'Historique & Alertes',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: VerdiaColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Évolution des capteurs ESP32 et journal des actions',
              style: TextStyle(fontSize: 13, color: VerdiaColors.textMuted),
            ),
            const SizedBox(height: 18),

            // Temperature history chart
            VerdiaGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Température (°C)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: VerdiaColors.textPrimary,
                        ),
                      ),
                      Text(
                        '${esp32.temperature.toStringAsFixed(1)} °C',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: VerdiaColors.emeraldLight,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SensorHistoryChart(
                    values: esp32.tempHistory,
                    lineColor: VerdiaColors.emerald,
                    minY: 14,
                    maxY: 36,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Soil humidity history chart
            VerdiaGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Humidité du sol (%)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: VerdiaColors.textPrimary,
                        ),
                      ),
                      Text(
                        '${esp32.soilMoisture.toStringAsFixed(0)} %',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF8CD3FF),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SensorHistoryChart(
                    values: esp32.soilHistory,
                    lineColor: const Color(0xFF4FB6FF),
                    minY: 20,
                    maxY: 95,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),

            const Text(
              'JOURNAL ESP32',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.8,
                color: VerdiaColors.emeraldLight,
              ),
            ),
            const SizedBox(height: 10),

            ...esp32.events.map((ev) {
              final (icon, color) = switch (ev.type) {
                Esp32EventType.water => (
                    Icons.opacity_rounded,
                    const Color(0xFF4FB6FF)
                  ),
                Esp32EventType.motor => (
                    Icons.cyclone_rounded,
                    VerdiaColors.emeraldLight
                  ),
                Esp32EventType.alert => (
                    Icons.warning_amber_rounded,
                    VerdiaColors.amber
                  ),
                Esp32EventType.system => (
                    Icons.memory_rounded,
                    VerdiaColors.emerald
                  ),
              };
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: VerdiaColors.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: VerdiaColors.line),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(icon, color: color, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ev.title,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: VerdiaColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            ev.subtitle,
                            style: const TextStyle(
                              fontSize: 12,
                              color: VerdiaColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      ev.timeLabel,
                      style: const TextStyle(
                        fontSize: 11,
                        color: VerdiaColors.textMuted,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        );
      },
    );
  }
}
