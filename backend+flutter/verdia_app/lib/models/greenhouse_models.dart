// Modèles JSON de l'API Smart Greenhouse (contrat du tableau 9.7, clés en camelCase).

DateTime? _parseDate(dynamic v) =>
    v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

double _toDouble(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

class SensorInfo {
  final int id;
  final String type;
  final String unit;
  final String? label;

  const SensorInfo({required this.id, required this.type, required this.unit, this.label});

  factory SensorInfo.fromJson(Map<String, dynamic> j) => SensorInfo(
        id: (j['id'] as num?)?.toInt() ?? 0,
        type: (j['type'] ?? '').toString(),
        unit: (j['unit'] ?? '').toString(),
        label: j['label']?.toString(),
      );
}

class Device {
  final int id;
  final String name;
  final String? location;
  final bool isActive;
  final bool isOnline;
  final DateTime? lastSeenAt;
  final DateTime? createdAt;
  final List<SensorInfo> sensors;

  /// Jeton de l'ESP32 : renvoyé une seule fois, à la création ou à la régénération.
  final String? apiToken;

  const Device({
    required this.id,
    required this.name,
    this.location,
    this.isActive = true,
    this.isOnline = false,
    this.lastSeenAt,
    this.createdAt,
    this.sensors = const [],
    this.apiToken,
  });

  factory Device.fromJson(Map<String, dynamic> j) => Device(
        id: (j['id'] as num).toInt(),
        name: (j['name'] ?? '').toString(),
        location: j['location']?.toString(),
        isActive: j['isActive'] != false,
        isOnline: j['isOnline'] == true,
        lastSeenAt: _parseDate(j['lastSeenAt']),
        createdAt: _parseDate(j['createdAt']),
        sensors: (j['sensors'] is List)
            ? (j['sensors'] as List)
                .whereType<Map<String, dynamic>>()
                .map(SensorInfo.fromJson)
                .toList()
            : const [],
        apiToken: j['apiToken']?.toString(),
      );
}

class Measurement {
  final int? id;
  final int? deviceId;
  final String sensor;
  final double value;
  final String unit;
  final DateTime measuredAt;

  const Measurement({
    this.id,
    this.deviceId,
    required this.sensor,
    required this.value,
    required this.unit,
    required this.measuredAt,
  });

  factory Measurement.fromJson(Map<String, dynamic> j) => Measurement(
        id: (j['id'] as num?)?.toInt(),
        deviceId: (j['deviceId'] as num?)?.toInt(),
        sensor: (j['sensor'] ?? '').toString(),
        value: _toDouble(j['value']),
        unit: (j['unit'] ?? '').toString(),
        measuredAt: _parseDate(j['measuredAt']) ?? DateTime.now(),
      );
}

class DeviceCommand {
  final int id;
  final int? deviceId;
  final String actuator;
  final String action;
  final int? durationSeconds;

  /// Intensité / ouverture 0..100 (ventilateur, ouvrants, lampe).
  final int? value;
  final String status;
  final DateTime createdAt;
  final DateTime? executedAt;

  const DeviceCommand({
    required this.id,
    this.deviceId,
    required this.actuator,
    required this.action,
    this.durationSeconds,
    this.value,
    required this.status,
    required this.createdAt,
    this.executedAt,
  });

  bool get isOn => action == 'on';
  bool get isPending => status == 'pending';

  factory DeviceCommand.fromJson(Map<String, dynamic> j) => DeviceCommand(
        id: (j['id'] as num).toInt(),
        deviceId: (j['deviceId'] as num?)?.toInt(),
        actuator: (j['actuator'] ?? '').toString(),
        action: (j['action'] ?? '').toString(),
        durationSeconds: (j['durationSeconds'] as num?)?.toInt(),
        value: (j['value'] as num?)?.toInt(),
        status: (j['status'] ?? '').toString(),
        createdAt: _parseDate(j['createdAt']) ?? DateTime.now(),
        executedAt: _parseDate(j['executedAt']),
      );
}
