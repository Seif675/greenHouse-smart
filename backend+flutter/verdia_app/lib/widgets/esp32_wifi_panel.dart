import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';
import '../services/esp32_state.dart';
import 'esp32_widgets.dart';
import 'verdia_form_widgets.dart';

/// Panneau d'état de la chaîne : serveur (API Symfony) et ESP32 de la serre sélectionnée.
/// L'état « en ligne » est déduit de lastSeenAt (chapitre 18) : l'ESP32 a contacté
/// l'API (mesures ou commandes) dans les 3 dernières minutes.
class Esp32WifiPanel extends StatelessWidget {
  final Esp32State esp32;

  const Esp32WifiPanel({super.key, required this.esp32});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: esp32,
      builder: (context, _) {
        final connected = esp32.isConnected;
        final statusColor = connected ? AppColors.emerald : AppColors.red;
        final device = esp32.selectedDevice;

        return VerdiaGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      connected ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                      color: statusColor,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            LivePulseDot(color: statusColor, size: 7),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                device == null
                                    ? 'Aucune serre'
                                    : connected
                                        ? '${device.name} en ligne'
                                        : '${device.name} hors ligne',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: connected ? AppColors.emeraldLight : AppColors.red,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          esp32.connectionMessage,
                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.line),
                ),
                child: Column(
                  children: [
                    _WifiInfoRow(
                      label: 'Serveur API',
                      value: esp32.serverReachable
                          ? '${esp32.esp32Ip} (${esp32.lastLatencyMs} ms)'
                          : '${esp32.esp32Ip} · injoignable',
                      valueColor: esp32.serverReachable ? null : AppColors.red,
                    ),
                    const Divider(color: AppColors.line, height: 16),
                    _WifiInfoRow(
                      label: 'Dernier contact ESP32',
                      value: esp32.lastSeenAt == null ? 'Jamais' : formatAgo(esp32.lastSeenAt!),
                    ),
                    const Divider(color: AppColors.line, height: 16),
                    _WifiInfoRow(
                      label: 'Dernière mesure',
                      value: esp32.lastMeasurementAt == null
                          ? 'Aucune'
                          : formatAgo(esp32.lastMeasurementAt!),
                    ),
                    const Divider(color: AppColors.line, height: 16),
                    _WifiInfoRow(
                      label: 'Commandes',
                      value: !esp32.canControl
                          ? 'Indisponibles'
                          : connected
                              ? 'Exécutées sous ~10 s'
                              : 'Mises en attente (10 min max)',
                      valueColor: esp32.canControl ? AppColors.emeraldLight : AppColors.red,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              VerdiaPrimaryButton(
                label: esp32.isCheckingConnection ? 'Vérification…' : 'Actualiser maintenant',
                icon: Icons.refresh_rounded,
                loading: esp32.isCheckingConnection,
                onPressed: () async {
                  final ok = await esp32.checkConnection();
                  if (!context.mounted) return;
                  showVerdiaToast(
                    context,
                    esp32.lastError ??
                        (ok ? 'ESP32 en ligne, données à jour.' : 'Données à jour, ESP32 hors ligne.'),
                    isError: esp32.lastError != null || !ok,
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _WifiInfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _WifiInfoRow({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

void showEsp32WifiSheet(BuildContext context, Esp32State esp32) {
  showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.bg,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(18, 14, 18, 24 + MediaQuery.of(ctx).padding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 4,
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          Esp32WifiPanel(esp32: esp32),
        ],
      ),
    ),
  );
}
