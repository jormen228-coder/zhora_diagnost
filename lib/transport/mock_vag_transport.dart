import 'adapter_transport.dart';

/// Доступные демонстрационные профили автомобилей VAG.
enum MockVagScenario {
  rolledBackTiguan(
    id: 'tiguan_suspicious',
    title: 'VW Tiguan 2.0 TSI (MQB) — «Подозрительный с Авито»',
    subtitle: 'Скручен пробег (89k vs 178k), свежий сброс (4 км), растянута цепь, просадка АКБ',
    vin: 'WVGZZZ5NZJW842109',
  ),
  weakBatteryOctavia(
    id: 'octavia_battery',
    title: 'Skoda Octavia A7 1.4 TSI — «Каскад от севшего АКБ»',
    subtitle: 'Честный пробег 112k, 5 ошибок в 4 блоках — но все вызваны просадкой до 9.6V',
    vin: 'XW8AC6NE8JH019452',
  ),
  cleanAudiA4(
    id: 'audi_clean',
    title: 'Audi A4 B9 2.0 TFSI — «Ухоженный экземпляр»',
    subtitle: 'Честный пробег 64k, ошибок нет, цепь и DSG в отличном состоянии',
    vin: 'WAUZZZF49JA104877',
  );

  const MockVagScenario({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.vin,
  });

  final String id;
  final String title;
  final String subtitle;
  final String vin;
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

  final String rawUdsHex; // 6 hex chars (3 bytes)
  final int statusByte;
  final int mileageKm;
  final int voltageDeciV; // e.g. 96 => 9.6V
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
///
/// Принимает реальные AT-команды (`ATZ`, `ATE0`, `ATSH 7E0`, `ATCRA 7E8`)
/// и реальные UDS-запросы (`10 03`, `19 02 FF`, `19 04 ...`, `22 F1 90`, `22 06 00`, `2E 06 00 ...`, `14 FF FF FF`),
/// возвращая валидные HEX-ответы.
class MockVagTransport implements AdapterTransport {
  MockVagTransport({MockVagScenario scenario = MockVagScenario.rolledBackTiguan})
      : _scenario = scenario {
    _loadScenario(scenario);
  }

  MockVagScenario _scenario;
  bool _connected = false;
  String _activeTxHeader = '7E0';
  final List<TransportLogEntry> _logs = [];

  late String _vin;
  late double _batteryVoltageV;
  late int _distanceSinceClearKm;
  late double _chainAngleDeg;
  late int _clutch1Pct;
  late int _clutch2Pct;
  late int _dsgOverheats;
  late double _injectorCorrMg;
  late Map<String, _MockEcuState> _ecusByTxId;

  MockVagScenario get scenario => _scenario;

  void setScenario(MockVagScenario newScenario) {
    _scenario = newScenario;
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
    await Future<void>.delayed(const Duration(milliseconds: 180));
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

    // Небольшая задержка для имитации шины CAN
    await Future<void>.delayed(const Duration(milliseconds: 22));

    final response = _processCommand(clean);
    _log('RX', response);
    return response;
  }

  String _processCommand(String cmd) {
    // --- AT-команды ELM327 / STN ---
    if (cmd == 'ATZ') return 'ELM327 v2.3 (STN2255 vLinker MC+)';
    if (cmd == 'ATE0' ||
        cmd == 'ATL0' ||
        cmd == 'ATS0' ||
        cmd == 'ATH0' ||
        cmd == 'ATAL' ||
        cmd == 'ATCAF1' ||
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

    // --- Стандартный OBD-II Mode 01 PID 31: пробег с последнего сброса ошибок ---
    if (cmd == '01 31') {
      final hi = (_distanceSinceClearKm >> 8) & 0xFF;
      final lo = _distanceSinceClearKm & 0xFF;
      return '41 31 ${_hex2(hi)} ${_hex2(lo)}';
    }

    // --- UDS запросы к текущему выбранному блоку (_activeTxHeader) ---
    final ecu = _ecusByTxId[_activeTxHeader];
    if (ecu == null) {
      return 'NO DATA';
    }

    // 10 03 — Extended Diagnostic Session
    if (cmd == '10 03') {
      return '50 03 00 32 01 F4';
    }

    // 19 02 FF — ReadDTCInformation (reportDTCByStatusMask)
    if (cmd.startsWith('19 02')) {
      final parts = <String>['59', '02', 'FF'];
      for (final d in ecu.dtcs) {
        parts.add(d.rawUdsHex.substring(0, 2));
        parts.add(d.rawUdsHex.substring(2, 4));
        parts.add(d.rawUdsHex.substring(4, 6));
        parts.add(_hex2(d.statusByte));
      }
      return parts.join(' ');
    }

    // 19 04 <3-byte DTC> FF — ReadDTCFreezeFrame (упрощённый структурированный ответ)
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

    // 14 FF FF FF — ClearDiagnosticInformation
    if (cmd == '14 FF FF FF') {
      ecu.dtcs.clear();
      _distanceSinceClearKm = 0;
      return '54';
    }

    // 22 <DID> — ReadDataByIdentifier
    if (cmd.startsWith('22 ')) {
      final did = cmd.substring(3).replaceAll(' ', '');
      switch (did) {
        case 'F190': // VIN (17 ASCII bytes)
          return '62 F1 90 ${_asciiToHex(_vin)}';
        case 'F187': // VAG Part Number
          return '62 F1 87 ${_asciiToHex(ecu.partNumber)}';
        case 'F189': // Software Version
          return '62 F1 89 ${_asciiToHex(ecu.swVersion)}';
        case '0600': // VAG Long Coding
          return '62 06 00 ${_formatSpacedHex(ecu.codingHex)}';
        case '2203': // Пробег блока (3 байта, км)
          if (ecu.mileageKm == null) return '7F 22 31';
          final km = ecu.mileageKm!;
          return '62 22 03 ${_hex2((km >> 16) & 0xFF)} ${_hex2((km >> 8) & 0xFF)} ${_hex2(km & 0xFF)}';
        case '1014': // Угол фазорегулятора цепи (signed int16 * 0.01 deg)
          if (_activeTxHeader != '7E0') return '7F 22 31';
          final scaled = (_chainAngleDeg * 100).round();
          final u16 = scaled & 0xFFFF;
          return '62 10 14 ${_hex2((u16 >> 8) & 0xFF)} ${_hex2(u16 & 0xFF)}';
        case '1020': // Коррекция форсунок макс (uint16 * 0.01 mg)
          if (_activeTxHeader != '7E0') return '7F 22 31';
          final scaled = (_injectorCorrMg * 100).round();
          return '62 10 20 ${_hex2((scaled >> 8) & 0xFF)} ${_hex2(scaled & 0xFF)}';
        case '2041': // DSG параметры: K1%, K2%, перегревы
          if (_activeTxHeader != '7E1') return '7F 22 31';
          return '62 20 41 ${_hex2(_clutch1Pct)} ${_hex2(_clutch2Pct)} ${_hex2(_dsgOverheats)}';
        default:
          return '7F 22 31'; // RequestOutOfRange
      }
    }

    // 2E 06 00 <bytes> — WriteDataByIdentifier (запись длинного кодирования для Time Machine)
    if (cmd.startsWith('2E 06 00 ')) {
      final newHex = cmd.substring(9).replaceAll(' ', '');
      if (newHex.isEmpty || newHex.length % 2 != 0) {
        return '7F 2E 13'; // IncorrectMessageLength
      }
      ecu.codingHex = newHex;
      return '6E 06 00';
    }

    return '7F 00 11';
  }

  void _loadScenario(MockVagScenario s) {
    _vin = s.vin;
    switch (s) {
      case MockVagScenario.rolledBackTiguan:
        _batteryVoltageV = 11.7;
        _distanceSinceClearKm = 4; // Только что потёрли ошибки перед продажей!
        _chainAngleDeg = -5.2; // Критичное растяжение цепи ГРМ
        _clutch1Pct = 34;
        _clutch2Pct = 41;
        _dsgOverheats = 3;
        _injectorCorrMg = 1.45;
        _ecusByTxId = {
          '7E0': _MockEcuState(
            partNumber: '06L906025AE',
            swVersion: '4912',
            mileageKm: 178650,
            codingHex: '01250012232601082000',
            dtcs: [
              const _MockDtcRecord(
                rawUdsHex: '001600', // P0016 — рассинхронизация валов (цепь!)
                statusByte: 0x09,
                mileageKm: 178646,
                voltageDeciV: 138,
                rpm: 780,
                coolantC: 88,
              ),
              const _MockDtcRecord(
                rawUdsHex: '056200', // P0562 — низкое напряжение бортсети
                statusByte: 0x08,
                mileageKm: 178640,
                voltageDeciV: 97,
                rpm: 0,
                coolantC: 18,
              ),
            ],
          ),
          '7E1': _MockEcuState(
            partNumber: '0DL300012T',
            swVersion: '2104',
            mileageKm: 178648,
            codingHex: '001400000000',
            dtcs: [
              const _MockDtcRecord(
                rawUdsHex: '17BF00', // P17BF — защита гидронасоса / перегрев DSG
                statusByte: 0x08,
                mileageKm: 178590,
                voltageDeciV: 139,
                rpm: 1850,
                coolantC: 96,
              ),
            ],
          ),
          '713': _MockEcuState(
            partNumber: '5Q0614517CG',
            swVersion: '0513',
            mileageKm: 178652,
            codingHex: '01FA6AA1342109710378060441C925805624',
            dtcs: [
              const _MockDtcRecord(
                rawUdsHex: 'D11300', // U1113 — ограничение функций из-за полученной ошибки
                statusByte: 0x08,
                mileageKm: 178640,
                voltageDeciV: 97,
                rpm: 0,
                coolantC: 18,
              ),
            ],
          ),
          '714': _MockEcuState(
            partNumber: '5NA920791B',
            swVersion: '3197',
            mileageKm: 89400, // СКРУЧЕН ПРОБЕГ НА ПРИБОРКЕ!
            codingHex: '07A502082B80000801886A0110000000',
            dtcs: [],
          ),
          '710': _MockEcuState(
            partNumber: '3Q0907530L',
            swVersion: '4344',
            codingHex: '030100045F087300FB00025A1C0F0001',
            dtcs: [
              const _MockDtcRecord(
                rawUdsHex: 'D12100', // U1121 — шина данных: нет сообщения
                statusByte: 0x08,
                mileageKm: 178640,
                voltageDeciV: 97,
                rpm: 0,
                coolantC: 18,
              ),
            ],
          ),
          '712': _MockEcuState(
            partNumber: '5Q0909144AA',
            swVersion: '1082',
            codingHex: '0107',
            dtcs: [
              const _MockDtcRecord(
                rawUdsHex: 'C10000', // U0100 — потеря связи с ЭБУ двигателя при просадке
                statusByte: 0x08,
                mileageKm: 178640,
                voltageDeciV: 97,
                rpm: 0,
                coolantC: 18,
              ),
            ],
          ),
        };

      case MockVagScenario.weakBatteryOctavia:
        _batteryVoltageV = 11.4;
        _distanceSinceClearKm = 18420;
        _chainAngleDeg = -2.1;
        _clutch1Pct = 68;
        _clutch2Pct = 71;
        _dsgOverheats = 0;
        _injectorCorrMg = 0.42;
        _ecusByTxId = {
          '7E0': _MockEcuState(
            partNumber: '04E906027GR',
            swVersion: '9081',
            mileageKm: 112340,
            codingHex: '01190012232401080000',
            dtcs: [
              const _MockDtcRecord(
                rawUdsHex: '056200', // P0562 — низкое напряжение питания
                statusByte: 0x09,
                mileageKm: 112338,
                voltageDeciV: 96,
                rpm: 0,
                coolantC: 5,
              ),
            ],
          ),
          '7E1': _MockEcuState(
            partNumber: '0CW300041A',
            swVersion: '6561',
            mileageKm: 112335,
            codingHex: '001400000000',
            dtcs: [
              const _MockDtcRecord(
                rawUdsHex: 'D12100',
                statusByte: 0x08,
                mileageKm: 112338,
                voltageDeciV: 96,
                rpm: 0,
                coolantC: 5,
              ),
            ],
          ),
          '713': _MockEcuState(
            partNumber: '5Q0907379R',
            swVersion: '0356',
            mileageKm: 112342,
            codingHex: '1A076A912422096D007E060441C92580',
            dtcs: [
              const _MockDtcRecord(
                rawUdsHex: 'D11300',
                statusByte: 0x08,
                mileageKm: 112338,
                voltageDeciV: 96,
                rpm: 0,
                coolantC: 5,
              ),
            ],
          ),
          '714': _MockEcuState(
            partNumber: '5E0920756D',
            swVersion: '2210',
            mileageKm: 112340,
            codingHex: '07A400082B80000801882A0110000000',
            dtcs: [],
          ),
          '710': _MockEcuState(
            partNumber: '5Q0907530AM',
            swVersion: '2265',
            codingHex: '030100042F087300FB00025A1C0F0001',
            dtcs: [
              const _MockDtcRecord(
                rawUdsHex: 'D12100',
                statusByte: 0x08,
                mileageKm: 112338,
                voltageDeciV: 96,
                rpm: 0,
                coolantC: 5,
              ),
            ],
          ),
          '712': _MockEcuState(
            partNumber: '5Q0909144S',
            swVersion: '1061',
            codingHex: '0107',
            dtcs: [
              const _MockDtcRecord(
                rawUdsHex: 'C10000',
                statusByte: 0x08,
                mileageKm: 112338,
                voltageDeciV: 96,
                rpm: 0,
                coolantC: 5,
              ),
            ],
          ),
        };

      case MockVagScenario.cleanAudiA4:
        _batteryVoltageV = 12.6;
        _distanceSinceClearKm = 24600;
        _chainAngleDeg = -1.4;
        _clutch1Pct = 86;
        _clutch2Pct = 88;
        _dsgOverheats = 0;
        _injectorCorrMg = 0.25;
        _ecusByTxId = {
          '7E0': _MockEcuState(
            partNumber: '8W0907115G',
            swVersion: '0004',
            mileageKm: 64210,
            codingHex: '0A250032242601083000',
            dtcs: [],
          ),
          '7E1': _MockEcuState(
            partNumber: '0CK927156S',
            swVersion: '0007',
            mileageKm: 64208,
            codingHex: '000001000000',
            dtcs: [],
          ),
          '713': _MockEcuState(
            partNumber: '8W0907379J',
            swVersion: '0781',
            mileageKm: 64212,
            codingHex: '04AA489A10A20A9D12A2489A',
            dtcs: [],
          ),
          '714': _MockEcuState(
            partNumber: '8W5920790D',
            swVersion: '0379',
            mileageKm: 64210,
            codingHex: '04A501C06880000801A0696010000000',
            dtcs: [],
          ),
          '710': _MockEcuState(
            partNumber: '8W5907468G',
            swVersion: '0112',
            codingHex: '03010001000006402907000000590032',
            dtcs: [],
          ),
          '712': _MockEcuState(
            partNumber: '8W0909144F',
            swVersion: '0408',
            codingHex: '900001010001',
            dtcs: [],
          ),
        };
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
    if (_logs.length > 400) {
      _logs.removeRange(0, _logs.length - 400);
    }
  }

  static String _hex2(int v) => (v & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0');

  static String _asciiToHex(String text) {
    return text.codeUnits.map(_hex2).join(' ');
  }

  static String _formatSpacedHex(String compact) {
    final buf = <String>[];
    for (var i = 0; i < compact.length; i += 2) {
      buf.add(compact.substring(i, i + 2));
    }
    return buf.join(' ');
  }
}
