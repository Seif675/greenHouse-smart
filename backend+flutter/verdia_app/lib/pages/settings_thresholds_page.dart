import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/config/api_config.dart';
import '../core/theme/verdia_theme.dart';
import '../models/greenhouse_models.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/esp32_state.dart';
import '../widgets/esp32_wifi_panel.dart';
import '../widgets/verdia_form_widgets.dart';
import 'login_page.dart';

class SettingsThresholdsPage extends StatefulWidget {
  final UserModel user;
  final Esp32State esp32;

  const SettingsThresholdsPage({
    super.key,
    required this.user,
    required this.esp32,
  });

  @override
  State<SettingsThresholdsPage> createState() => _SettingsThresholdsPageState();
}

class _SettingsThresholdsPageState extends State<SettingsThresholdsPage> {
  late final TextEditingController _serverController;

  @override
  void initState() {
    super.initState();
    _serverController = TextEditingController(text: ApiConfig.override ?? '');
  }

  @override
  void dispose() {
    _serverController.dispose();
    super.dispose();
  }

  Widget _sectionTitle(String text) => Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.6,
          color: VerdiaColors.emeraldLight,
        ),
      );

  Future<void> _addDevice() async {
    final nameCtrl = TextEditingController(text: 'Serre ${widget.esp32.devices.length + 1}');
    final locCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VerdiaColors.bg,
        title: const Text('Nouvelle serre (ESP32)', style: TextStyle(color: VerdiaColors.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VerdiaTextField(controller: nameCtrl, hint: 'Nom (ex : Serre A)', icon: Icons.memory_rounded),
            VerdiaTextField(controller: locCtrl, hint: 'Emplacement (optionnel)', icon: Icons.place_outlined),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Créer')),
        ],
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    try {
      final device = await widget.esp32.createDevice(nameCtrl.text, location: locCtrl.text);
      if (!mounted) return;
      await _showToken(device.name, device.id, device.apiToken ?? '');
    } catch (e) {
      if (mounted) showVerdiaToast(context, e.toString(), isError: true);
    }
  }

  Future<void> _showToken(String name, int id, String token) async {
    final snippet = '#define API_BASE "${ApiConfig.baseUrl}/api"\n'
        '#define DEVICE_TOKEN "$token"\n'
        '#define ID_APPAREIL $id';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VerdiaColors.bg,
        title: Text('Jeton de « $name »', style: const TextStyle(color: VerdiaColors.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Copiez ces lignes dans esp32_firmware/station/secrets.h. '
              'Le jeton n’est affiché qu’une seule fois.',
              style: TextStyle(fontSize: 12.5, color: VerdiaColors.textMuted),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
              ),
              child: SelectableText(
                snippet,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: VerdiaColors.emeraldLight),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: snippet));
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) showVerdiaToast(context, 'Configuration copiée');
            },
            child: const Text('Copier'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
        ],
      ),
    );
  }

  Future<void> _deviceMenu(Device d, String action) async {
    final esp = widget.esp32;
    try {
      switch (action) {
        case 'select':
          await esp.selectDevice(d.id);
        case 'token':
          final token = await esp.regenerateToken(d.id);
          if (mounted) await _showToken(d.name, d.id, token);
        case 'toggle':
          await esp.updateDevice(d.id, isActive: !d.isActive);
        case 'delete':
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: VerdiaColors.bg,
              title: const Text('Supprimer la serre ?', style: TextStyle(color: VerdiaColors.textPrimary)),
              content: Text(
                '« ${d.name} », ses mesures et ses commandes seront supprimées définitivement.',
                style: const TextStyle(color: VerdiaColors.textMuted),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Supprimer', style: TextStyle(color: VerdiaColors.red)),
                ),
              ],
            ),
          );
          if (ok == true) await esp.deleteDevice(d.id);
      }
    } catch (e) {
      if (mounted) showVerdiaToast(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.esp32,
      builder: (context, _) {
        final esp = widget.esp32;
        return ListView(
          padding: EdgeInsets.fromLTRB(18, MediaQuery.of(context).padding.top + 16, 18, 110),
          children: [
            const Text(
              'Réglages & Seuils',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: VerdiaColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Vos serres ESP32, les seuils d’alerte et le serveur',
              style: TextStyle(fontSize: 13, color: VerdiaColors.textMuted),
            ),
            const SizedBox(height: 18),

            Esp32WifiPanel(esp32: esp),
            const SizedBox(height: 16),

            // Mes serres
            VerdiaGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('MES SERRES (ESP32)'),
                  const SizedBox(height: 10),
                  if (esp.devices.isEmpty)
                    Text(
                      esp.devicesLoaded ? 'Aucune serre pour le moment.' : 'Chargement…',
                      style: const TextStyle(fontSize: 13, color: VerdiaColors.textMuted),
                    ),
                  ...esp.devices.map((d) {
                    final selected = esp.selectedDevice?.id == d.id;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: selected
                            ? VerdiaColors.emerald.withValues(alpha: 0.14)
                            : Colors.white.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: selected ? VerdiaColors.emerald : VerdiaColors.line),
                      ),
                      child: ListTile(
                        onTap: () => _deviceMenu(d, 'select'),
                        leading: Icon(
                          d.isOnline ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                          color: d.isOnline ? VerdiaColors.emeraldLight : VerdiaColors.textMuted,
                        ),
                        title: Text(
                          '${d.name}  #${d.id}',
                          style: const TextStyle(fontWeight: FontWeight.w700, color: VerdiaColors.textPrimary),
                        ),
                        subtitle: Text(
                          [
                            if (d.location != null && d.location!.isNotEmpty) d.location!,
                            if (!d.isActive) 'désactivée',
                            d.lastSeenAt == null ? 'jamais connectée' : 'vue ${formatAgo(d.lastSeenAt!)}',
                          ].join(' · '),
                          style: const TextStyle(fontSize: 12, color: VerdiaColors.textMuted),
                        ),
                        trailing: PopupMenuButton<String>(
                          icon: const Icon(Icons.more_vert_rounded, color: VerdiaColors.textMuted),
                          onSelected: (a) => _deviceMenu(d, a),
                          itemBuilder: (_) => [
                            const PopupMenuItem(value: 'select', child: Text('Afficher cette serre')),
                            const PopupMenuItem(value: 'token', child: Text('Nouveau jeton ESP32')),
                            PopupMenuItem(value: 'toggle', child: Text(d.isActive ? 'Désactiver' : 'Activer')),
                            const PopupMenuItem(value: 'delete', child: Text('Supprimer')),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 6),
                  VerdiaPrimaryButton(
                    label: 'Ajouter une serre',
                    icon: Icons.add_rounded,
                    onPressed: _addDevice,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Seuils
            VerdiaGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('SEUILS D’ALERTE ET DE RÉGULATION'),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Plage de température',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: VerdiaColors.textPrimary)),
                      Text(
                        '${esp.minTempThreshold.round()} °C – ${esp.maxTempThreshold.round()} °C',
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: VerdiaColors.emeraldLight),
                      ),
                    ],
                  ),
                  RangeSlider(
                    values: RangeValues(esp.minTempThreshold, esp.maxTempThreshold),
                    min: 10,
                    max: 40,
                    divisions: 30,
                    activeColor: VerdiaColors.emerald,
                    onChanged: (r) => esp.updateTempThresholds(r.start, r.end),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Humidité du sol cible',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: VerdiaColors.textPrimary)),
                      Text(
                        '${esp.minSoilThreshold.round()} % – ${esp.maxSoilThreshold.round()} %',
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF8CD3FF)),
                      ),
                    ],
                  ),
                  RangeSlider(
                    values: RangeValues(esp.minSoilThreshold, esp.maxSoilThreshold),
                    min: 20,
                    max: 95,
                    divisions: 15,
                    activeColor: const Color(0xFF4FB6FF),
                    onChanged: (r) => esp.updateSoilThresholds(r.start, r.end),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Serveur
            VerdiaGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('SERVEUR API'),
                  const SizedBox(height: 8),
                  Text(
                    'Adresse actuelle : ${ApiConfig.baseUrl}',
                    style: const TextStyle(fontSize: 12.5, color: VerdiaColors.textMuted),
                  ),
                  const SizedBox(height: 10),
                  VerdiaTextField(
                    controller: _serverController,
                    hint: 'Vide = ${ApiConfig.defaultBaseUrl}',
                    icon: Icons.dns_outlined,
                    keyboardType: TextInputType.url,
                  ),
                  VerdiaPrimaryButton(
                    label: 'Enregistrer l’adresse du serveur',
                    icon: Icons.check_rounded,
                    onPressed: () async {
                      await esp.setServerUrl(_serverController.text);
                      if (!context.mounted) return;
                      showVerdiaToast(context, 'Serveur : ${ApiConfig.baseUrl}');
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Compte
            VerdiaGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('MON COMPTE'),
                  const SizedBox(height: 12),
                  Text(widget.user.fullName,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: VerdiaColors.textPrimary)),
                  const SizedBox(height: 2),
                  Text(widget.user.email, style: const TextStyle(fontSize: 13, color: VerdiaColors.textMuted)),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: VerdiaColors.red,
                        side: BorderSide(color: VerdiaColors.red.withValues(alpha: 0.45)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () async {
                        await AuthService().logout();
                        if (!context.mounted) return;
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(builder: (_) => const LoginPage()),
                          (_) => false,
                        );
                      },
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: const Text('Se déconnecter', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
