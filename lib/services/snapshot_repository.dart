import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/ecu_module.dart';
import '../models/vehicle_snapshot.dart';
import '../transport/mock_vag_transport.dart';

/// Локальный репозиторий снимков авто по VIN с постоянным сохранением в SharedPreferences.
/// Хранит историю сканирований для Дневника здоровья, Гаража и Time Machine.
class SnapshotRepository {
  SnapshotRepository() {
    _seedDemoHistory();
  }

  static const String _storageKey = 'zhora_snapshots_v2';
  final Map<String, List<VehicleSnapshot>> _historyByVin = {};
  bool _loaded = false;

  Future<void> loadFromStorage() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      decoded.forEach((vin, listRaw) {
        final items = (listRaw as List<dynamic>)
            .map((e) => VehicleSnapshot.fromJson(e as Map<String, dynamic>))
            .toList();
        if (items.isNotEmpty) {
          _historyByVin[vin] = items;
        }
      });
    } catch (_) {
      // Если в хранилище старый/битый формат — оставляем демо-историю
    }
  }

  Future<void> _saveToStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = <String, dynamic>{};
      _historyByVin.forEach((vin, list) {
        // Ограничиваем до 25 последних снимков на VIN
        final trimmed = list.length > 25 ? list.sublist(list.length - 25) : list;
        payload[vin] = trimmed.map((s) => s.toJson()).toList();
      });
      await prefs.setString(_storageKey, jsonEncode(payload));
    } catch (_) {
      // Игнорируем сбой записи в окружении unit-тестов без мока плагина
    }
  }

  void addSnapshot(VehicleSnapshot snapshot) {
    final list = _historyByVin.putIfAbsent(snapshot.vin, () => []);
    // Не плодим дубликаты при перезагрузке страницы, если авто-скан совпадает с последним снимком
    if (list.isNotEmpty) {
      final last = list.last;
      final sameDay = last.timestamp.year == snapshot.timestamp.year &&
          last.timestamp.month == snapshot.timestamp.month &&
          last.timestamp.day == snapshot.timestamp.day;
      final sameState = last.allDtcs.length == snapshot.allDtcs.length &&
          last.codingsByModule['17'] == snapshot.codingsByModule['17'] &&
          last.codingsByModule['09'] == snapshot.codingsByModule['09'] &&
          last.codingsByModule['08'] == snapshot.codingsByModule['08'] &&
          last.codingsByModule['44'] == snapshot.codingsByModule['44'];
      if (sameDay && sameState && (snapshot.note == null || snapshot.note == 'Первичное сканирование')) {
        list[list.length - 1] = snapshot;
        _saveToStorage();
        return;
      }
    }
    list.add(snapshot);
    _saveToStorage();
  }

  List<VehicleSnapshot> historyForVin(String vin) {
    return List.unmodifiable(_historyByVin[vin] ?? const []);
  }

  VehicleSnapshot? latestForVin(String vin) {
    final list = _historyByVin[vin];
    if (list == null || list.isEmpty) return null;
    return list.last;
  }

  List<String> get knownVins => _historyByVin.keys.toList(growable: false);

  /// Все реальные снимки пользователя (без встроенных демо-точек `seed_`), для синхронизации в облако.
  List<VehicleSnapshot> get allUserSnapshots {
    final result = <VehicleSnapshot>[];
    for (final list in _historyByVin.values) {
      for (final s in list) {
        if (!s.id.startsWith('seed_')) {
          result.add(s);
        }
      }
    }
    return result;
  }

  /// Мягко объединяет снимки из облака Supabase с локальной историей (по ID, без дублей).
  Future<void> mergeFromCloud(List<VehicleSnapshot> remoteSnapshots) async {
    for (final remote in remoteSnapshots) {
      final list = _historyByVin.putIfAbsent(remote.vin, () => []);
      final exists = list.any((s) => s.id == remote.id);
      if (!exists) {
        list.add(remote);
        list.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      }
    }
    await _saveToStorage();
  }

  void _seedDemoHistory() {
    final now = DateTime.now();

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
        bcmCoding: '00001846C24100FB4BA44000B11C0728100A00000000',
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
        bcmCoding: '00001846C24100FB4BA44000B11C0728100A00000000',
        note: 'Плановое ТО',
      ),
    ];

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
        clusterCoding: '07A502082B80000801886A0110000000',
        bcmCoding: '00001846C24100FB4BA44000B11C0728100A00000000',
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
        clusterCoding: '07A502082B80000801886A0110000000',
        bcmCoding: '00001846C24100FB4BA44000B11C0728100A00000000',
        note: 'Осенняя проверка',
      ),
    ];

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
        clusterCoding: '07A502082B80000801886A0110000000',
        bcmCoding: '00001846C24100FB4BA44000B11C0728100A00000000',
        note: 'Автобэкап при первом подключении',
      ),
    ];

    _historyByVin[MockVagScenario.passatDieselDpf.vin] = [
      _buildHistoricalPoint(
        id: 'seed_passat_1',
        timestamp: now.subtract(const Duration(days: 200)),
        vin: MockVagScenario.passatDieselDpf.vin,
        label: MockVagScenario.passatDieselDpf.title,
        mileageKm: 198000,
        chainDeg: -1.5,
        clutch1Pct: 65,
        clutch2Pct: 68,
        overheats: 0,
        batteryV: 12.5,
        clusterCoding: '07A502082B80000801886A0110000000',
        bcmCoding: '00001846C24100FB4BA44000B11C0728100A00000000',
        dpfSootG: 26.4,
        note: 'Заводской бэкап (сажа 26.4 г)',
      ),
    ];

    _historyByVin[MockVagScenario.golfGtiBoostLeak.vin] = [
      _buildHistoricalPoint(
        id: 'seed_gti_1',
        timestamp: now.subtract(const Duration(days: 210)),
        vin: MockVagScenario.golfGtiBoostLeak.vin,
        label: MockVagScenario.golfGtiBoostLeak.title,
        mileageKm: 84200,
        chainDeg: -2.8,
        clutch1Pct: 72,
        clutch2Pct: 75,
        overheats: 0,
        batteryV: 12.6,
        clusterCoding: '07A502082B80000801886A0110000000',
        bcmCoding: '00001846C24100FB4BA44000B11C0728100A00000000',
        note: 'Автобэкап до Stage 1',
      ),
    ];

    _historyByVin[MockVagScenario.rapidMisfirePcv.vin] = [
      _buildHistoricalPoint(
        id: 'seed_rapid_1',
        timestamp: now.subtract(const Duration(days: 190)),
        vin: MockVagScenario.rapidMisfirePcv.vin,
        label: MockVagScenario.rapidMisfirePcv.title,
        mileageKm: 121500,
        chainDeg: -2.0,
        clutch1Pct: 78,
        clutch2Pct: 80,
        overheats: 0,
        batteryV: 12.5,
        clusterCoding: '07A502082B80000801886A0110000000',
        bcmCoding: '00001846C24100FB4BA44000B11C0728100A00000000',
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
    required String bcmCoding,
    required String note,
    double? dpfSootG,
  }) {
    final clusterDef = VagEcuCatalog.byAddress('17')!;
    final bcmDef = VagEcuCatalog.byAddress('09')!;
    final engineDef = VagEcuCatalog.byAddress('01')!;
    final climateDef = VagEcuCatalog.byAddress('08')!;
    final steeringDef = VagEcuCatalog.byAddress('44')!;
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
          address: bcmDef.address,
          name: bcmDef.name,
          shortName: bcmDef.shortName,
          reachable: true,
          longCodingHex: bcmCoding,
        ),
        ModuleScanResult(
          address: clusterDef.address,
          name: clusterDef.name,
          shortName: clusterDef.shortName,
          reachable: true,
          mileageKm: mileageKm,
          longCodingHex: clusterCoding,
        ),
        ModuleScanResult(
          address: climateDef.address,
          name: climateDef.name,
          shortName: climateDef.shortName,
          reachable: true,
          longCodingHex: '00020004200100011005004000101000',
        ),
        ModuleScanResult(
          address: steeringDef.address,
          name: steeringDef.name,
          shortName: steeringDef.shortName,
          reachable: true,
          longCodingHex: '01070001',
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
        dpfSootMassG: dpfSootG,
      ),
      note: note,
    );
  }
}
