import '../models/dtc_entry.dart';
import '../models/ecu_module.dart';
import '../models/vehicle_snapshot.dart';
import 'elm327_adapter.dart';
import 'vag_dtc_dictionary.dart';

typedef ScanProgressCallback = void Function(
  int currentIndex,
  int totalModules,
  String statusMessage,
);

/// Один мгновенный кадр живых датчиков VAG (Live Data).
class LiveTelemetryFrame {
  const LiveTelemetryFrame({
    required this.timestamp,
    required this.rpm,
    required this.speedKmh,
    required this.actualBoostBar,
    required this.targetBoostBar,
    required this.fuelRailBar,
    required this.oilTempC,
    required this.dsgTempC,
    required this.batteryVoltageV,
    required this.ignitionRetardCyl,
  });

  final DateTime timestamp;
  final int rpm;
  final int speedKmh;

  /// Избыточный наддув (бар относительно атмосферы 1.0 бар; отрицательные = разрежение).
  final double actualBoostBar;
  final double targetBoostBar;
  final int fuelRailBar;
  final int oilTempC;
  final int dsgTempC;
  final double batteryVoltageV;

  /// Откаты угла опережения зажигания по 4 цилиндрам (в градусах, например -3.0°).
  final List<double> ignitionRetardCyl;
}

/// Клиент протокола VAG UDS (ISO 14229 поверх ISO-TP).
/// Выполняет Auto-Scan, собирает VehicleSnapshot, читает Live Data, сбрасывает ошибки и пишет кодировки.
class VagUdsClient {
  VagUdsClient(this.adapter);

  final Elm327Adapter adapter;

  /// Выполняет полный Auto-Scan всех 10 блоков VAG и возвращает единый [VehicleSnapshot].
  Future<VehicleSnapshot> runAutoScan({
    required String vehicleLabel,
    ScanProgressCallback? onProgress,
    String? note,
  }) async {
    final modules = VagEcuCatalog.standardModules;
    onProgress?.call(0, modules.length, 'Инициализация адаптера ELM327/STN...');
    await adapter.initializeForVagCan();

    final batteryV = await adapter.readBatteryVoltage();

    // Читаем OBD-II Mode 01 PID 31 — пробег с момента последнего сброса ошибок
    await adapter.selectCanModule(txId: '7E0', rxId: '7E8');
    final distSinceClearKm = await _readDistanceSinceClear();

    String vin = 'UNKNOWN_VIN';
    double chainPhaseAngleDeg = -1.5;
    double injectorCorrMg = 0.3;
    int clutch1Pct = 80;
    int clutch2Pct = 80;
    int dsgOverheats = 0;
    double? dpfSootMassG;
    int oilTempC = 92;
    int dsgTempC = 78;

    final scannedModules = <ModuleScanResult>[];

    for (var i = 0; i < modules.length; i++) {
      final def = modules[i];
      onProgress?.call(
        i + 1,
        modules.length,
        'Опрос блока ${def.address} — ${def.shortName} (${def.txId}/${def.rxId})...',
      );

      await adapter.selectCanModule(txId: def.txId, rxId: def.rxId);

      // 1. Вход в расширенную диагностическую сессию (UDS 10 03)
      final sessionResp = await adapter.sendHexBytes('10 03');
      final reachable = sessionResp.isNotEmpty && sessionResp.first == 0x50;
      if (!reachable) {
        scannedModules.add(
          ModuleScanResult(
            address: def.address,
            name: def.name,
            shortName: def.shortName,
            reachable: false,
          ),
        );
        continue;
      }

      // 2. Идентификация блока (VIN, номер детали, версия ПО)
      if (def.address == '01' || def.address == '17') {
        final readVin = await _readAsciiDid('F1 90');
        if (readVin != null && readVin.length >= 10) {
          vin = readVin;
        }
      }
      final partNumber = await _readAsciiDid('F1 87');
      final swVersion = await _readAsciiDid('F1 89');

      // 3. Пробег из конкретного блока (для сверки скрутки)
      int? mileageKm;
      if (def.supportsMileage) {
        mileageKm = await _readUint24Did('22 03');
      }

      // 4. Длинное кодирование (для Time Machine и Long Coding Helper)
      String? codingHex;
      if (def.supportsCoding) {
        codingHex = await _readRawHexDid('06 00');
      }

      // 5. Специфичные VAG-метрики здоровья
      if (def.address == '01') {
        final chainRaw = await _readInt16Did('10 14');
        if (chainRaw != null) chainPhaseAngleDeg = chainRaw / 100.0;

        final injRaw = await _readUint16Did('10 20');
        if (injRaw != null) injectorCorrMg = injRaw / 100.0;

        final temps = await _readDidPayload('10 33');
        if (temps != null && temps.length >= 2) {
          oilTempC = temps[0] - 40;
          dsgTempC = temps[1] - 40;
        }

        final sootRaw = await _readUint16Did('10 40');
        if (sootRaw != null) dpfSootMassG = sootRaw / 10.0;
      } else if (def.address == '02') {
        final dsgData = await _readDidPayload('20 41');
        if (dsgData != null && dsgData.length >= 3) {
          clutch1Pct = dsgData[0];
          clutch2Pct = dsgData[1];
          dsgOverheats = dsgData[2];
        }
      }

      // 6. Чтение ошибок (UDS 19 02 FF) + Freeze Frame (UDS 19 04)
      final dtcs = await _readDtcsWithFreezeFrames(def);

      scannedModules.add(
        ModuleScanResult(
          address: def.address,
          name: def.name,
          shortName: def.shortName,
          reachable: true,
          partNumber: partNumber,
          softwareVersion: swVersion,
          mileageKm: mileageKm,
          longCodingHex: codingHex,
          dtcs: dtcs,
        ),
      );
    }

    final now = DateTime.now();
    return VehicleSnapshot(
      id: 'snap_${now.millisecondsSinceEpoch}',
      timestamp: now,
      vin: vin,
      vehicleLabel: vehicleLabel,
      adapterName: adapter.adapterVersion,
      modules: scannedModules,
      metrics: VagHealthMetrics(
        batteryVoltageV: batteryV,
        distanceSinceClearKm: distSinceClearKm,
        chainPhaseAngleDeg: chainPhaseAngleDeg,
        dsgClutch1RemainingPct: clutch1Pct,
        dsgClutch2RemainingPct: clutch2Pct,
        dsgOverheatCount: dsgOverheats,
        injectorCorrectionMaxMg: injectorCorrMg,
        dpfSootMassG: dpfSootMassG,
        oilTempC: oilTempC,
        dsgTempC: dsgTempC,
      ),
      note: note,
    );
  }

  /// Читает один живой кадр телеметрии (Live Data) из блока двигателя `01`.
  Future<LiveTelemetryFrame> readLiveTelemetryFrame() async {
    if (!adapter.transport.isConnected) {
      await adapter.initializeForVagCan();
    }
    await adapter.selectCanModule(txId: '7E0', rxId: '7E8');

    final rpmBytes = await adapter.sendHexBytes('01 0C');
    final rpm = (rpmBytes.length >= 4 && rpmBytes[0] == 0x41 && rpmBytes[1] == 0x0C)
        ? (((rpmBytes[2] << 8) | rpmBytes[3]) / 4).round()
        : 800;

    final spdBytes = await adapter.sendHexBytes('01 0D');
    final speedKmh = (spdBytes.length >= 3 && spdBytes[0] == 0x41 && spdBytes[1] == 0x0D)
        ? spdBytes[2]
        : 0;

    final mapBytes = await adapter.sendHexBytes('01 0B');
    final actualKpa = (mapBytes.length >= 3 && mapBytes[0] == 0x41 && mapBytes[1] == 0x0B)
        ? mapBytes[2]
        : 100;

    final targetKpa = await _readUint16Did('10 30') ?? actualKpa;
    final railBar = await _readUint16Did('10 32') ?? 45;
    final retardPayload = await _readDidPayload('10 31');
    final retard = (retardPayload != null && retardPayload.length >= 4)
        ? [
            -(retardPayload[0] / 10.0),
            -(retardPayload[1] / 10.0),
            -(retardPayload[2] / 10.0),
            -(retardPayload[3] / 10.0),
          ]
        : const [0.0, 0.0, 0.0, 0.0];

    final temps = await _readDidPayload('10 33');
    final oilC = (temps != null && temps.length >= 2) ? temps[0] - 40 : 92;
    final dsgC = (temps != null && temps.length >= 2) ? temps[1] - 40 : 78;
    final volt = await adapter.readBatteryVoltage();

    return LiveTelemetryFrame(
      timestamp: DateTime.now(),
      rpm: rpm,
      speedKmh: speedKmh,
      actualBoostBar: (actualKpa - 100) / 100.0,
      targetBoostBar: (targetKpa - 100) / 100.0,
      fuelRailBar: railBar,
      oilTempC: oilC,
      dsgTempC: dsgC,
      batteryVoltageV: volt,
      ignitionRetardCyl: retard,
    );
  }

  /// Сбрасывает ошибки во всех блоках (`UDS 14 FF FF FF`).
  Future<int> clearAllDtcs() async {
    var clearedModules = 0;
    for (final def in VagEcuCatalog.standardModules) {
      await adapter.selectCanModule(txId: def.txId, rxId: def.rxId);
      final resp = await adapter.sendHexBytes('14 FF FF FF');
      if (resp.isNotEmpty && resp.first == 0x54) {
        clearedModules++;
      }
    }
    return clearedModules;
  }

  /// Записывает длинное кодирование в указанный блок (`UDS 2E 06 00 <hex>`).
  Future<bool> writeLongCoding({
    required String ecuAddress,
    required String codingHex,
  }) async {
    final def = VagEcuCatalog.byAddress(ecuAddress);
    if (def == null) return false;
    final clean = codingHex.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (clean.isEmpty || clean.length % 2 != 0) return false;

    await adapter.selectCanModule(txId: def.txId, rxId: def.rxId);
    await adapter.sendHexBytes('10 03');

    final spaced = _spaceHex(clean);
    final resp = await adapter.sendHexBytes('2E 06 00 $spaced');
    return resp.length >= 3 &&
        resp[0] == 0x6E &&
        resp[1] == 0x06 &&
        resp[2] == 0x00;
  }

  Future<int> _readDistanceSinceClear() async {
    final bytes = await adapter.sendHexBytes('01 31');
    if (bytes.length >= 4 && bytes[0] == 0x41 && bytes[1] == 0x31) {
      return (bytes[2] << 8) | bytes[3];
    }
    return 0;
  }

  Future<List<int>?> _readDidPayload(String didSpaced) async {
    final bytes = await adapter.sendHexBytes('22 $didSpaced');
    if (bytes.length > 3 && bytes[0] == 0x62) {
      return bytes.sublist(3);
    }
    return null;
  }

  Future<String?> _readAsciiDid(String didSpaced) async {
    final payload = await _readDidPayload(didSpaced);
    if (payload == null) return null;
    return String.fromCharCodes(payload.where((b) => b >= 32 && b <= 126)).trim();
  }

  Future<String?> _readRawHexDid(String didSpaced) async {
    final payload = await _readDidPayload(didSpaced);
    if (payload == null) return null;
    return payload
        .map((b) => b.toRadixString(16).toUpperCase().padLeft(2, '0'))
        .join();
  }

  Future<int?> _readUint24Did(String didSpaced) async {
    final payload = await _readDidPayload(didSpaced);
    if (payload == null || payload.length < 3) return null;
    return (payload[0] << 16) | (payload[1] << 8) | payload[2];
  }

  Future<int?> _readUint16Did(String didSpaced) async {
    final payload = await _readDidPayload(didSpaced);
    if (payload == null || payload.length < 2) return null;
    return (payload[0] << 8) | payload[1];
  }

  Future<int?> _readInt16Did(String didSpaced) async {
    final u16 = await _readUint16Did(didSpaced);
    if (u16 == null) return null;
    return u16 >= 0x8000 ? u16 - 0x10000 : u16;
  }

  Future<List<DtcEntry>> _readDtcsWithFreezeFrames(VagEcuDefinition def) async {
    final bytes = await adapter.sendHexBytes('19 02 FF');
    if (bytes.length < 3 || bytes[0] != 0x59 || bytes[1] != 0x02) {
      return const [];
    }

    final result = <DtcEntry>[];
    for (var i = 3; i + 3 < bytes.length; i += 4) {
      final b0 = bytes[i];
      final b1 = bytes[i + 1];
      final b2 = bytes[i + 2];
      final status = bytes[i + 3];

      final rawHex = '${_h2(b0)}${_h2(b1)}${_h2(b2)}';
      final stdCode = VagDtcDictionary.decodeStandardCode(b0, b1);
      final info = VagDtcDictionary.lookup(stdCode);

      final ff = await _readFreezeFrame(b0, b1, b2);

      result.add(
        DtcEntry(
          ecuAddress: def.address,
          ecuName: def.shortName,
          code: stdCode,
          rawUdsHex: rawHex,
          statusByte: status,
          title: info.title,
          description: info.description,
          severity: info.severity,
          possibleCauses: info.possibleCauses,
          estimatedRepairRub: info.estimatedRepairRub,
          freezeFrame: ff,
        ),
      );
    }
    return result;
  }

  Future<FreezeFrameData?> _readFreezeFrame(int b0, int b1, int b2) async {
    final resp = await adapter.sendHexBytes('19 04 ${_h2(b0)} ${_h2(b1)} ${_h2(b2)} FF');
    if (resp.length >= 13 && resp[0] == 0x59 && resp[1] == 0x04) {
      final km = (resp[6] << 16) | (resp[7] << 8) | resp[8];
      final voltage = resp[9] / 10.0;
      final rpm = (resp[10] << 8) | resp[11];
      final tempC = resp[12] - 40;
      return FreezeFrameData(
        mileageKm: km,
        voltageV: voltage,
        engineRpm: rpm,
        coolantTempC: tempC,
      );
    }
    return null;
  }

  static String _h2(int v) => (v & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0');

  static String _spaceHex(String compact) {
    final parts = <String>[];
    for (var i = 0; i < compact.length; i += 2) {
      parts.add(compact.substring(i, i + 2));
    }
    return parts.join(' ');
  }
}
