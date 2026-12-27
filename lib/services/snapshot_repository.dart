import '../models/ecu_module.dart';
import '../models/vehicle_snapshot.dart';
import '../transport/mock_vag_transport.dart';

/// Локальный репозиторий снимков авто по VIN.
/// Хранит историю сканирований для Дневника здоровья и Time Machine.
/// (В продакшене поверх этого слоя подключается SQLite / Drift.)
class SnapshotRepository {
  SnapshotRepository() {
    _seedDemoHistory();
  }

  final Map<String, List<VehicleSnapshot>> _historyByVin = {};

  void addSnapshot(VehicleSnapshot snapshot) {
    final list = _historyByVin.putIfAbsent(snapshot.vin, () => []);
    list.add(snapshot);
  }

  List<VehicleSnapshot> historyForVin(String vin) {
    return List.unmodifiable(_historyByVin[vin] ?? const []);
  }

  VehicleSnapshot? latestForVin(String vin) {
    final list = _historyByVin[vin];
    if (list == null || list.isEmpty) return null;
    return list.last;
  }

  /// Заполняет реалистичную историю прошлых сканирований для демонстрации
  /// графиков деградации в «Дневнике здоровья» и бэкапов в «Time Machine».
  void _seedDemoHistory() {
    final now = DateTime.now();

    // История для VW Tiguan (показывает, как постепенно тянулась цепь и садилось сцепление)
    _historyByVin[MockVagScenario.rolledBackTiguan.vin] = [
      _buildHistoricalPoint(
        id: 'seed_tiguan_1',
        timestamp: now.subtract(const Duration(days: 320)),
        vin: MockVagScenario.rolledBackTiguan.vin,
        label: MockVagScenario.rolledBackTiguan.title,
        mileageKm: 152000,
        chainDeg: -2.9,
        clutch1Pct: 54,
        clutch2Pct: 60,
        overheats: 1,
        batteryV: 12.5,
        clusterCoding: '07A502082B80000801886A0110000000',
        note: 'Автобэкап при первом подключении (Заводская кодировка)',
      ),
      _buildHistoricalPoint(
        id: 'seed_tiguan_2',
        timestamp: now.subtract(const Duration(days: 170)),
        vin: MockVagScenario.rolledBackTiguan.vin,
        label: MockVagScenario.rolledBackTiguan.title,
        mileageKm: 165400,
        chainDeg: -3.9,
        clutch1Pct: 45,
        clutch2Pct: 51,
        overheats: 2,
        batteryV: 12.2,
        clusterCoding: '07A502082B80000801886A0110000000',
        note: 'Плановое ТО',
      ),
    ];

    // История для Skoda Octavia A7
    _historyByVin[MockVagScenario.weakBatteryOctavia.vin] = [
      _buildHistoricalPoint(
        id: 'seed_octavia_1',
        timestamp: now.subtract(const Duration(days: 280)),
        vin: MockVagScenario.weakBatteryOctavia.vin,
        label: MockVagScenario.weakBatteryOctavia.title,
        mileageKm: 94200,
        chainDeg: -1.6,
        clutch1Pct: 76,
        clutch2Pct: 79,
        overheats: 0,
        batteryV: 12.5,
        clusterCoding: '07A400082B80000801882A0110000000',
        note: 'Автобэкап при первом подключении',
      ),
      _buildHistoricalPoint(
        id: 'seed_octavia_2',
        timestamp: now.subtract(const Duration(days: 120)),
        vin: MockVagScenario.weakBatteryOctavia.vin,
        label: MockVagScenario.weakBatteryOctavia.title,
        mileageKm: 103800,
        chainDeg: -1.9,
        clutch1Pct: 72,
        clutch2Pct: 75,
        overheats: 0,
        batteryV: 12.1,
        clusterCoding: '07A400082B80000801882A0110000000',
        note: 'Осенняя проверка',
      ),
    ];

    // История для Audi A4 B9
    _historyByVin[MockVagScenario.cleanAudiA4.vin] = [
      _buildHistoricalPoint(
        id: 'seed_audi_1',
        timestamp: now.subtract(const Duration(days: 240)),
        vin: MockVagScenario.cleanAudiA4.vin,
        label: MockVagScenario.cleanAudiA4.title,
        mileageKm: 49800,
        chainDeg: -1.1,
        clutch1Pct: 91,
        clutch2Pct: 93,
        overheats: 0,
        batteryV: 12.7,
        clusterCoding: '04A501C06880000801A0696010000000',
        note: 'Автобэкап при первом подключении',
      ),
    ];
  }

  VehicleSnapshot _buildHistoricalPoint({
    required String id,
    required DateTime timestamp,
    required String vin,
    required String label,
    required int mileageKm,
    required double chainDeg,
    required int clutch1Pct,
    required int clutch2Pct,
    required int overheats,
    required double batteryV,
    required String clusterCoding,
    required String note,
  }) {
    final clusterDef = VagEcuCatalog.byAddress('17')!;
    final engineDef = VagEcuCatalog.byAddress('01')!;
    return VehicleSnapshot(
      id: id,
      timestamp: timestamp,
      vin: vin,
      vehicleLabel: label,
      adapterName: 'Vgate vLinker MC+ [Архив]',
      modules: [
        ModuleScanResult(
          address: engineDef.address,
          name: engineDef.name,
          shortName: engineDef.shortName,
          reachable: true,
          mileageKm: mileageKm,
        ),
        ModuleScanResult(
          address: clusterDef.address,
          name: clusterDef.name,
          shortName: clusterDef.shortName,
          reachable: true,
          mileageKm: mileageKm,
          longCodingHex: clusterCoding,
        ),
      ],
      metrics: VagHealthMetrics(
        batteryVoltageV: batteryV,
        distanceSinceClearKm: 12000,
        chainPhaseAngleDeg: chainDeg,
        dsgClutch1RemainingPct: clutch1Pct,
        dsgClutch2RemainingPct: clutch2Pct,
        dsgOverheatCount: overheats,
        injectorCorrectionMaxMg: 0.3,
      ),
      note: note,
    );
  }
}
