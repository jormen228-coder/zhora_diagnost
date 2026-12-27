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
}

/// Единый «Снимок автомобиля» (Vehicle Snapshot).
/// Все 4 функции приложения (Auto-Scan, Первопричина, Подборщик, Здоровье, Time Machine)
/// работают поверх этого объекта.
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

  /// Карта кодировок по адресам блоков (для Time Machine).
  Map<String, String> get codingsByModule {
    final result = <String, String>{};
    for (final m in modules) {
      if (m.longCodingHex != null && m.longCodingHex!.isNotEmpty) {
        result[m.address] = m.longCodingHex!;
      }
    }
    return result;
  }
}
