import 'dtc_entry.dart';

/// Результат опроса одного конкретного ЭБУ в рамках снимка.
class ModuleScanResult {
  const ModuleScanResult({
    required this.address,
    required this.name,
    required this.shortName,
    required this.reachable,
    this.partNumber,
    this.softwareVersion,
    this.mileageKm,
    this.longCodingHex,
    this.dtcs = const [],
  });

  final String address;
  final String name;
  final String shortName;
  final bool reachable;
  final String? partNumber;
  final String? softwareVersion;
  final int? mileageKm;
  final String? longCodingHex;
  final List<DtcEntry> dtcs;

  bool get hasFaults => dtcs.isNotEmpty;

  bool get hasCriticalFault =>
      dtcs.any((d) => d.severity == DtcSeverity.critical);

  ModuleScanResult copyWith({
    String? longCodingHex,
    List<DtcEntry>? dtcs,
  }) {
    return ModuleScanResult(
      address: address,
      name: name,
      shortName: shortName,
      reachable: reachable,
      partNumber: partNumber,
      softwareVersion: softwareVersion,
      mileageKm: mileageKm,
      longCodingHex: longCodingHex ?? this.longCodingHex,
      dtcs: dtcs ?? this.dtcs,
    );
  }

  Map<String, dynamic> toJson() => {
        'address': address,
        'name': name,
        'shortName': shortName,
        'reachable': reachable,
        'partNumber': partNumber,
        'softwareVersion': softwareVersion,
        'mileageKm': mileageKm,
        'longCodingHex': longCodingHex,
        'dtcs': dtcs.map((d) => d.toJson()).toList(),
      };

  factory ModuleScanResult.fromJson(Map<String, dynamic> json) {
    return ModuleScanResult(
      address: json['address'] as String? ?? '01',
      name: json['name'] as String? ?? '',
      shortName: json['shortName'] as String? ?? '',
      reachable: json['reachable'] as bool? ?? true,
      partNumber: json['partNumber'] as String?,
      softwareVersion: json['softwareVersion'] as String?,
      mileageKm: (json['mileageKm'] as num?)?.toInt(),
      longCodingHex: json['longCodingHex'] as String?,
      dtcs: (json['dtcs'] as List<dynamic>?)
              ?.map((e) => DtcEntry.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }
}

/// Ключевые VAG-специфичные параметры, извлекаемые по DID (`22 <DID>`).
class VagHealthMetrics {
  const VagHealthMetrics({
    required this.batteryVoltageV,
    required this.distanceSinceClearKm,
    required this.chainPhaseAngleDeg,
    required this.dsgClutch1RemainingPct,
    required this.dsgClutch2RemainingPct,
    required this.dsgOverheatCount,
    required this.injectorCorrectionMaxMg,
    this.dpfSootMassG,
    this.oilTempC = 92,
    this.dsgTempC = 78,
  });

  final double batteryVoltageV;

  /// Пробег с момента последнего сброса ошибок (OBD Mode 01 PID 31).
  final int distanceSinceClearKm;

  /// Угол фазорегулятора распредвала (TSI): норма 0..-3.5°, внимание -3.5..-4.5°, критично < -4.5°.
  final double chainPhaseAngleDeg;

  /// Остаток ресурса сцеплений DSG (K1 и K2), %.
  final int dsgClutch1RemainingPct;
  final int dsgClutch2RemainingPct;

  /// Количество зафиксированных перегревов DSG.
  final int dsgOverheatCount;

  /// Максимальная коррекция по форсункам (мг/цикл).
  final double injectorCorrectionMaxMg;

  /// Масса сажи в сажевом фильтре DPF (для дизелей TDI), г. Null для бензиновых.
  final double? dpfSootMassG;

  final int oilTempC;
  final int dsgTempC;

  Map<String, dynamic> toJson() => {
        'batteryVoltageV': batteryVoltageV,
        'distanceSinceClearKm': distanceSinceClearKm,
        'chainPhaseAngleDeg': chainPhaseAngleDeg,
        'dsgClutch1RemainingPct': dsgClutch1RemainingPct,
        'dsgClutch2RemainingPct': dsgClutch2RemainingPct,
        'dsgOverheatCount': dsgOverheatCount,
        'injectorCorrectionMaxMg': injectorCorrectionMaxMg,
        'dpfSootMassG': dpfSootMassG,
        'oilTempC': oilTempC,
        'dsgTempC': dsgTempC,
      };

  factory VagHealthMetrics.fromJson(Map<String, dynamic> json) {
    return VagHealthMetrics(
      batteryVoltageV: (json['batteryVoltageV'] as num?)?.toDouble() ?? 12.4,
      distanceSinceClearKm: (json['distanceSinceClearKm'] as num?)?.toInt() ?? 0,
      chainPhaseAngleDeg: (json['chainPhaseAngleDeg'] as num?)?.toDouble() ?? -1.5,
      dsgClutch1RemainingPct: (json['dsgClutch1RemainingPct'] as num?)?.toInt() ?? 80,
      dsgClutch2RemainingPct: (json['dsgClutch2RemainingPct'] as num?)?.toInt() ?? 80,
      dsgOverheatCount: (json['dsgOverheatCount'] as num?)?.toInt() ?? 0,
      injectorCorrectionMaxMg: (json['injectorCorrectionMaxMg'] as num?)?.toDouble() ?? 0.3,
      dpfSootMassG: (json['dpfSootMassG'] as num?)?.toDouble(),
      oilTempC: (json['oilTempC'] as num?)?.toInt() ?? 92,
      dsgTempC: (json['dsgTempC'] as num?)?.toInt() ?? 78,
    );
  }
}

/// Единый «Снимок автомобиля» (Vehicle Snapshot).
/// Все функции приложения работают поверх этого объекта.
class VehicleSnapshot {
  const VehicleSnapshot({
    required this.id,
    required this.timestamp,
    required this.vin,
    required this.vehicleLabel,
    required this.adapterName,
    required this.modules,
    required this.metrics,
    this.note,
  });

  final String id;
  final DateTime timestamp;
  final String vin;
  final String vehicleLabel;
  final String adapterName;
  final List<ModuleScanResult> modules;
  final VagHealthMetrics metrics;
  final String? note;

  /// Все ошибки со всех опрошенных блоков.
  List<DtcEntry> get allDtcs =>
      modules.expand((module) => module.dtcs).toList(growable: false);

  /// Пробеги, считанные из разных блоков (ключ = "17 Приборка", значение = км).
  Map<String, int> get mileagesByModule {
    final result = <String, int>{};
    for (final m in modules) {
      if (m.mileageKm != null) {
        result['${m.address} ${m.shortName}'] = m.mileageKm!;
      }
    }
    return result;
  }

  /// Пробег по приборной панели (блок 17), либо первый доступный.
  int get dashboardMileageKm {
    for (final m in modules) {
      if (m.address == '17' && m.mileageKm != null) return m.mileageKm!;
    }
    for (final m in modules) {
      if (m.mileageKm != null) return m.mileageKm!;
    }
    return 0;
  }

  /// Максимальный реальный пробег среди всех блоков.
  int get maxMileageKm {
    final vals = mileagesByModule.values;
    if (vals.isEmpty) return 0;
    return vals.reduce((a, b) => a > b ? a : b);
  }

  /// Карта кодировок по адресам блоков (для Time Machine и Long Coding Helper).
  Map<String, String> get codingsByModule {
    final result = <String, String>{};
    for (final m in modules) {
      if (m.longCodingHex != null && m.longCodingHex!.isNotEmpty) {
        result[m.address] = m.longCodingHex!;
      }
    }
    return result;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'vin': vin,
        'vehicleLabel': vehicleLabel,
        'adapterName': adapterName,
        'modules': modules.map((m) => m.toJson()).toList(),
        'metrics': metrics.toJson(),
        'note': note,
      };

  factory VehicleSnapshot.fromJson(Map<String, dynamic> json) {
    return VehicleSnapshot(
      id: json['id'] as String? ?? 'snap_0',
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
      vin: json['vin'] as String? ?? 'UNKNOWN',
      vehicleLabel: json['vehicleLabel'] as String? ?? 'VAG',
      adapterName: json['adapterName'] as String? ?? 'Adapter',
      modules: (json['modules'] as List<dynamic>?)
              ?.map((e) => ModuleScanResult.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      metrics: VagHealthMetrics.fromJson(
        (json['metrics'] as Map<String, dynamic>?) ?? const {},
      ),
      note: json['note'] as String?,
    );
  }
}
