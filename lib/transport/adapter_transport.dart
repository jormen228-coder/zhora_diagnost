/// Запись обмена с адаптером для живой UDS/HEX консоли.
class TransportLogEntry {
  const TransportLogEntry({
    required this.timestamp,
    required this.direction,
    required this.payload,
  });

  final DateTime timestamp;

  /// 'TX' (отправлено в адаптер) или 'RX' (получено от адаптера).
  final String direction;
  final String payload;
}

/// Абстрактный транспорт связи с OBD-II адаптером.
///
/// Реализации:
/// - [MockVagTransport] — встроенный эмулятор VAG (для разработки, тестов и демо-режима App Store).
/// - [BleAdapterTransport] — заготовка под реальный BLE-адаптер (Vgate vLinker / OBDLink) через `universal_ble`.
abstract class AdapterTransport {
  String get name;
  bool get isConnected;
  List<TransportLogEntry> get logs;

  Future<void> connect();
  Future<void> disconnect();

  /// Отправляет текстовую AT-команду или HEX-фрейм (например, `ATSH 7E0`, `19 02 FF`)
  /// и возвращает очищенный ответ адаптера до символа приглашения `>`.
  Future<String> sendCommand(String command);

  void clearLogs();
}

/// Заготовка BLE-транспорта для подключения реального адаптера (Vgate vLinker MC+/FD+, OBDLink CX).
///
/// При переходе к тестам в реальном авто достаточно подключить пакет `universal_ble`
/// и реализовать запись/чтение GATT-характеристик (например, FFF0/FFF1/FFF2 или Nordic UART).
class BleAdapterTransport implements AdapterTransport {
  BleAdapterTransport({this.deviceName = 'Vgate vLinker MC+ (BLE)'});

  final String deviceName;
  final List<TransportLogEntry> _logs = [];
  bool _connected = false;

  @override
  String get name => deviceName;

  @override
  bool get isConnected => _connected;

  @override
  List<TransportLogEntry> get logs => List.unmodifiable(_logs);

  @override
  Future<void> connect() async {
    throw UnsupportedError(
      'Реальный BLE-транспорт подключается на этапе сборки под Android/iOS/Windows '
      'через пакет universal_ble. Для работы и тестов сейчас используйте встроенный эмулятор VAG.',
    );
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
  }

  @override
  Future<String> sendCommand(String command) async {
    throw StateError('BLE-адаптер не подключён');
  }

  @override
  void clearLogs() => _logs.clear();
}
