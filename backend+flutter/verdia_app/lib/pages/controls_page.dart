import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';
import '../services/esp32_state.dart';
import '../widgets/esp32_widgets.dart';
import '../widgets/esp32_wifi_panel.dart';

class ControlsPage extends StatelessWidget {
  final Esp32State esp32;

  const ControlsPage({super.key, required this.esp32});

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
              'Contrôle des actionneurs',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: VerdiaColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Commandes envoyées au serveur, récupérées par ${esp32.deviceName} toutes les 10 s',
              style: const TextStyle(
                fontSize: 13,
                color: VerdiaColors.textMuted,
              ),
            ),
            if (esp32.pendingCommands.isNotEmpty || esp32.lastError != null) ...[
              const SizedBox(height: 8),
              Text(
                esp32.lastError ??
                    '${esp32.pendingCommands.length} commande(s) en attente de l’ESP32…',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: esp32.lastError != null ? AppColors.red : AppColors.amber,
                ),
              ),
            ],
            const SizedBox(height: 14),

            // Bannière de verrouillage si l'ESP32 n'est pas connecté en Wi-Fi
            if (!esp32.canControl) ...[
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.red.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: AppColors.red.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.wifi_off_rounded,
                      color: AppColors.red,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Aucune serre disponible',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.red,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Ajoutez ou activez une serre ESP32 dans Réglages.',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => showEsp32WifiSheet(context, esp32),
                      child: const Text(
                        'Vérifier',
                        style: TextStyle(
                          color: AppColors.emeraldLight,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              GestureDetector(
                onTap: () => showEsp32WifiSheet(context, esp32),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.emerald.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.emerald.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      LivePulseDot(
                        color: esp32.isConnected ? AppColors.emerald : AppColors.amber,
                        size: 6,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          esp32.connectionMessage,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.emeraldLight,
                          ),
                        ),
                      ),
                      const Text(
                        'Tester →',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            AbsorbPointer(
              absorbing: !esp32.canControl,
              child: Opacity(
                opacity: esp32.canControl ? 1.0 : 0.45,
                child: Column(
                  children: [
                    // 1. Vanne / Électrovanne d'irrigation
            _ActuatorPhotoCard(
              imagePath: 'assets/images/irrigation_system.jpg',
              badgeText: esp32.valveOpen ? 'VANNE OUVERTE' : 'VANNE FERMÉE',
              badgeColor: esp32.valveOpen
                  ? const Color(0xFF4FB6FF)
                  : VerdiaColors.textMuted,
              title: 'Vanne d’irrigation',
              subtitle:
                  'Humidité actuelle du sol : ${esp32.soilMoisture.toStringAsFixed(0)} %',
              trailing: Switch.adaptive(
                value: esp32.valveOpen,
                activeTrackColor: const Color(0xFF4FB6FF),
                onChanged: esp32.toggleValve,
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Durée du cycle d’arrosage',
                        style: TextStyle(
                          fontSize: 13,
                          color: VerdiaColors.textMuted,
                        ),
                      ),
                      Text(
                        '${esp32.irrigationMinutes} min',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF8CD3FF),
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: esp32.irrigationMinutes.toDouble(),
                    min: 5,
                    max: 30, // ENF4 : jamais plus de 30 minutes
                    divisions: 5,
                    activeColor: const Color(0xFF4FB6FF),
                    onChanged: (v) => esp32.setIrrigationMinutes(v.round()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 2. Ventilateur + Moteur ouvrants
            _ActuatorPhotoCard(
              imagePath: 'assets/images/ventilation_motor.jpg',
              badgeText: esp32.fanOn ? 'VENTILATEUR ACTIF' : 'À L’ARRÊT',
              badgeColor: esp32.fanOn
                  ? VerdiaColors.emerald
                  : VerdiaColors.textMuted,
              title: 'Ventilateur & Moteur',
              subtitle:
                  'Température intérieure : ${esp32.temperature.toStringAsFixed(1)} °C',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedFanWidget(
                    active: esp32.fanOn,
                    speedPercent: esp32.fanSpeedPercent,
                    size: 36,
                  ),
                  const SizedBox(width: 8),
                  Switch.adaptive(
                    value: esp32.fanOn,
                    activeTrackColor: VerdiaColors.emerald,
                    onChanged: esp32.toggleFan,
                  ),
                ],
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Vitesse du ventilateur',
                        style: TextStyle(
                          fontSize: 13,
                          color: VerdiaColors.textMuted,
                        ),
                      ),
                      Text(
                        esp32.fanOn
                            ? '${esp32.fanSpeedPercent} % · ${(esp32.fanSpeedPercent * 18).round()} tr/min'
                            : '0 tr/min',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: VerdiaColors.emeraldLight,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: esp32.fanSpeedPercent.toDouble(),
                    min: 0,
                    max: 100,
                    divisions: 20,
                    activeColor: VerdiaColors.emerald,
                    onChanged: (v) => esp32.setFanSpeed(v.round()),
                  ),
                  const Divider(color: VerdiaColors.line, height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Moteur des ouvrants (Toit)',
                        style: TextStyle(
                          fontSize: 13,
                          color: VerdiaColors.textMuted,
                        ),
                      ),
                      Text(
                        '${esp32.roofWindowPercent} % ouvert',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: VerdiaColors.emeraldLight,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: esp32.roofWindowPercent.toDouble(),
                    min: 0,
                    max: 100,
                    divisions: 10,
                    activeColor: VerdiaColors.emeraldLight,
                    onChanged: (v) => esp32.setRoofWindow(v.round()),
                  ),
                  Row(
                    children: [0, 50, 100].map((pct) {
                      final selected = esp32.roofWindowPercent == pct;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: pct == 100 ? 0 : 8),
                          child: GestureDetector(
                            onTap: () => esp32.setRoofWindow(pct),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: selected
                                    ? VerdiaColors.emerald.withValues(alpha: 0.22)
                                    : Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected
                                      ? VerdiaColors.emerald
                                      : VerdiaColors.line,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                pct == 0 ? 'Fermé' : '$pct %',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: selected
                                      ? VerdiaColors.emeraldLight
                                      : VerdiaColors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 3. Lampe de culture
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: VerdiaColors.cardBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: esp32.growLampOn
                      ? VerdiaColors.growLamp.withValues(alpha: 0.5)
                      : VerdiaColors.line,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: VerdiaColors.growLamp.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.light_mode_rounded,
                          color: esp32.growLampOn
                              ? VerdiaColors.growLamp
                              : VerdiaColors.textMuted,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Lampe de culture LED',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: VerdiaColors.textPrimary,
                              ),
                            ),
                            Text(
                              esp32.growLampOn
                                  ? 'Allumée · Intensité ${esp32.growLampPercent} %'
                                  : 'Éteinte',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: VerdiaColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch.adaptive(
                        value: esp32.growLampOn,
                        activeTrackColor: VerdiaColors.growLamp,
                        onChanged: esp32.toggleGrowLamp,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Slider(
                    value: esp32.growLampPercent.toDouble(),
                    min: 0,
                    max: 100,
                    divisions: 10,
                    activeColor: VerdiaColors.growLamp,
                    onChanged: (v) => esp32.setGrowLampIntensity(v.round()),
                  ),
                ],
              ),
            ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ActuatorPhotoCard extends StatelessWidget {
  final String imagePath;
  final String badgeText;
  final Color badgeColor;
  final String title;
  final String subtitle;
  final Widget trailing;
  final Widget body;

  const _ActuatorPhotoCard({
    required this.imagePath,
    required this.badgeText,
    required this.badgeColor,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: VerdiaColors.cardBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: VerdiaColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 135,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  imagePath,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      Container(color: const Color(0xFF0E2B1E)),
                ),
                Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x3306130F), Color(0xDD081812)],
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  top: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xB306130F),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: badgeColor.withValues(alpha: 0.6)),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: VerdiaColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: VerdiaColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    trailing,
                  ],
                ),
                const SizedBox(height: 12),
                body,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
