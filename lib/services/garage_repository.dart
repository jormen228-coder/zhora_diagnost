import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Запись о техническом обслуживании (ТО) автомобиля в Гараже.
class ServiceLogEntry {
  const ServiceLogEntry({
    required this.id,
    required this.date,
    required this.mileageKm,
    required this.title,
    required this.costRub,
    this.notes,
  });

  final String id;
  final DateTime date;
  final int mileageKm;
  final String title;
  final int costRub;
  final String? notes;

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        'mileageKm': mileageKm,
        'title': title,
        'costRub': costRub,
        'notes': notes,
      };

  factory ServiceLogEntry.fromJson(Map<String, dynamic> json) {
    return ServiceLogEntry(
      id: json['id'] as String? ?? '',
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      mileageKm: (json['mileageKm'] as num?)?.toInt() ?? 0,
      title: json['title'] as String? ?? '',
      costRub: (json['costRub'] as num?)?.toInt() ?? 0,
      notes: json['notes'] as String?,
    );
  }
}

/// Карточка автомобиля в разделе «Мой гараж».
class GarageVehicle {
  const GarageVehicle({
    required this.vin,
    required this.name,
    required this.engineCode,
    required this.gearboxCode,
    required this.plateNumber,
    required this.lastOilChangeKm,
    required this.lastDsgOilChangeKm,
    required this.serviceLogs,
  });

  final String vin;
  final String name;
  final String engineCode;
  final String gearboxCode;
  final String plateNumber;
  final int lastOilChangeKm;
  final int lastDsgOilChangeKm;
  final List<ServiceLogEntry> serviceLogs;

  GarageVehicle copyWith({
    String? name,
    String? plateNumber,
    int? lastOilChangeKm,
    int? lastDsgOilChangeKm,
    List<ServiceLogEntry>? serviceLogs,
  }) {
    return GarageVehicle(
      vin: vin,
      name: name ?? this.name,
      engineCode: engineCode,
      gearboxCode: gearboxCode,
      plateNumber: plateNumber ?? this.plateNumber,
      lastOilChangeKm: lastOilChangeKm ?? this.lastOilChangeKm,
      lastDsgOilChangeKm: lastDsgOilChangeKm ?? this.lastDsgOilChangeKm,
      serviceLogs: serviceLogs ?? this.serviceLogs,
    );
  }

  Map<String, dynamic> toJson() => {
        'vin': vin,
        'name': name,
        'engineCode': engineCode,
        'gearboxCode': gearboxCode,
        'plateNumber': plateNumber,
        'lastOilChangeKm': lastOilChangeKm,
        'lastDsgOilChangeKm': lastDsgOilChangeKm,
        'serviceLogs': serviceLogs.map((e) => e.toJson()).toList(),
      };

  factory GarageVehicle.fromJson(Map<String, dynamic> json) {
    return GarageVehicle(
      vin: json['vin'] as String? ?? '',
      name: json['name'] as String? ?? 'VAG',
      engineCode: json['engineCode'] as String? ?? 'TSI',
      gearboxCode: json['gearboxCode'] as String? ?? 'DSG',
      plateNumber: json['plateNumber'] as String? ?? '—',
      lastOilChangeKm: (json['lastOilChangeKm'] as num?)?.toInt() ?? 0,
      lastDsgOilChangeKm: (json['lastDsgOilChangeKm'] as num?)?.toInt() ?? 0,
      serviceLogs: (json['serviceLogs'] as List<dynamic>?)
              ?.map((e) => ServiceLogEntry.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }
}

/// Хранилище раздела «Мой гараж» с сохранением в SharedPreferences.
class GarageRepository {
  static const String _storageKey = 'zhora_garage_v1';
  final Map<String, GarageVehicle> _vehicles = {};
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        decoded.forEach((vin, value) {
          _vehicles[vin] = GarageVehicle.fromJson(value as Map<String, dynamic>);
        });
      }
    } catch (_) {
      // Игнорируем в тестовой среде
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = _vehicles.map((k, v) => MapEntry(k, v.toJson()));
      await prefs.setString(_storageKey, jsonEncode(payload));
    } catch (_) {}
  }

  List<GarageVehicle> get vehicles => _vehicles.values.toList(growable: false);

  GarageVehicle ensureVehicle({
    required String vin,
    required String defaultName,
    required int currentMileageKm,
  }) {
    final existing = _vehicles[vin];
    if (existing != null) return existing;

    final created = GarageVehicle(
      vin: vin,
      name: defaultName,
      engineCode: defaultName.contains('TDI')
          ? '2.0 TDI EA288'
          : defaultName.contains('MPI')
              ? '1.6 MPI CWVA'
              : defaultName.contains('1.4')
                  ? '1.4 TSI CZDA'
                  : '2.0 TSI EA888 Gen3',
      gearboxCode: defaultName.contains('1.4')
          ? 'DQ200 (7-DSG)'
          : defaultName.contains('MPI')
              ? '09G (Aisin 6AT)'
              : 'DQ500 / DQ381',
      plateNumber: 'Не указан',
      lastOilChangeKm: (currentMileageKm - 6200).clamp(0, currentMileageKm),
      lastDsgOilChangeKm: (currentMileageKm - 42000).clamp(0, currentMileageKm),
      serviceLogs: [
        ServiceLogEntry(
          id: 'init_$vin',
          date: DateTime.now().subtract(const Duration(days: 95)),
          mileageKm: (currentMileageKm - 6200).clamp(0, currentMileageKm),
          title: 'Замена масла ДВС (5W-30 504/507) + фильтры',
          costRub: 9800,
          notes: 'Синтетика + масляный и воздушный фильтры Mann',
        ),
      ],
    );
    _vehicles[vin] = created;
    _save();
    return created;
  }

  Future<void> addServiceLog(String vin, ServiceLogEntry entry, {bool isEngineOil = false, bool isDsgOil = false}) async {
    final current = _vehicles[vin];
    if (current == null) return;
    final updatedLogs = [entry, ...current.serviceLogs];
    _vehicles[vin] = current.copyWith(
      lastOilChangeKm: isEngineOil ? entry.mileageKm : current.lastOilChangeKm,
      lastDsgOilChangeKm: isDsgOil ? entry.mileageKm : current.lastDsgOilChangeKm,
      serviceLogs: updatedLogs,
    );
    await _save();
  }

  Future<void> updatePlate(String vin, String plate) async {
    final current = _vehicles[vin];
    if (current == null) return;
    _vehicles[vin] = current.copyWith(plateNumber: plate.trim().isEmpty ? 'Не указан' : plate.trim());
    await _save();
  }

  Future<void> renameVehicle(String vin, String name) async {
    final current = _vehicles[vin];
    final clean = name.trim();
    if (current == null || clean.isEmpty) return;
    _vehicles[vin] = current.copyWith(name: clean);
    await _save();
  }

  Future<void> removeServiceLog(String vin, String logId) async {
    final current = _vehicles[vin];
    if (current == null) return;
    _vehicles[vin] = current.copyWith(
      serviceLogs: current.serviceLogs.where((e) => e.id != logId).toList(),
    );
    await _save();
  }

  /// Мягкое слияние облачного Гаража с локальными данными (Offline-First).
  Future<void> mergeFromCloud({
    required List<GarageVehicle> remoteVehicles,
    required Map<String, List<ServiceLogEntry>> remoteLogsByVin,
  }) async {
    for (final rv in remoteVehicles) {
      final local = _vehicles[rv.vin];
      if (local == null) {
        _vehicles[rv.vin] = rv;
      } else {
        final mergedLogsById = <String, ServiceLogEntry>{
          for (final l in rv.serviceLogs) l.id: l,
          for (final l in (remoteLogsByVin[rv.vin] ?? const <ServiceLogEntry>[])) l.id: l,
          for (final l in local.serviceLogs) l.id: l,
        };
        final mergedLogs = mergedLogsById.values.toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        _vehicles[rv.vin] = local.copyWith(
          name: local.name.isNotEmpty ? local.name : rv.name,
          plateNumber: local.plateNumber != 'Не указан' ? local.plateNumber : rv.plateNumber,
          lastOilChangeKm: local.lastOilChangeKm > rv.lastOilChangeKm
              ? local.lastOilChangeKm
              : rv.lastOilChangeKm,
          lastDsgOilChangeKm: local.lastDsgOilChangeKm > rv.lastDsgOilChangeKm
              ? local.lastDsgOilChangeKm
              : rv.lastDsgOilChangeKm,
          serviceLogs: mergedLogs,
        );
      }
    }
    await _save();
  }
}
