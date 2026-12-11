import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';
import '../models/user_model.dart';
import '../services/esp32_state.dart';
import 'diagnosis_page.dart';
import '../services/twin_launcher.dart';
import '../widgets/esp32_widgets.dart';
import '../widgets/esp32_wifi_panel.dart';
import '../widgets/verdia_form_widgets.dart';

class DashboardPage extends StatelessWidget {
  final UserModel user;
  final Esp32State esp32;
  final VoidCallback onOpenControls;

  const DashboardPage({
    super.key,
    required this.user,
    required this.esp32,
    required this.onOpenControls,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: esp32,
      builder: (context, _) {
        final tempAlert = esp32.hasMeasurements && esp32.temperature > esp32.maxTempThreshold;
        final soilLow = esp32.hasMeasurements && esp32.soilMoisture < esp32.minSoilThreshold;

        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: _HeroHeader(user: user, esp32: esp32),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 110),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (!esp32.hasDevice || !esp32.hasMeasurements) ...[
                    _SetupBanner(esp32: esp32),
                    const SizedBox(height: 16),
                  ],
                  // Auto-regulation banner
                  VerdiaGlassCard(
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: VerdiaColors.emerald.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.auto_mode_rounded,
                            color: VerdiaColors.emeraldLight,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Régulation automatique',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: VerdiaColors.textPrimary,
                                ),
                              ),
                              Text(
                                esp32.autoRegulation
                                    ? 'Arrosage et ventilation pilotés selon vos seuils'
                                    : 'Contrôle manuel actif sur tous les actionneurs',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: VerdiaColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: esp32.autoRegulation,
                          activeTrackColor: VerdiaColors.emerald,
                          onChanged: esp32.setAutoRegulation,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  const Text(
                    'MESURES EN DIRECT',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.8,
                      color: VerdiaColors.emeraldLight,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Primary gauges row
                  Row(
                    children: [
                      Expanded(
                        child: _GaugeSensorCard(
                          title: 'Température',
                          value: esp32.temperature.toStringAsFixed(1),
                          unit: '°C',
                          progress: (esp32.temperature - 10) / 30,
                          color: tempAlert
                              ? VerdiaColors.amber
                              : VerdiaColors.emerald,
                          status: tempAlert ? 'Élevée' : 'Optimal',
                          statusColor: tempAlert
                              ? VerdiaColors.amber
                              : VerdiaColors.emeraldLight,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _GaugeSensorCard(
                          title: 'Humidité sol',
                          value: esp32.soilMoisture.toStringAsFixed(0),
                          unit: '%',
                          progress: esp32.soilMoisture / 100,
                          color: soilLow
                              ? VerdiaColors.red
                              : const Color(0xFF4FB6FF),
                          status: soilLow ? 'Sec' : 'Hydraté',
                          statusColor: soilLow
                              ? VerdiaColors.red
                              : const Color(0xFF8CD3FF),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Secondary sensors row
                  Row(
                    children: [
                      Expanded(
                        child: _CompactSensorCard(
                          icon: Icons.water_drop_outlined,
                          iconColor: const Color(0xFF6DD5FA),
                          label: 'Humidité air',
                          value: '${esp32.airHumidity.toStringAsFixed(0)} %',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _CompactSensorCard(
                          icon: Icons.wb_sunny_outlined,
                          iconColor: VerdiaColors.amber,
                          label: 'Luminosité',
                          value: esp32.lightLux >= 1000
                              ? '${(esp32.lightLux / 1000).toStringAsFixed(1)} klux'
                              : '${esp32.lightLux} lux',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _DiagnosisEntry(esp32: esp32),
                  const SizedBox(height: 20),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'ÉTAT DES ACTIONNEURS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.8,
                          color: VerdiaColors.emeraldLight,
                        ),
                      ),
                      GestureDetector(
                        onTap: onOpenControls,
                        child: const Text(
                          'Tout piloter →',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: VerdiaColors.emeraldLight,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Quick actuators grid
                  Row(
                    children: [
                      Expanded(
                        child: _QuickActuatorTile(
                          title: 'Vanne eau',
                          subtitle: esp32.valveOpen ? 'Ouverte' : 'Fermée',
                          active: esp32.valveOpen,
                          activeColor: const Color(0xFF4FB6FF),
                          leading: Icon(
                            Icons.opacity_rounded,
                            color: esp32.valveOpen
                                ? const Color(0xFF4FB6FF)
                                : VerdiaColors.textMuted,
                            size: 26,
                          ),
                          onTap: () {
                            if (!esp32.canControl) {
                              showEsp32WifiSheet(context, esp32);
                              return;
                            }
                            esp32.toggleValve(!esp32.valveOpen);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _QuickActuatorTile(
                          title: 'Ventilateur',
                          subtitle: esp32.fanOn
                              ? '${esp32.fanSpeedPercent} %'
                              : 'Arrêté',
                          active: esp32.fanOn,
                          activeColor: VerdiaColors.emerald,
                          leading: AnimatedFanWidget(
                            active: esp32.fanOn,
                            speedPercent: esp32.fanSpeedPercent,
                            size: 28,
                          ),
                          onTap: () {
                            if (!esp32.canControl) {
                              showEsp32WifiSheet(context, esp32);
                              return;
                            }
                            esp32.toggleFan(!esp32.fanOn);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _QuickActuatorTile(
                          title: 'Moteur toit',
                          subtitle: esp32.roofWindowPercent == 0
                              ? 'Fermé'
                              : 'Ouvert ${esp32.roofWindowPercent} %',
                          active: esp32.roofWindowPercent > 0,
                          activeColor: VerdiaColors.emeraldLight,
                          leading: Icon(
                            Icons.vertical_align_top_rounded,
                            color: esp32.roofWindowPercent > 0
                                ? VerdiaColors.emeraldLight
                                : VerdiaColors.textMuted,
                            size: 26,
                          ),
                          onTap: () {
                            if (!esp32.canControl) {
                              showEsp32WifiSheet(context, esp32);
                              return;
                            }
                            onOpenControls();
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _QuickActuatorTile(
                          title: 'Lampe LED',
                          subtitle: esp32.growLampOn
                              ? 'Allumée ${esp32.growLampPercent} %'
                              : 'Éteinte',
                          active: esp32.growLampOn,
                          activeColor: VerdiaColors.growLamp,
                          leading: Icon(
                            Icons.light_mode_outlined,
                            color: esp32.growLampOn
                                ? VerdiaColors.growLamp
                                : VerdiaColors.textMuted,
                            size: 26,
                          ),
                          onTap: () {
                            if (!esp32.canControl) {
                              showEsp32WifiSheet(context, esp32);
                              return;
                            }
                            esp32.toggleGrowLamp(!esp32.growLampOn);
                          },
                        ),
                      ),
                    ],
                  ),
                ]),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _HeroHeader extends StatelessWidget {
  final UserModel user;
  final Esp32State esp32;

  const _HeroHeader({required this.user, required this.esp32});

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    return SizedBox(
      height: 270 + topPad,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(28),
            ),
            child: Image.asset(
              'assets/images/greenhouse_hero.jpg',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(color: const Color(0xFF0E2B1E)),
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x9906130F),
                  Color(0x6606130F),
                  Color(0xEE06130F),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, topPad + 14, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x9906130F),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: VerdiaColors.line),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LivePulseDot(
                            color: esp32.isConnected
                                ? VerdiaColors.emerald
                                : VerdiaColors.red,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            !esp32.hasDevice
                                ? 'Aucune serre'
                                : esp32.isConnected
                                    ? '${esp32.deviceName} · En ligne'
                                    : '${esp32.deviceName} · Hors ligne',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: VerdiaColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => showEsp32WifiSheet(context, esp32),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x9906130F),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: esp32.isConnected
                                ? VerdiaColors.line
                                : VerdiaColors.red.withValues(alpha: 0.65),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              esp32.isConnected
                                  ? Icons.wifi_rounded
                                  : Icons.wifi_off_rounded,
                              size: 14,
                              color: esp32.isConnected
                                  ? VerdiaColors.emeraldLight
                                  : VerdiaColors.red,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              esp32.isConnected
                                  ? (esp32.lastSeenAt != null
                                      ? formatAgo(esp32.lastSeenAt!)
                                      : 'En ligne')
                                  : 'État ESP32',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: esp32.isConnected
                                    ? VerdiaColors.textMuted
                                    : VerdiaColors.red,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bonjour, ${user.firstName.isNotEmpty ? user.firstName : user.fullName}',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        color: VerdiaColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Serre Principale · Données microcontrôleur en direct',
                      style: TextStyle(
                        fontSize: 13,
                        color: VerdiaColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Jumeau numérique 3D (page web /app/twin/)
                    GestureDetector(
                      onTap: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final ok = await openDigitalTwin(
                          deviceId: esp32.selectedDevice?.id,
                        );
                        if (!ok) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Impossible d’ouvrir le jumeau 3D.'),
                            ),
                          );
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: VerdiaColors.emerald,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.view_in_ar_rounded,
                              size: 18,
                              color: VerdiaColors.buttonText,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Jumeau numérique 3D',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: VerdiaColors.buttonText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GaugeSensorCard extends StatelessWidget {
  final String title;
  final String value;
  final String unit;
  final double progress;
  final Color color;
  final String status;
  final Color statusColor;

  const _GaugeSensorCard({
    required this.title,
    required this.value,
    required this.unit,
    required this.progress,
    required this.color,
    required this.status,
    required this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VerdiaColors.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: VerdiaColors.line),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: VerdiaColors.textMuted,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AnimatedGaugeRing(
            progress: progress,
            color: color,
            valueText: value,
            unitText: unit,
          ),
        ],
      ),
    );
  }
}

class _CompactSensorCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  const _CompactSensorCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: VerdiaColors.cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: VerdiaColors.line),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: VerdiaColors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: VerdiaColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActuatorTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool active;
  final Color activeColor;
  final Widget leading;
  final VoidCallback onTap;

  const _QuickActuatorTile({
    required this.title,
    required this.subtitle,
    required this.active,
    required this.activeColor,
    required this.leading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: active
              ? activeColor.withValues(alpha: 0.12)
              : VerdiaColors.cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: active
                ? activeColor.withValues(alpha: 0.55)
                : VerdiaColors.line,
          ),
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: VerdiaColors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: active ? activeColor : VerdiaColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// Bandeau affiché tant qu'aucune serre n'est configurée ou qu'aucune mesure n'est arrivée.
class _SetupBanner extends StatelessWidget {
  final Esp32State esp32;

  const _SetupBanner({required this.esp32});

  @override
  Widget build(BuildContext context) {
    final noDevice = !esp32.hasDevice;
    final title = esp32.lastError != null && !esp32.serverReachable
        ? 'Serveur injoignable'
        : noDevice
            ? 'Ajoutez votre première serre'
            : 'En attente des mesures de l’ESP32';
    final text = esp32.lastError != null && !esp32.serverReachable
        ? esp32.lastError!
        : noDevice
            ? 'Réglages > Mes serres > Ajouter : un jeton est généré pour le firmware ESP32.'
            : 'Flashez l’ESP32 avec le jeton de « ${esp32.deviceName} ». Les valeurs apparaîtront dès le premier envoi.';
    return VerdiaGlassCard(
      child: Row(
        children: [
          Icon(
            noDevice ? Icons.add_home_work_rounded : Icons.hourglass_top_rounded,
            color: VerdiaColors.amber,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700, color: VerdiaColors.textPrimary)),
                const SizedBox(height: 2),
                Text(text, style: const TextStyle(fontSize: 12, color: VerdiaColors.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


/// Accès à l'écran de diagnostic IA des feuilles (ESP32-CAM + modèle MobileNetV2).
class _DiagnosisEntry extends StatelessWidget {
  final Esp32State esp32;

  const _DiagnosisEntry({required this.esp32});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => DiagnosisPage(esp32: esp32)),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: VerdiaColors.cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: VerdiaColors.emerald.withValues(alpha: 0.45)),
        ),
        child: const Row(
          children: [
            Icon(Icons.document_scanner_outlined, color: VerdiaColors.emeraldLight, size: 30),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Diagnostic IA des feuilles',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: VerdiaColors.textPrimary)),
                  SizedBox(height: 2),
                  Text('Photo ESP32-CAM ou téléphone : maladie détectée et conseil',
                      style: TextStyle(fontSize: 12.5, color: VerdiaColors.textMuted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: VerdiaColors.emeraldLight),
          ],
        ),
      ),
    );
  }
}
