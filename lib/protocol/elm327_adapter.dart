import '../transport/adapter_transport.dart';

/// Слой управления адаптером ELM327 / STN (Vgate vLinker, OBDLink).
/// Отвечает за инициализацию шины CAN (500 кбит/с, 11-бит) и адресацию блоков VAG.
class Elm327Adapter {
  Elm327Adapter(this.transport);

  final AdapterTransport transport;
  String? _adapterVersion;

  String get adapterVersion => _adapterVersion ?? transport.name;

  /// Базовая последовательность инициализации ELM327/STN для работы с VAG UDS.
  Future<void> initializeForVagCan() async {
    if (!transport.isConnected) {
      await transport.connect();
    }
    _adapterVersion = await transport.sendCommand('ATZ');
    await transport.sendCommand('ATE0'); // Выключить эхо
    await transport.sendCommand('ATL0'); // Выключить переносы строк
    await transport.sendCommand('ATH0'); // Без CAN-заголовков в ответе
    await transport.sendCommand('ATSP6'); // ISO 15765-4 CAN (11 bit, 500 kbaud)
    await transport.sendCommand('ATAL'); // Разрешить длинные сообщения (ISO-TP)
    await transport.sendCommand('ATCAF1'); // Автоформатирование CAN
  }

  /// Чтение текущего напряжения АКБ с разъёма OBD-II.
  Future<double> readBatteryVoltage() async {
    final raw = await transport.sendCommand('ATRV');
    final cleaned = raw.replaceAll(RegExp(r'[^0-9.]'), '');
    return double.tryParse(cleaned) ?? 12.0;
  }

  /// Переключение CAN-заголовков на конкретный блок VAG.
  Future<void> selectCanModule({
    required String txId,
    required String rxId,
  }) async {
    await transport.sendCommand('ATSH $txId');
    await transport.sendCommand('ATCRA $rxId');
  }

  /// Отправка UDS/OBD HEX-команды и разбор ответа в список байт.
  Future<List<int>> sendHexBytes(String hexCommand) async {
    final raw = await transport.sendCommand(hexCommand);
    return parseHexResponse(raw);
  }

  static List<int> parseHexResponse(String raw) {
    final upper = raw.trim().toUpperCase();
    if (upper.isEmpty ||
        upper.contains('NO DATA') ||
        upper.contains('ERROR') ||
        upper.contains('UNABLE') ||
        upper.contains('STOPPED')) {
      return const [];
    }
    final matches = RegExp(r'\b[0-9A-F]{2}\b').allMatches(upper);
    return matches.map((m) => int.parse(m.group(0)!, radix: 16)).toList();
  }
}
