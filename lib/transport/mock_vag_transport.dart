import 'dart:math' as math;

import 'adapter_transport.dart';

/// Доступные демонстрационные профили автомобилей VAG (6 реалистичных сценариев).
enum MockVagScenario {
  rolledBackTiguan(
    id: 'tiguan_suspicious',
    title: 'VW Tiguan 2.0 TSI (MQB) — «Подозрительный с Авито»',
    subtitle: 'Скручен пробег (89k vs 178k), свежий сброс (4 км), цепь -5.2°, DSG P17BF, АКБ',
    vin: 'WVGZZZ5NZJW842109',
    isDiesel: false,
  ),
  weakBatteryOctavia(
    id: 'octavia_battery',
    title: 'Skoda Octavia A7 1.4 TSI — «Каскад от севшего АКБ»',
    subtitle: 'Честный пробег 112k, 6 ошибок в 5 блоках — но все вызваны просадкой до 9.6V',
    vin: 'XW8AC6NE8JH019452',
    isDiesel: false,
  ),
  cleanAudiA4(
    id: 'audi_clean',
    title: 'Audi A4 B9 2.0 TFSI — «Ухоженный экземпляр»',
    subtitle: 'Честный пробег 64k, ошибок нет, цепь и DSG в отличном состоянии',
    vin: 'WAUZZZF49JA104877',
    isDiesel: false,
  ),
  passatDieselDpf(
    id: 'passat_tdi_dpf',
    title: 'VW Passat B8 2.0 TDI — «Забитый сажевый DPF + EGR»',
    subtitle: 'Пробег 214k, ошибки P2002 / P2463 / P0401, сажа 46.8 г, Haldex C1112',
    vin: 'WVWZZZ3CZJE118340',
    isDiesel: true,
  ),
  golfGtiBoostLeak(
    id: 'golf_gti_boost',
    title: 'VW Golf 7 GTI Stage 1 — «Недодув турбины P0299»',
    subtitle: 'Пробег 98k, недодув P0299 + клапан N249 P2261, видны потери буста в Live Data',
    vin: 'WVWZZZAUZHW245901',
    isDiesel: false,
  ),
  rapidMisfirePcv(
    id: 'rapid_misfire_pcv',
    title: 'Skoda Rapid 1.6 MPI — «Троит 3-й цилиндр + подсос ВКГ»',
    subtitle: 'Пробег 135k, P0300 / P0303 (катушка/свеча) + P0171 / P0507 (мембрана ВКГ)',
    vin: 'XW8AG6NH5JK109822',
    isDiesel: false,
  );

  const MockVagScenario({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.vin,
    required this.isDiesel,
  });

  final String id;
  final String title;
  final String subtitle;
  final String vin;
  final bool isDiesel;
}

class _MockDtcRecord {
  const _MockDtcRecord({
    required this.rawUdsHex,
    required this.statusByte,
    required this.mileageKm,
    required this.voltageDeciV,
    required this.rpm,
    required this.coolantC,
  });

  final String rawUdsHex;
  final int statusByte;
  final int mileageKm;
  final int voltageDeciV;
  final int rpm;
  final int coolantC;
}

class _MockEcuState {
  _MockEcuState({
    required this.partNumber,
    required this.swVersion,
    this.mileageKm,
    required this.codingHex,
    required this.dtcs,
  });

  final String partNumber;
  final String swVersion;
  final int? mileageKm;
  String codingHex;
  final List<_MockDtcRecord> dtcs;
}

/// Честный программный эмулятор адаптера Vgate vLinker (ELM327/STN) + шины CAN/UDS автомобиля VAG.
/// Поддерживает 10 блоков VAG, 6 сценариев авто, реальные UDS HEX-команды и живые Live Data PID.
class MockVagTransport implements AdapterTransport {
  MockVagTransport({
    MockVagScenario scenario = MockVagScenario.rolledBackTiguan,
    this.multiFrameMode = true,
  }) : _scenario = scenario {
    _loadScenario(scenario);
  }

  /// Включает реалистичную отдачу длинных UDS-ответов (VIN, кодировка, ошибки)
  /// в многопакетном формате ELM327 ISO-TP (`014\n0: ...\n1: ...\n2: ...`).
  final bool multiFrameMode;

  MockVagScenario _scenario;
  bool _connected = false;
  String _activeTxHeader = '7E0';
  final List<TransportLogEntry> _logs = [];
  int _liveTick = 0;
  final Map<String, List<int>> _pendingSeeds = {};
  final Set<String> _unlockedModules = {};

  late String _vin;
  late double _batteryVoltageV;
  late int _distanceSinceClearKm;
  late double _chainAngleDeg;
  late int _clutch1Pct;
  late int _clutch2Pct;
  late int _dsgOverheats;
  late double _injectorCorrMg;
  double? _dpfSootMassG;
  late Map<String, _MockEcuState> _ecusByTxId;

  MockVagScenario get scenario => _scenario;

  void setScenario(MockVagScenario newScenario) {
    _scenario = newScenario;
    _liveTick = 0;
    _loadScenario(newScenario);
  }

  @override
  String get name => 'Vgate vLinker MC+ [Эмулятор VAG]';

  @override
  bool get isConnected => _connected;

  @override
  List<TransportLogEntry> get logs => List.unmodifiable(_logs);

  @override
  void clearLogs() => _logs.clear();

  @override
  Future<void> connect() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    _connected = true;
    _log('RX', 'CONNECTED (${_scenario.title})');
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    _log('RX', 'DISCONNECTED');
  }

  @override
  Future<String> sendCommand(String command) async {
    if (!_connected) {
      throw StateError('Адаптер не подключён');
    }
    final clean = command.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    _log('TX', clean);

    await Future<void>.delayed(const Duration(milliseconds: 12));

    final response = _processCommand(clean);
    _log('RX', response);
    return response;
  }

  String _processCommand(String cmd) {
    if (cmd == 'ATZ') return 'ELM327 v2.3 (STN2255 vLinker MC+)';
    if (cmd == 'ATE0' ||
        cmd == 'ATL0' ||
        cmd == 'ATS0' ||
        cmd == 'ATS1' ||
        cmd == 'ATH0' ||
        cmd == 'ATAL' ||
        cmd == 'ATCAF1' ||
        cmd.startsWith('ATFC') ||
        cmd.startsWith('ATSP') ||
        cmd.startsWith('ATCRA') ||
        cmd.startsWith('ATST')) {
      return 'OK';
    }
    if (cmd == 'ATRV') {
      return '${_batteryVoltageV.toStringAsFixed(1)}V';
    }
    if (cmd.startsWith('ATSH')) {
      _activeTxHeader = cmd.replaceFirst('ATSH', '').trim();
      return 'OK';
    }

    // --- Стандартные OBD-II Mode 01 PIDs ---
    if (cmd == '01 31') {
      final hi = (_distanceSinceClearKm >> 8) & 0xFF;
      final lo = _distanceSinceClearKm & 0xFF;
      return '41 31 ${_hex2(hi)} ${_hex2(lo)}';
    }
    if (cmd == '01 0C') {
      // RPM = ((A*256)+B)/4 — имитируем волну разгона
      _liveTick++;
      final wave = (math.sin(_liveTick * 0.25) + 1) / 2; // 0..1
      final rpm = (820 + wave * 3650).round();
      final raw = rpm * 4;
      return '41 0C ${_hex2((raw >> 8) & 0xFF)} ${_hex2(raw & 0xFF)}';
    }
    if (cmd == '01 0D') {
      final wave = (math.sin(_liveTick * 0.25) + 1) / 2;
      final speed = (wave * 112).round().clamp(0, 255);
      return '41 0D ${_hex2(speed)}';
    }
    if (cmd == '01 0B') {
      // Фактическое абсолютное давление впуска (кПа, 100 = атмосфера)
      final wave = (math.sin(_liveTick * 0.25) + 1) / 2;
      final boostLeak = _scenario == MockVagScenario.golfGtiBoostLeak;
      final maxKpa = boostLeak ? 168.0 : 215.0; // На GTI с P0299 недодув!
      final kpa = (98 + wave * (maxKpa - 98)).round().clamp(0, 255);
      return '41 0B ${_hex2(kpa)}';
    }

    // --- UDS запросы к текущему выбранному блоку (_activeTxHeader) ---
    final ecu = _ecusByTxId[_activeTxHeader];
    if (ecu == null) {
      return 'NO DATA';
    }

    if (cmd == '10 03') {
      return '50 03 00 32 01 F4';
    }

    if (cmd.startsWith('19 02')) {
      final parts = <String>['59', '02', 'FF'];
      for (final d in ecu.dtcs) {
        parts.add(d.rawUdsHex.substring(0, 2));
        parts.add(d.rawUdsHex.substring(2, 4));
        parts.add(d.rawUdsHex.substring(4, 6));
        parts.add(_hex2(d.statusByte));
      }
      return _maybeWrapIsoTp(parts);
    }

    // --- UDS Security Access (27 <level> / 27 <level+1> <4-byte key>) ---
    if (cmd.startsWith('27 ')) {
      final tokens = cmd.split(' ');
      if (tokens.length >= 2) {
        final subFn = int.tryParse(tokens[1], radix: 16) ?? 0;
        if (subFn.isOdd) {
          // Request Seed -> возвращаем 4-байтный seed
          const seed = [0x4A, 0x9C, 0x12, 0xF0];
          _pendingSeeds[_activeTxHeader] = seed;
          return '67 ${_hex2(subFn)} ${seed.map(_hex2).join(' ')}';
        } else if (tokens.length >= 6) {
          // Send Key -> сверяем ключ с ожидаемым для текущего блока
          final seed = _pendingSeeds[_activeTxHeader];
          if (seed == null) return '7F 27 24'; // RequestSequenceError
          final provided = [
            int.parse(tokens[2], radix: 16),
            int.parse(tokens[3], radix: 16),
            int.parse(tokens[4], radix: 16),
            int.parse(tokens[5], radix: 16),
          ];
          final ecuAddr = _txToAddress(_activeTxHeader);
          final pin = _defaultPinForAddress(ecuAddr);
          final expected = _computeSeedKey(seed, pin);
          final ok = expected.length == 4 &&
              provided[0] == expected[0] &&
              provided[1] == expected[1] &&
              provided[2] == expected[2] &&
              provided[3] == expected[3];
          if (ok) {
            _unlockedModules.add(_activeTxHeader);
            return '67 ${_hex2(subFn)}';
          }
          return '7F 27 35'; // InvalidKey
        }
      }
      return '7F 27 13';
    }

    if (cmd.startsWith('19 04')) {
      final tokens = cmd.split(' ');
      if (tokens.length >= 5) {
        final targetHex = '${tokens[2]}${tokens[3]}${tokens[4]}';
        for (final d in ecu.dtcs) {
          if (d.rawUdsHex == targetHex) {
            final km0 = (d.mileageKm >> 16) & 0xFF;
            final km1 = (d.mileageKm >> 8) & 0xFF;
            final km2 = d.mileageKm & 0xFF;
            final rpmHi = (d.rpm >> 8) & 0xFF;
            final rpmLo = d.rpm & 0xFF;
            final tempByte = (d.coolantC + 40).clamp(0, 255);
            return '59 04 ${tokens[2]} ${tokens[3]} ${tokens[4]} 01 '
                '${_hex2(km0)} ${_hex2(km1)} ${_hex2(km2)} '
                '${_hex2(d.voltageDeciV)} '
                '${_hex2(rpmHi)} ${_hex2(rpmLo)} '
                '${_hex2(tempByte)}';
          }
        }
      }
      return '7F 19 31';
    }

    if (cmd == '14 FF FF FF') {
      ecu.dtcs.clear();
      _distanceSinceClearKm = 0;
      return '54';
    }

    if (cmd.startsWith('22 ')) {
      final did = cmd.substring(3).replaceAll(' ', '');
      switch (did) {
        case 'F190':
          return _maybeWrapIsoTp(['62', 'F1', '90', ..._asciiToHex(_vin).split(' ')]);
        case 'F187':
          return _maybeWrapIsoTp(['62', 'F1', '87', ..._asciiToHex(ecu.partNumber).split(' ')]);
        case 'F189':
          return _maybeWrapIsoTp(['62', 'F1', '89', ..._asciiToHex(ecu.swVersion).split(' ')]);
        case '0600':
          return _maybeWrapIsoTp(['62', '06', '00', ..._formatSpacedHex(ecu.codingHex).split(' ')]);
        case '2203':
          if (ecu.mileageKm == null) return '7F 22 31';
          final km = ecu.mileageKm!;
          return '62 22 03 ${_hex2((km >> 16) & 0xFF)} ${_hex2((km >> 8) & 0xFF)} ${_hex2(km & 0xFF)}';
        case '1014':
          if (_activeTxHeader != '7E0') return '7F 22 31';
          final scaled = (_chainAngleDeg * 100).round() & 0xFFFF;
          return '62 10 14 ${_hex2((scaled >> 8) & 0xFF)} ${_hex2(scaled & 0xFF)}';
        case '1020':
          if (_activeTxHeader != '7E0') return '7F 22 31';
          final scaled = (_injectorCorrMg * 100).round();
          return '62 10 20 ${_hex2((scaled >> 8) & 0xFF)} ${_hex2(scaled & 0xFF)}';
        case '1030': // Запрошенный наддув турбины (кПа, uint16)
          if (_activeTxHeader != '7E0') return '7F 22 31';
          final wave = (math.sin(_liveTick * 0.25) + 1) / 2;
          final targetMax = _scenario == MockVagScenario.golfGtiBoostLeak ? 235.0 : 218.0;
          final kpa = (100 + wave * (targetMax - 100)).round();
          return '62 10 30 ${_hex2((kpa >> 8) & 0xFF)} ${_hex2(kpa & 0xFF)}';
        case '1031': // Откаты зажигания по 4 цилиндрам (десятые доли градуса: 30 => -3.0°)
          if (_activeTxHeader != '7E0') return '7F 22 31';
          final wave = (math.sin(_liveTick * 0.25) + 1) / 2;
          if (_scenario == MockVagScenario.golfGtiBoostLeak) {
            final c1 = (wave * 38).round();
            final c2 = (wave * 45).round();
            final c3 = (wave * 60).round();
            final c4 = (wave * 30).round();
            return '62 10 31 ${_hex2(c1)} ${_hex2(c2)} ${_hex2(c3)} ${_hex2(c4)}';
          } else if (_scenario == MockVagScenario.rapidMisfirePcv) {
            final c3 = (22 + wave * 35).round();
            return '62 10 31 00 04 ${_hex2(c3)} 04';
          }
          final minor = (wave * 15).round();
          return '62 10 31 00 ${_hex2(minor)} 00 00';
        case '1032': // Давление топлива в рампе (бар, uint16)
          if (_activeTxHeader != '7E0') return '7F 22 31';
          final wave = (math.sin(_liveTick * 0.25) + 1) / 2;
          final bar = _scenario.isDiesel
              ? (320 + wave * 1180).round()
              : (45 + wave * 145).round();
          return '62 10 32 ${_hex2((bar >> 8) & 0xFF)} ${_hex2(bar & 0xFF)}';
        case '1033': // Температура масла ДВС и DSG (offset +40)
          if (_activeTxHeader != '7E0') return '7F 22 31';
          final oilC = _scenario == MockVagScenario.golfGtiBoostLeak ? 104 : 93;
          final dsgC = _scenario == MockVagScenario.rolledBackTiguan ? 99 : 79;
          return '62 10 33 ${_hex2(oilC + 40)} ${_hex2(dsgC + 40)}';
        case '1040': // Масса сажи в DPF (г * 10, uint16) — только для дизелей TDI
          if (_activeTxHeader != '7E0' || _dpfSootMassG == null) return '7F 22 31';
          final soot10 = (_dpfSootMassG! * 10).round();
          return '62 10 40 ${_hex2((soot10 >> 8) & 0xFF)} ${_hex2(soot10 & 0xFF)}';
        case '2041':
          if (_activeTxHeader != '7E1') return '7F 22 31';
          return '62 20 41 ${_hex2(_clutch1Pct)} ${_hex2(_clutch2Pct)} ${_hex2(_dsgOverheats)}';
        default:
          return '7F 22 31';
      }
    }

    if (cmd.startsWith('2E 06 00 ')) {
      final newHex = cmd.substring(9).replaceAll(' ', '');
      if (newHex.isEmpty || newHex.length % 2 != 0) {
        return '7F 2E 13';
      }
      ecu.codingHex = newHex;
      // Эмулируем реальный отклик VAG ЭБУ: сначала 7F 2E 78 (Response Pending), затем 6E 06 00
      return '7F 2E 78\n6E 06 00';
    }

    return '7F 00 11';
  }

  Map<String, _MockEcuState> _baseEcus({
    required int realKm,
    int? clusterKm,
    String enginePart = '06L906025AE',
    String dsgPart = '0DL300012T',
    List<_MockDtcRecord> engineDtcs = const [],
    List<_MockDtcRecord> dsgDtcs = const [],
    List<_MockDtcRecord> absDtcs = const [],
    List<_MockDtcRecord> steeringDtcs = const [],
    List<_MockDtcRecord> bcmDtcs = const [],
    List<_MockDtcRecord> clusterDtcs = const [],
    List<_MockDtcRecord> climateDtcs = const [],
    List<_MockDtcRecord> gatewayDtcs = const [],
    List<_MockDtcRecord> airbagDtcs = const [],
    List<_MockDtcRecord> haldexDtcs = const [],
  }) {
    return {
      '7E0': _MockEcuState(
        partNumber: enginePart,
        swVersion: '4912',
        mileageKm: realKm,
        codingHex: '01250012232601082000',
        dtcs: List.of(engineDtcs),
      ),
      '7E1': _MockEcuState(
        partNumber: dsgPart,
        swVersion: '2104',
        mileageKm: realKm - 2,
        codingHex: '001400000000',
        dtcs: List.of(dsgDtcs),
      ),
      '713': _MockEcuState(
        partNumber: '5Q0614517CG',
        swVersion: '0513',
        mileageKm: realKm + 2,
        codingHex: '01FA6AA1342109710378060441C925805624',
        dtcs: List.of(absDtcs),
      ),
      '712': _MockEcuState(
        partNumber: '5Q0909144AA',
        swVersion: '1082',
        codingHex: '01070001',
        dtcs: List.of(steeringDtcs),
      ),
      '70E': _MockEcuState(
        partNumber: '5Q0937084CG',
        swVersion: '0236',
        codingHex: '00001846C24100FB4BA44000B11C0728100A00000000',
        dtcs: List.of(bcmDtcs),
      ),
      '714': _MockEcuState(
        partNumber: '5NA920791B',
        swVersion: '3197',
        mileageKm: clusterKm ?? realKm,
        codingHex: '07A502082B80000801886A0110000000',
        dtcs: List.of(clusterDtcs),
      ),
      '746': _MockEcuState(
        partNumber: '5G0907044BD',
        swVersion: '1602',
        codingHex: '00020004200100011005004000101000',
        dtcs: List.of(climateDtcs),
      ),
      '710': _MockEcuState(
        partNumber: '3Q0907530L',
        swVersion: '4344',
        codingHex: '030100045F087300FB00025A1C0F0001',
        dtcs: List.of(gatewayDtcs),
      ),
      '715': _MockEcuState(
        partNumber: '5Q0959655BH',
        swVersion: '0389',
        codingHex: '98CCC000000000005C5400CF00080000',
        dtcs: List.of(airbagDtcs),
      ),
      '717': _MockEcuState(
        partNumber: '0CQ907554H',
        swVersion: '7083',
        codingHex: '0001',
        dtcs: List.of(haldexDtcs),
      ),
    };
  }

  void _loadScenario(MockVagScenario s) {
    _vin = s.vin;
    _dpfSootMassG = null;

    switch (s) {
      case MockVagScenario.rolledBackTiguan:
        _batteryVoltageV = 11.7;
        _distanceSinceClearKm = 4;
        _chainAngleDeg = -5.2;
        _clutch1Pct = 34;
        _clutch2Pct = 41;
        _dsgOverheats = 3;
        _injectorCorrMg = 1.45;
        _ecusByTxId = _baseEcus(
          realKm: 178650,
          clusterKm: 89400, // Скрутка!
          engineDtcs: const [
            _MockDtcRecord(rawUdsHex: '001600', statusByte: 0x09, mileageKm: 178646, voltageDeciV: 138, rpm: 780, coolantC: 88),
            _MockDtcRecord(rawUdsHex: '056200', statusByte: 0x08, mileageKm: 178640, voltageDeciV: 97, rpm: 0, coolantC: 18),
          ],
          dsgDtcs: const [
            _MockDtcRecord(rawUdsHex: '17BF00', statusByte: 0x08, mileageKm: 178590, voltageDeciV: 139, rpm: 1850, coolantC: 96),
          ],
          absDtcs: const [
            _MockDtcRecord(rawUdsHex: 'D11300', statusByte: 0x08, mileageKm: 178640, voltageDeciV: 97, rpm: 0, coolantC: 18),
          ],
          gatewayDtcs: const [
            _MockDtcRecord(rawUdsHex: 'D12100', statusByte: 0x08, mileageKm: 178640, voltageDeciV: 97, rpm: 0, coolantC: 18),
          ],
          steeringDtcs: const [
            _MockDtcRecord(rawUdsHex: 'C10000', statusByte: 0x08, mileageKm: 178640, voltageDeciV: 97, rpm: 0, coolantC: 18),
          ],
        );

      case MockVagScenario.weakBatteryOctavia:
        _batteryVoltageV = 11.4;
        _distanceSinceClearKm = 18420;
        _chainAngleDeg = -2.1;
        _clutch1Pct = 68;
        _clutch2Pct = 71;
        _dsgOverheats = 0;
        _injectorCorrMg = 0.42;
        _ecusByTxId = _baseEcus(
          realKm: 112340,
          enginePart: '04E906027GR',
          dsgPart: '0CW300041A',
          engineDtcs: const [
            _MockDtcRecord(rawUdsHex: '056200', statusByte: 0x09, mileageKm: 112338, voltageDeciV: 96, rpm: 0, coolantC: 5),
          ],
          dsgDtcs: const [
            _MockDtcRecord(rawUdsHex: 'D12100', statusByte: 0x08, mileageKm: 112338, voltageDeciV: 96, rpm: 0, coolantC: 5),
          ],
          absDtcs: const [
            _MockDtcRecord(rawUdsHex: 'D11300', statusByte: 0x08, mileageKm: 112338, voltageDeciV: 96, rpm: 0, coolantC: 5),
          ],
          gatewayDtcs: const [
            _MockDtcRecord(rawUdsHex: 'D12100', statusByte: 0x08, mileageKm: 112338, voltageDeciV: 96, rpm: 0, coolantC: 5),
          ],
          steeringDtcs: const [
            _MockDtcRecord(rawUdsHex: 'C10000', statusByte: 0x08, mileageKm: 112338, voltageDeciV: 96, rpm: 0, coolantC: 5),
          ],
          climateDtcs: const [
            _MockDtcRecord(rawUdsHex: '90CD00', statusByte: 0x08, mileageKm: 112338, voltageDeciV: 96, rpm: 0, coolantC: 5), // B10CD
          ],
        );

      case MockVagScenario.cleanAudiA4:
        _batteryVoltageV = 12.6;
        _distanceSinceClearKm = 24600;
        _chainAngleDeg = -1.4;
        _clutch1Pct = 86;
        _clutch2Pct = 88;
        _dsgOverheats = 0;
        _injectorCorrMg = 0.25;
        _ecusByTxId = _baseEcus(
          realKm: 64210,
          enginePart: '8W0907115G',
          dsgPart: '0CK927156S',
        );

      case MockVagScenario.passatDieselDpf:
        _batteryVoltageV = 12.4;
        _distanceSinceClearKm = 9350;
        _chainAngleDeg = -1.8;
        _clutch1Pct = 58;
        _clutch2Pct = 62;
        _dsgOverheats = 0;
        _injectorCorrMg = 0.88;
        _dpfSootMassG = 46.8; // Переполнен сажевый фильтр!
        _ecusByTxId = _baseEcus(
          realKm: 214800,
          enginePart: '04L906026BN',
          dsgPart: '0D9300042M',
          engineDtcs: const [
            _MockDtcRecord(rawUdsHex: '200200', statusByte: 0x09, mileageKm: 214720, voltageDeciV: 141, rpm: 1900, coolantC: 90), // P2002
            _MockDtcRecord(rawUdsHex: '246300', statusByte: 0x09, mileageKm: 214790, voltageDeciV: 142, rpm: 2100, coolantC: 91), // P2463
            _MockDtcRecord(rawUdsHex: '040100', statusByte: 0x08, mileageKm: 214100, voltageDeciV: 141, rpm: 1650, coolantC: 89), // P0401
          ],
          haldexDtcs: const [
            _MockDtcRecord(rawUdsHex: '511200', statusByte: 0x09, mileageKm: 213900, voltageDeciV: 140, rpm: 1200, coolantC: 85), // C1112
          ],
          climateDtcs: const [
            _MockDtcRecord(rawUdsHex: '908B00', statusByte: 0x08, mileageKm: 212400, voltageDeciV: 139, rpm: 850, coolantC: 88), // B108B
          ],
        );

      case MockVagScenario.golfGtiBoostLeak:
        _batteryVoltageV = 12.5;
        _distanceSinceClearKm = 4200;
        _chainAngleDeg = -3.6;
        _clutch1Pct = 64;
        _clutch2Pct = 67;
        _dsgOverheats = 1;
        _injectorCorrMg = 0.55;
        _ecusByTxId = _baseEcus(
          realKm: 98400,
          enginePart: '5G0906259D',
          dsgPart: '0D9300012L',
          engineDtcs: const [
            _MockDtcRecord(rawUdsHex: '029900', statusByte: 0x09, mileageKm: 98380, voltageDeciV: 140, rpm: 4600, coolantC: 94), // P0299
            _MockDtcRecord(rawUdsHex: '226100', statusByte: 0x08, mileageKm: 98375, voltageDeciV: 140, rpm: 4200, coolantC: 94), // P2261
          ],
          bcmDtcs: const [
            _MockDtcRecord(rawUdsHex: '921800', statusByte: 0x08, mileageKm: 96100, voltageDeciV: 138, rpm: 800, coolantC: 70), // B1218
          ],
        );

      case MockVagScenario.rapidMisfirePcv:
        _batteryVoltageV = 12.3;
        _distanceSinceClearKm = 14800;
        _chainAngleDeg = -2.4;
        _clutch1Pct = 74;
        _clutch2Pct = 76;
        _dsgOverheats = 0;
        _injectorCorrMg = 0.48;
        _ecusByTxId = _baseEcus(
          realKm: 135200,
          enginePart: '04E906057CJ',
          dsgPart: '09G927749AP',
          engineDtcs: const [
            _MockDtcRecord(rawUdsHex: '030000', statusByte: 0x09, mileageKm: 135190, voltageDeciV: 139, rpm: 760, coolantC: 86), // P0300
            _MockDtcRecord(rawUdsHex: '030300', statusByte: 0x09, mileageKm: 135190, voltageDeciV: 139, rpm: 760, coolantC: 86), // P0303
            _MockDtcRecord(rawUdsHex: '017100', statusByte: 0x09, mileageKm: 135120, voltageDeciV: 140, rpm: 790, coolantC: 89), // P0171
            _MockDtcRecord(rawUdsHex: '050700', statusByte: 0x08, mileageKm: 135120, voltageDeciV: 140, rpm: 1050, coolantC: 89), // P0507
          ],
          absDtcs: const [
            _MockDtcRecord(rawUdsHex: '403400', statusByte: 0x08, mileageKm: 134900, voltageDeciV: 141, rpm: 2100, coolantC: 90), // C0034
          ],
        );
    }
  }

  void _log(String dir, String payload) {
    _logs.add(
      TransportLogEntry(
        timestamp: DateTime.now(),
        direction: dir,
        payload: payload,
      ),
    );
    if (_logs.length > 500) {
      _logs.removeRange(0, _logs.length - 500);
    }
  }

  static String _hex2(int v) => (v & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0');

  static String _asciiToHex(String text) => text.codeUnits.map(_hex2).join(' ');

  static String _formatSpacedHex(String compact) {
    final buf = <String>[];
    for (var i = 0; i < compact.length; i += 2) {
      buf.add(compact.substring(i, i + 2));
    }
    return buf.join(' ');
  }

  /// Оборачивает ответы длиннее 7 байт в многопакетный ISO-TP формат ELM327:
  /// `014\n0: 62 F1 90 57 56 47\n1: 5A 5A 5A 35 4E 5A 4A\n2: ...`
  String _maybeWrapIsoTp(List<String> hexBytes) {
    if (!multiFrameMode || hexBytes.length <= 7) {
      return hexBytes.join(' ');
    }
    final lenHex = hexBytes.length.toRadixString(16).toUpperCase().padLeft(3, '0');
    final lines = <String>[lenHex];

    // Первый кадр ISO-TP (0:) несёт до 6 байт, последующие (1:, 2:, ...) — по 7 байт
    var offset = 0;
    var seq = 0;
    while (offset < hexBytes.length) {
      final chunkLen = seq == 0 ? 6 : 7;
      final end = (offset + chunkLen).clamp(0, hexBytes.length);
      final chunk = List<String>.from(hexBytes.sublist(offset, end));
      // Добиваем последний CAN-фрейм паддингом 55, как делают реальные блоки VAG
      while (chunk.length < chunkLen) {
        chunk.add('55');
      }
      lines.add('${(seq & 0xF).toRadixString(16).toUpperCase()}: ${chunk.join(' ')}');
      offset = end;
      seq++;
    }
    return lines.join('\n');
  }

  static String _txToAddress(String txId) {
    return switch (txId) {
      '7E0' => '01',
      '7E1' => '02',
      '713' => '03',
      '746' => '08',
      '70E' => '09',
      '715' => '15',
      '714' => '17',
      '710' => '19',
      '717' => '22',
      '712' => '44',
      _ => '01',
    };
  }

  static String _defaultPinForAddress(String addr) {
    return switch (addr) {
      '01' => '27971',
      '03' => '40168',
      '08' => '20103',
      '09' => '31347',
      '17' => '25327',
      '19' => '20103',
      '44' => '19249',
      _ => '20103',
    };
  }

  static List<int> _computeSeedKey(List<int> seed, String pinStr) {
    final pin = int.tryParse(pinStr) ?? 31347;
    final seedVal = (seed[0] << 24) | (seed[1] << 16) | (seed[2] << 8) | seed[3];
    final keyVal = (seedVal + pin) & 0xFFFFFFFF;
    return [
      (keyVal >> 24) & 0xFF,
      (keyVal >> 16) & 0xFF,
      (keyVal >> 8) & 0xFF,
      keyVal & 0xFF,
    ];
  }
}
