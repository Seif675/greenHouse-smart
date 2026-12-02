import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/api_config.dart';
import '../models/greenhouse_models.dart';
import 'api_client.dart';

/// État de la serre affichée dans l'application, alimenté par l'API Symfony.
///
/// Chaîne complète (figure 19.1) :
///   ESP32 --POST /api/measurements--> API <--JWT-- Application
///   Application --POST /api/devices/{id}/commands--> API <--GET (polling)-- ESP32
///
/// L'application ne parle jamais directement à l'ESP32 : elle lit les mesures
/// stockées en base et dépose des commandes que l'ESP32 vient chercher.
class Esp32State extends ChangeNotifier {
  Esp32State({bool autoStart = true}) {
    if (autoStart) {
      _loadPrefs().then((_) {
        refresh();
        _startPollingLoop();
      });
    }
  }

  final ApiClient _api = ApiClient.instance;

  // ---------------- Appareils ----------------
  List<Device> devices = [];
  Device? selectedDevice;
  bool devicesLoaded = false;
  String? lastError;

  bool get hasDevice => selectedDevice != null;

  // ---------------- Connexion ----------------
  bool isConnected = false; // ESP32 en ligne (a communiqué depuis < 3 min)
  bool isCheckingConnection = false;
  bool serverReachable = false;
  DateTime? lastCheckedAt;
  int lastLatencyMs = 0;
  String connectionMessage = 'Connexion au serveur…';
  int refreshIntervalSec = 5;

  /// Conservés pour l'affichage (l'ESP32 ne transmet pas ces informations à l'API).
  String wifiSsid = '—';
  int wifiRssi = 0;
  bool get isSimulationMode => false;

  String get deviceName => selectedDevice?.name ?? 'Aucune serre';
  String get serverUrl => ApiConfig.baseUrl;
  String get esp32Ip => Uri.tryParse(ApiConfig.baseUrl)?.host ?? ApiConfig.baseUrl;

  /// Les commandes sont acceptées dès qu'une serre active est sélectionnée :
  /// si l'ESP32 est hors ligne, elles attendent (10 min max) qu'il revienne.
  bool get canControl => selectedDevice != null && selectedDevice!.isActive;

  DateTime? get lastSeenAt => selectedDevice?.lastSeenAt;
  DateTime? lastMeasurementAt;

  // ---------------- Mesures ----------------
  double temperature = 0;
  double airHumidity = 0;
  double soilMoisture = 0;
  int lightLux = 0;
  bool hasMeasurements = false;

  final List<double> tempHistory = [];
  final List<double> soilHistory = [];
  final List<double> airHistory = [];
  final List<double> lightHistory = [];

  // ---------------- Actionneurs (dernier état connu) ----------------
  bool valveOpen = false; // pompe / vanne d'arrosage (actuator "pump")
  int irrigationMinutes = 10; // ENF4 : 30 min maximum

  bool fanOn = false;
  int fanSpeedPercent = 60;

  int roofWindowPercent = 0;
  bool get motorAuto => autoRegulation;

  bool growLampOn = false;
  int growLampPercent = 80;

  bool autoRegulation = false;

  /// Commandes en attente d'exécution par l'ESP32, par actionneur.
  final Map<String, DeviceCommand> pendingCommands = {};
  List<DeviceCommand> recentCommands = [];

  // ---------------- Seuils (chapitre 18) ----------------
  double minTempThreshold = 18.0;
  double maxTempThreshold = 28.0;
  double minSoilThreshold = 40.0;
  double maxSoilThreshold = 75.0;

  final List<Esp32Event> events = [];
  final List<Esp32Event> _alerts = [];

  Timer? _pollTimer;
  bool _refreshing = false;
  bool _disposed = false;
  final Map<String, Timer> _debouncers = {};
  DateTime? _lastAutoAction;

  // ======================================================================
  // Préférences locales
  // ======================================================================
  Future<void> _loadPrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      minTempThreshold = p.getDouble('th_min_temp') ?? minTempThreshold;
      maxTempThreshold = p.getDouble('th_max_temp') ?? maxTempThreshold;
      minSoilThreshold = p.getDouble('th_min_soil') ?? minSoilThreshold;
      maxSoilThreshold = p.getDouble('th_max_soil') ?? maxSoilThreshold;
      irrigationMinutes = (p.getInt('irrigation_minutes') ?? irrigationMinutes).clamp(1, 30);
      autoRegulation = p.getBool('auto_regulation') ?? false;
      _preferredDeviceId = p.getInt('selected_device_id');
    } catch (_) {}
  }

  int? _preferredDeviceId;

  Future<void> _savePrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setDouble('th_min_temp', minTempThreshold);
      await p.setDouble('th_max_temp', maxTempThreshold);
      await p.setDouble('th_min_soil', minSoilThreshold);
      await p.setDouble('th_max_soil', maxSoilThreshold);
      await p.setInt('irrigation_minutes', irrigationMinutes);
      await p.setBool('auto_regulation', autoRegulation);
      if (selectedDevice != null) await p.setInt('selected_device_id', selectedDevice!.id);
    } catch (_) {}
  }

  void _startPollingLoop() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(Duration(seconds: refreshIntervalSec), (_) => refresh());
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ======================================================================
  // Rafraîchissement depuis l'API
  // ======================================================================
  Future<void> refresh() async {
    if (_refreshing || _disposed) return;
    _refreshing = true;
    final sw = Stopwatch()..start();
    try {
      await _loadDevices();
      if (selectedDevice != null) {
        await Future.wait([
          _loadLatestMeasurements(),
          _loadHistory(),
          _loadCommands(),
        ]);
        if (autoRegulation) await _applyAutoRules();
        _checkThresholdAlerts();
      } else {
        _resetDeviceData();
      }
      sw.stop();
      serverReachable = true;
      lastLatencyMs = sw.elapsedMilliseconds;
      lastCheckedAt = DateTime.now();
      lastError = null;
      _updateConnectionMessage();
    } on UnauthorizedException catch (e) {
      lastError = e.message;
      _pollTimer?.cancel();
    } on ApiException catch (e) {
      serverReachable = e is! NetworkException;
      lastError = e.message;
      connectionMessage = e.message;
      if (e is NetworkException) isConnected = false;
    } catch (e) {
      lastError = e.toString();
    } finally {
      _refreshing = false;
      _rebuildEvents();
      _notify();
    }
  }

  void _updateConnectionMessage() {
    final d = selectedDevice;
    if (d == null) {
      connectionMessage = devices.isEmpty
          ? 'Aucune serre : ajoutez un ESP32 dans Réglages'
          : 'Sélectionnez une serre dans Réglages';
      isConnected = false;
      return;
    }
    isConnected = d.isOnline;
    if (!d.isActive) {
      connectionMessage = 'Serre désactivée';
    } else if (d.lastSeenAt == null) {
      connectionMessage = 'ESP32 jamais connecté : flashez le firmware avec le jeton';
    } else if (d.isOnline) {
      connectionMessage = 'En ligne · dernier contact ${formatAgo(d.lastSeenAt!)}';
    } else {
      connectionMessage = 'Hors ligne · dernier contact ${formatAgo(d.lastSeenAt!)}';
    }
  }

  Future<void> _loadDevices() async {
    final data = await _api.get('/api/devices');
    final items = (data is Map && data['items'] is List) ? data['items'] as List : const [];
    devices = items.whereType<Map<String, dynamic>>().map(Device.fromJson).toList();
    devicesLoaded = true;

    final wantedId = selectedDevice?.id ?? _preferredDeviceId;
    Device? found;
    for (final d in devices) {
      if (d.id == wantedId) found = d;
    }
    found ??= devices.isNotEmpty ? devices.first : null;
    final changed = found?.id != selectedDevice?.id;
    selectedDevice = found;
    if (changed) {
      _resetDeviceData();
      _savePrefs();
    }
  }

  Future<void> _loadLatestMeasurements() async {
    final d = selectedDevice!;
    final data = await _api.get('/api/measurements', query: {'deviceId': '${d.id}'});
    final bySensor = (data is Map && data['bySensor'] is Map) ? data['bySensor'] as Map : const {};
    hasMeasurements = bySensor.isNotEmpty;
    DateTime? newest;
    bySensor.forEach((key, value) {
      if (value is! Map<String, dynamic>) return;
      final m = Measurement.fromJson(value);
      if (newest == null || m.measuredAt.isAfter(newest!)) newest = m.measuredAt;
      switch (m.sensor) {
        case 'temperature':
          temperature = m.value;
        case 'air_humidity':
          airHumidity = m.value;
        case 'soil_moisture':
          soilMoisture = m.value;
        case 'light':
          lightLux = m.value.round();
      }
    });
    lastMeasurementAt = newest;
  }

  Future<List<double>> _history(int deviceId, String sensor, {int limit = 24}) async {
    final data = await _api.get('/api/devices/$deviceId/measurements',
        query: {'sensor': sensor, 'limit': '$limit'});
    final items = (data is Map && data['items'] is List) ? data['items'] as List : const [];
    final values = items
        .whereType<Map<String, dynamic>>()
        .map(Measurement.fromJson)
        .toList()
        .reversed // l'API renvoie du plus récent au plus ancien
        .map((m) => double.parse(m.value.toStringAsFixed(1)))
        .toList();
    return values;
  }

  Future<void> _loadHistory() async {
    final id = selectedDevice!.id;
    final results = await Future.wait([
      _history(id, 'temperature'),
      _history(id, 'soil_moisture'),
      _history(id, 'air_humidity'),
      _history(id, 'light'),
    ]);
    _replace(tempHistory, results[0]);
    _replace(soilHistory, results[1]);
    _replace(airHistory, results[2]);
    _replace(lightHistory, results[3]);
  }

  void _replace(List<double> target, List<double> values) {
    target
      ..clear()
      ..addAll(values);
  }

  Future<void> _loadCommands() async {
    final id = selectedDevice!.id;
    final data = await _api.get('/api/devices/$id/commands', query: {'limit': '40'});
    final items = (data is Map && data['items'] is List) ? data['items'] as List : const [];
    recentCommands = items.whereType<Map<String, dynamic>>().map(DeviceCommand.fromJson).toList();

    pendingCommands.clear();
    // Dernier état connu par actionneur : commande exécutée la plus récente,
    // ou commande en attente (affichage optimiste).
    final seen = <String>{};
    for (final c in recentCommands) {
      final key = _normalizeActuator(c.actuator);
      if (c.isPending) {
        pendingCommands.putIfAbsent(key, () => c);
      }
      if (seen.contains(key)) continue;
      if (c.status == 'executed' || c.isPending) {
        seen.add(key);
        _applyActuatorState(key, c);
      }
    }
  }

  String _normalizeActuator(String a) => a == 'valve' ? 'pump' : a;

  void _applyActuatorState(String actuator, DeviceCommand c) {
    switch (actuator) {
      case 'pump':
        // La pompe s'arrête seule à la fin de sa durée (securitePompe côté ESP32).
        var on = c.isOn;
        if (on && c.durationSeconds != null) {
          final start = c.executedAt ?? c.createdAt;
          if (DateTime.now().isAfter(start.add(Duration(seconds: c.durationSeconds!)))) {
            on = false;
          }
        }
        valveOpen = on;
      case 'fan':
        fanOn = c.isOn;
        if (c.isOn && c.value != null) fanSpeedPercent = c.value!;
      case 'roof':
        roofWindowPercent = c.isOn ? (c.value ?? 100) : 0;
      case 'grow_lamp':
        growLampOn = c.isOn;
        if (c.isOn && c.value != null) growLampPercent = c.value!;
    }
  }

  void _resetDeviceData() {
    hasMeasurements = false;
    temperature = 0;
    airHumidity = 0;
    soilMoisture = 0;
    lightLux = 0;
    lastMeasurementAt = null;
    tempHistory.clear();
    soilHistory.clear();
    airHistory.clear();
    lightHistory.clear();
    recentCommands = [];
    pendingCommands.clear();
    _alerts.clear();
    valveOpen = false;
    fanOn = false;
    growLampOn = false;
    roofWindowPercent = 0;
  }

  // ======================================================================
  // Commandes vers l'ESP32 (POST /api/devices/{id}/commands)
  // ======================================================================
  Future<bool> sendCommand(String actuator, String action, {int? durationSeconds, int? value}) async {
    final d = selectedDevice;
    if (d == null) {
      lastError = 'Ajoutez d’abord une serre (Réglages).';
      _notify();
      return false;
    }
    try {
      final data = await _api.post('/api/devices/${d.id}/commands', {
        'actuator': actuator,
        'action': action,
        if (durationSeconds != null) 'durationSeconds': durationSeconds,
        if (value != null) 'value': value,
      });
      if (data is Map<String, dynamic>) {
        final cmd = DeviceCommand.fromJson(data);
        pendingCommands[_normalizeActuator(actuator)] = cmd;
        recentCommands = [cmd, ...recentCommands];
      }
      lastError = null;
      _rebuildEvents();
      _notify();
      return true;
    } on ApiException catch (e) {
      lastError = e.message;
      _notify();
      return false;
    }
  }

  void _debounced(String key, VoidCallback action) {
    _debouncers[key]?.cancel();
    _debouncers[key] = Timer(const Duration(milliseconds: 700), action);
  }

  void toggleValve(bool value) {
    valveOpen = value;
    _notify();
    sendCommand('pump', value ? 'on' : 'off',
        durationSeconds: value ? irrigationMinutes * 60 : null);
  }

  void setIrrigationMinutes(int minutes) {
    irrigationMinutes = minutes.clamp(1, 30);
    _savePrefs();
    _notify();
  }

  void toggleFan(bool value) {
    fanOn = value;
    if (value && fanSpeedPercent == 0) fanSpeedPercent = 50;
    _notify();
    sendCommand('fan', value ? 'on' : 'off', value: value ? fanSpeedPercent : null);
  }

  void setFanSpeed(int percent) {
    fanSpeedPercent = percent.clamp(0, 100);
    fanOn = fanSpeedPercent > 0;
    _notify();
    _debounced('fan', () {
      sendCommand('fan', fanOn ? 'on' : 'off', value: fanOn ? fanSpeedPercent : null);
    });
  }

  void setRoofWindow(int percent) {
    roofWindowPercent = percent.clamp(0, 100);
    _notify();
    _debounced('roof', () {
      sendCommand('roof', roofWindowPercent > 0 ? 'on' : 'off',
          value: roofWindowPercent > 0 ? roofWindowPercent : null);
    });
  }

  void toggleGrowLamp(bool value) {
    growLampOn = value;
    _notify();
    sendCommand('grow_lamp', value ? 'on' : 'off', value: value ? growLampPercent : null);
  }

  void setGrowLampIntensity(int percent) {
    growLampPercent = percent.clamp(0, 100);
    growLampOn = growLampPercent > 0;
    _notify();
    _debounced('lamp', () {
      sendCommand('grow_lamp', growLampOn ? 'on' : 'off', value: growLampOn ? growLampPercent : null);
    });
  }

  void setAutoRegulation(bool value) {
    autoRegulation = value;
    _savePrefs();
    _addAlert(
      value ? 'Mode automatique activé' : 'Mode manuel activé',
      value
          ? 'Arrosage et ventilation selon vos seuils (tant que l’application est ouverte)'
          : 'Contrôle direct des actionneurs',
      Esp32EventType.system,
    );
    _notify();
  }

  /// Régulation automatique simple, basée sur les dernières mesures et les seuils.
  Future<void> _applyAutoRules() async {
    if (!hasMeasurements || !canControl) return;
    final now = DateTime.now();
    if (_lastAutoAction != null && now.difference(_lastAutoAction!) < const Duration(minutes: 2)) {
      return;
    }
    if (soilMoisture < minSoilThreshold && !valveOpen && !pendingCommands.containsKey('pump')) {
      _lastAutoAction = now;
      _addAlert('Sol sec (${soilMoisture.toStringAsFixed(0)} %)',
          'Arrosage automatique lancé ($irrigationMinutes min)', Esp32EventType.water);
      await sendCommand('pump', 'on', durationSeconds: irrigationMinutes * 60);
    } else if (soilMoisture >= maxSoilThreshold && valveOpen && !pendingCommands.containsKey('pump')) {
      _lastAutoAction = now;
      await sendCommand('pump', 'off');
    } else if (temperature > maxTempThreshold && !fanOn && !pendingCommands.containsKey('fan')) {
      _lastAutoAction = now;
      _addAlert('Alerte chaleur (${temperature.toStringAsFixed(1)} °C)',
          'Ventilateur activé automatiquement', Esp32EventType.alert);
      await sendCommand('fan', 'on', value: math.max(fanSpeedPercent, 70));
    }
  }

  final Set<String> _activeAlerts = {};

  void _checkThresholdAlerts() {
    if (!hasMeasurements) return;
    void check(String key, bool active, String title, String subtitle, Esp32EventType type) {
      if (active && !_activeAlerts.contains(key)) {
        _activeAlerts.add(key);
        _addAlert(title, subtitle, type);
      } else if (!active) {
        _activeAlerts.remove(key);
      }
    }

    check('temp_high', temperature > maxTempThreshold, 'Température élevée (${temperature.toStringAsFixed(1)} °C)',
        'Seuil max ${maxTempThreshold.round()} °C dépassé', Esp32EventType.alert);
    check('temp_low', temperature < minTempThreshold, 'Température basse (${temperature.toStringAsFixed(1)} °C)',
        'Sous le seuil de ${minTempThreshold.round()} °C', Esp32EventType.alert);
    check('soil_low', soilMoisture < minSoilThreshold, 'Sol trop sec (${soilMoisture.toStringAsFixed(0)} %)',
        'Sous le seuil de ${minSoilThreshold.round()} %', Esp32EventType.water);
    check('soil_high', soilMoisture > maxSoilThreshold, 'Sol très humide (${soilMoisture.toStringAsFixed(0)} %)',
        'Au-dessus de ${maxSoilThreshold.round()} %', Esp32EventType.water);
  }

  void _addAlert(String title, String subtitle, Esp32EventType type) {
    _alerts.insert(0, Esp32Event(title: title, subtitle: subtitle, time: DateTime.now(), type: type));
    if (_alerts.length > 20) _alerts.removeLast();
    _rebuildEvents();
  }

  static const _actuatorLabels = {
    'pump': 'Arrosage',
    'valve': 'Vanne',
    'fan': 'Ventilateur',
    'roof': 'Ouvrants du toit',
    'grow_lamp': 'Lampe de culture',
    'led': 'LED d’état',
    'motor': 'Moteur',
  };

  static const _statusLabels = {
    'pending': 'en attente de l’ESP32',
    'executed': 'exécutée par l’ESP32',
    'failed': 'échec côté ESP32',
    'expired': 'expirée (ESP32 hors ligne)',
  };

  void _rebuildEvents() {
    final fromCommands = recentCommands.take(20).map((c) {
      final label = _actuatorLabels[c.actuator] ?? c.actuator;
      final what = c.isOn ? 'ON' : 'OFF';
      final extra = [
        if (c.durationSeconds != null) '${(c.durationSeconds! / 60).round()} min',
        if (c.value != null) '${c.value} %',
      ].join(' · ');
      return Esp32Event(
        title: '$label $what${extra.isNotEmpty ? ' ($extra)' : ''}',
        subtitle: 'Commande #${c.id} ${_statusLabels[c.status] ?? c.status}',
        time: c.executedAt ?? c.createdAt,
        type: c.status == 'failed' || c.status == 'expired'
            ? Esp32EventType.alert
            : (c.actuator == 'pump' || c.actuator == 'valve')
                ? Esp32EventType.water
                : (c.actuator == 'fan' || c.actuator == 'roof' || c.actuator == 'motor')
                    ? Esp32EventType.motor
                    : Esp32EventType.system,
      );
    });
    final all = [..._alerts, ...fromCommands]..sort((a, b) => b.time.compareTo(a.time));
    events
      ..clear()
      ..addAll(all.take(30));
  }

  // ======================================================================
  // Seuils
  // ======================================================================
  void updateTempThresholds(double min, double max) {
    minTempThreshold = min;
    maxTempThreshold = max;
    _savePrefs();
    _notify();
  }

  void updateSoilThresholds(double min, double max) {
    minSoilThreshold = min;
    maxSoilThreshold = max;
    _savePrefs();
    _notify();
  }

  // ======================================================================
  // Gestion des appareils (ESP32)
  // ======================================================================
  Future<void> selectDevice(int id) async {
    for (final d in devices) {
      if (d.id == id) {
        selectedDevice = d;
        _resetDeviceData();
      }
    }
    await _savePrefs();
    _notify();
    await refresh();
  }

  /// Crée une serre et renvoie l'appareil avec son jeton (à copier dans secrets.h).
  Future<Device> createDevice(String name, {String? location}) async {
    final data = await _api.post('/api/devices', {
      'name': name.trim(),
      if (location != null && location.trim().isNotEmpty) 'location': location.trim(),
    });
    final device = Device.fromJson(data as Map<String, dynamic>);
    _preferredDeviceId = device.id;
    selectedDevice = null;
    await refresh();
    await selectDevice(device.id);
    return device;
  }

  Future<String> regenerateToken(int id) async {
    final data = await _api.post('/api/devices/$id/regenerate-token');
    return (data as Map)['apiToken'].toString();
  }

  Future<void> updateDevice(int id, {String? name, String? location, bool? isActive}) async {
    await _api.put('/api/devices/$id', {
      if (name != null) 'name': name,
      if (location != null) 'location': location,
      if (isActive != null) 'isActive': isActive,
    });
    await refresh();
  }

  Future<void> deleteDevice(int id) async {
    await _api.delete('/api/devices/$id');
    if (selectedDevice?.id == id) {
      selectedDevice = null;
      _preferredDeviceId = null;
      _resetDeviceData();
    }
    await refresh();
  }

  /// Change l'adresse du serveur (Réglages) puis recharge les données.
  Future<void> setServerUrl(String? url) async {
    ApiConfig.setOverride(url);
    try {
      final p = await SharedPreferences.getInstance();
      if (ApiConfig.override == null) {
        await p.remove('server_url');
      } else {
        await p.setString('server_url', ApiConfig.override!);
      }
    } catch (_) {}
    devices = [];
    selectedDevice = null;
    _resetDeviceData();
    await refresh();
  }

  /// Bouton « Vérifier » : rafraîchit tout de suite.
  Future<bool> checkConnection() async {
    isCheckingConnection = true;
    _notify();
    await refresh();
    isCheckingConnection = false;
    _notify();
    return isConnected;
  }

  void setSimulatedConnection(bool connected) {}

  void updateEsp32Config({
    required String ip,
    required String name,
    String? ssid,
    required int intervalSec,
    required bool simulation,
  }) {
    refreshIntervalSec = intervalSec.clamp(2, 60);
    _startPollingLoop();
  }

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    for (final t in _debouncers.values) {
      t.cancel();
    }
    super.dispose();
  }
}

/// « il y a 12 s », « il y a 5 min »…
String formatAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 0) return 'à l’instant';
  if (d.inSeconds < 60) return 'il y a ${d.inSeconds} s';
  if (d.inMinutes < 60) return 'il y a ${d.inMinutes} min';
  if (d.inHours < 24) return 'il y a ${d.inHours} h';
  return 'il y a ${d.inDays} j';
}

enum Esp32EventType { water, motor, alert, system }

class Esp32Event {
  final String title;
  final String subtitle;
  final DateTime time;
  final Esp32EventType type;

  const Esp32Event({
    required this.title,
    required this.subtitle,
    required this.time,
    required this.type,
  });

  String get timeLabel => formatAgo(time);
}
