import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/theme/verdia_theme.dart';
import '../services/api_client.dart';
import '../services/esp32_state.dart';
import '../widgets/verdia_form_widgets.dart';

/// Résultat du modèle IA pour une photo de feuille (GET/POST /api/devices/{id}/diagnoses).
class PlantDiagnosis {
  final int id;
  final String plant;
  final String? disease;
  final bool healthy;
  final double confidence;
  final String advice;
  final String source;
  final DateTime createdAt;
  final String imageUrl;
  final List<Map<String, dynamic>> top;

  const PlantDiagnosis({
    required this.id,
    required this.plant,
    required this.disease,
    required this.healthy,
    required this.confidence,
    required this.advice,
    required this.source,
    required this.createdAt,
    required this.imageUrl,
    required this.top,
  });

  factory PlantDiagnosis.fromJson(Map<String, dynamic> j) => PlantDiagnosis(
        id: (j['id'] as num).toInt(),
        plant: j['plant']?.toString() ?? '?',
        disease: j['disease']?.toString(),
        healthy: j['healthy'] == true,
        confidence: (j['confidence'] as num?)?.toDouble() ?? 0,
        advice: j['advice']?.toString() ?? '',
        source: j['source']?.toString() ?? 'esp32cam',
        createdAt: DateTime.tryParse(j['createdAt']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
        imageUrl: j['imageUrl']?.toString() ?? '',
        top: (j['top'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
      );

  String get title => healthy ? '$plant : feuille saine' : '$plant : ${disease ?? 'maladie'}';
}

class DiagnosisPage extends StatefulWidget {
  final Esp32State esp32;

  const DiagnosisPage({super.key, required this.esp32});

  @override
  State<DiagnosisPage> createState() => _DiagnosisPageState();
}

class _DiagnosisPageState extends State<DiagnosisPage> {
  final _api = ApiClient.instance;
  final _imageCache = <int, Future<Uint8List>>{};

  List<PlantDiagnosis> _items = [];
  List<String> _tips = [];
  bool _loading = true;
  bool _analyzing = false;
  String? _status;
  Timer? _waitTimer;

  int? get _deviceId => widget.esp32.selectedDevice?.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _waitTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final id = _deviceId;
    if (id == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final data = await _api.get('/api/devices/$id/diagnoses', query: {'limit': '20'});
      if (!mounted) return;
      final items = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => PlantDiagnosis.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final ctx = data['context'];
      setState(() {
        _items = items;
        _tips = ctx is Map ? List<String>.from(ctx['tips'] as List? ?? const []) : [];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showVerdiaToast(context, e.message, isError: true);
    }
  }

  Future<Uint8List> _image(PlantDiagnosis d) =>
      _imageCache.putIfAbsent(d.id, () => _api.getBytes(d.imageUrl));

  /// Photo prise par le téléphone ou choisie dans la galerie, envoyée au modèle IA.
  Future<void> _uploadFrom(ImageSource source) async {
    final id = _deviceId;
    if (id == null) return;
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: source, maxWidth: 1024, imageQuality: 85);
    } catch (_) {
      if (mounted) showVerdiaToast(context, 'Impossible d’ouvrir la caméra ou la galerie.', isError: true);
      return;
    }
    if (file == null) return;

    setState(() {
      _analyzing = true;
      _status = 'Analyse de la photo par l’IA…';
    });
    try {
      final bytes = await file.readAsBytes();
      final isPng = file.name.toLowerCase().endsWith('.png');
      final data = await _api.postBytes('/api/devices/$id/diagnoses', bytes,
          contentType: isPng ? 'image/png' : 'image/jpeg');
      final d = PlantDiagnosis.fromJson(Map<String, dynamic>.from(data as Map));
      _imageCache[d.id] = Future.value(Uint8List.fromList(bytes));
      if (!mounted) return;
      final ctx = data['context'];
      setState(() {
        _items = [d, ..._items];
        _tips = ctx is Map ? List<String>.from(ctx['tips'] as List? ?? const []) : _tips;
      });
    } on ApiException catch (e) {
      if (mounted) showVerdiaToast(context, e.message, isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _analyzing = false;
          _status = null;
        });
      }
    }
  }

  /// Demande une photo à l'ESP32-CAM (commande « camera ») puis attend le nouveau diagnostic.
  Future<void> _askEsp32Cam() async {
    final lastId = _items.isEmpty ? 0 : _items.first.id;
    final ok = await widget.esp32.sendCommand('camera', 'on');
    if (!mounted) return;
    if (!ok) {
      showVerdiaToast(context, widget.esp32.lastError ?? 'Commande refusée.', isError: true);
      return;
    }
    setState(() {
      _analyzing = true;
      _status = 'Photo demandée à l’ESP32-CAM… (jusqu’à 1 min)';
    });
    var tries = 0;
    _waitTimer?.cancel();
    _waitTimer = Timer.periodic(const Duration(seconds: 5), (t) async {
      tries++;
      await _load();
      final arrived = _items.isNotEmpty && _items.first.id > lastId;
      if (arrived || tries >= 18) {
        t.cancel();
        if (!mounted) return;
        setState(() {
          _analyzing = false;
          _status = null;
        });
        if (!arrived) {
          showVerdiaToast(context, 'Pas de photo reçue : l’ESP32-CAM est-elle allumée et connectée ?', isError: true);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final latest = _items.isEmpty ? null : _items.first;
    return Scaffold(
      backgroundColor: VerdiaColors.bg,
      appBar: AppBar(
        backgroundColor: VerdiaColors.bg,
        foregroundColor: VerdiaColors.textPrimary,
        elevation: 0,
        title: const Text('Diagnostic IA des feuilles'),
        actions: [
          IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _deviceId == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Ajoutez d’abord une serre dans Réglages.',
                    style: TextStyle(color: VerdiaColors.textMuted)),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 40),
                children: [
                  const Text(
                    'Une photo de feuille est analysée sur le serveur par un modèle d’intelligence artificielle '
                    '(MobileNetV2 entraîné sur PlantVillage : 14 plantes, 38 cas sains ou malades).',
                    style: TextStyle(fontSize: 13, color: VerdiaColors.textMuted, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  _actions(),
                  if (_status != null) ...[
                    const SizedBox(height: 14),
                    Row(children: [
                      const SizedBox(
                          width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: VerdiaColors.emerald)),
                      const SizedBox(width: 10),
                      Expanded(child: Text(_status!, style: const TextStyle(color: VerdiaColors.textPrimary))),
                    ]),
                  ],
                  const SizedBox(height: 18),
                  if (_loading)
                    const Center(child: Padding(padding: EdgeInsets.all(30), child: CircularProgressIndicator()))
                  else if (latest == null)
                    const VerdiaGlassCard(
                      child: Text(
                        'Aucun diagnostic pour le moment. Importez une photo de feuille ou demandez une photo à l’ESP32-CAM.',
                        style: TextStyle(color: VerdiaColors.textMuted),
                      ),
                    )
                  else ...[
                    _resultCard(latest),
                    if (_items.length > 1) ...[
                      const SizedBox(height: 22),
                      const Text('HISTORIQUE',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.8, color: VerdiaColors.emeraldLight)),
                      const SizedBox(height: 10),
                      ..._items.skip(1).map(_historyTile),
                    ],
                  ],
                  const SizedBox(height: 20),
                  const Text(
                    'Résultat indicatif : il ne remplace pas l’avis d’un agronome. Cadrez une seule feuille, bien éclairée.',
                    style: TextStyle(fontSize: 11.5, color: VerdiaColors.placeholder),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _actions() {
    Widget button(IconData icon, String label, VoidCallback? onTap) => Expanded(
          child: OutlinedButton.icon(
            onPressed: _analyzing ? null : onTap,
            icon: Icon(icon, size: 18),
            label: Text(label, textAlign: TextAlign.center),
            style: OutlinedButton.styleFrom(
              foregroundColor: VerdiaColors.emeraldLight,
              side: const BorderSide(color: VerdiaColors.line),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        );
    return Column(children: [
      VerdiaPrimaryButton(
        label: 'Photo par l’ESP32-CAM',
        icon: Icons.camera_rounded,
        loading: _analyzing,
        onPressed: _askEsp32Cam,
      ),
      const SizedBox(height: 10),
      Row(children: [
        // Sur téléphone (application Android ou navigateur), « Prendre une photo » ouvre la caméra.
        button(Icons.photo_camera_outlined, 'Prendre une photo', () => _uploadFrom(ImageSource.camera)),
        const SizedBox(width: 10),
        button(Icons.photo_library_outlined, 'Importer une photo', () => _uploadFrom(ImageSource.gallery)),
      ]),
    ]);
  }

  Widget _resultCard(PlantDiagnosis d) {
    final color = d.healthy ? VerdiaColors.emerald : (d.confidence >= 0.6 ? VerdiaColors.red : VerdiaColors.amber);
    return VerdiaGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(aspectRatio: 4 / 3, child: _photo(d, BoxFit.cover)),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Icon(d.healthy ? Icons.eco_rounded : Icons.coronavirus_outlined, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(d.title,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: VerdiaColors.textPrimary)),
            ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: d.confidence,
                  minHeight: 8,
                  color: color,
                  backgroundColor: VerdiaColors.fieldBg,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text('${(d.confidence * 100).toStringAsFixed(0)} % de confiance',
                style: const TextStyle(fontSize: 12.5, color: VerdiaColors.textMuted)),
          ]),
          if (d.confidence < 0.6)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Confiance faible : reprenez une photo plus nette d’une seule feuille.',
                  style: TextStyle(fontSize: 12, color: VerdiaColors.amber)),
            ),
          const SizedBox(height: 14),
          const Text('CONSEIL',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.6, color: VerdiaColors.emeraldLight)),
          const SizedBox(height: 4),
          Text(d.advice, style: const TextStyle(color: VerdiaColors.textPrimary, height: 1.4)),
          if (_tips.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('D’APRÈS LES CAPTEURS DE LA SERRE',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.6, color: VerdiaColors.emeraldLight)),
            const SizedBox(height: 4),
            ..._tips.map((t) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('• $t', style: const TextStyle(color: VerdiaColors.textPrimary)),
                )),
          ],
          if (d.top.length > 1) ...[
            const SizedBox(height: 12),
            const Text('AUTRES POSSIBILITÉS',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.6, color: VerdiaColors.emeraldLight)),
            const SizedBox(height: 4),
            ...d.top.skip(1).map((t) {
              final healthy = t['healthy'] == true;
              final name = '${t['plant']} : ${healthy ? 'saine' : t['disease']}';
              final pct = ((t['confidence'] as num?)?.toDouble() ?? 0) * 100;
              return Text('$name (${pct.toStringAsFixed(0)} %)',
                  style: const TextStyle(fontSize: 13, color: VerdiaColors.textMuted));
            }),
          ],
          const SizedBox(height: 10),
          Text('${d.source == 'esp32cam' ? 'ESP32-CAM' : 'Application'} · ${_date(d.createdAt)}',
              style: const TextStyle(fontSize: 11.5, color: VerdiaColors.placeholder)),
        ],
      ),
    );
  }

  Widget _historyTile(PlantDiagnosis d) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: VerdiaColors.cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: VerdiaColors.line),
        ),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(width: 56, height: 56, child: _photo(d, BoxFit.cover)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.title,
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: d.healthy ? VerdiaColors.emeraldLight : VerdiaColors.textPrimary)),
              const SizedBox(height: 2),
              Text('${(d.confidence * 100).toStringAsFixed(0)} % · ${_date(d.createdAt)}',
                  style: const TextStyle(fontSize: 12, color: VerdiaColors.textMuted)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _photo(PlantDiagnosis d, BoxFit fit) {
    return FutureBuilder<Uint8List>(
      future: _image(d),
      builder: (context, snap) {
        if (snap.hasData) return Image.memory(snap.data!, fit: fit, gaplessPlayback: true);
        return Container(
          color: VerdiaColors.fieldBg,
          alignment: Alignment.center,
          child: snap.hasError
              ? const Icon(Icons.broken_image_outlined, color: VerdiaColors.textMuted)
              : const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        );
      },
    );
  }

  String _date(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
  }
}
