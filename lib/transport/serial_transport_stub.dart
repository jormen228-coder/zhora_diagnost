import 'adapter_transport.dart';

/// Информация об обнаруженном COM/USB последовательном порте.
class DiscoveredSerialPort {
  const DiscoveredSerialPort({
    required this.portName,
    this.description,
  });

  final String portName;
  final String? description;
}

/// Заглушка USB/COM-транспорта для платформ без прямого COM-порта (Web).
class SerialPortHelper {
  static bool get isSupported => false;

  static Future<List<DiscoveredSerialPort>> listAvailablePorts() async => const [];

  static AdapterTransport createTransport({
    required String portName,
    int baudRate = 115200,
  }) {
    throw UnsupportedError('USB/COM-порты доступны в Windows-версии приложения.');
  }
}
