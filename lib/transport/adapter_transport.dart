import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:universal_ble/universal_ble.dart';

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

/// Найденное по Bluetooth LE устройство для диалога выбора адаптера.
class DiscoveredBleAdapter {
  const DiscoveredBleAdapter({
    required this.deviceId,
    required this.name,
    this.rssi,
  });

  final String deviceId;
  final String name;
  final int? rssi;

  bool get looksLikeObd {
    final lower = name.toLowerCase();
    return lower.contains('vlink') ||
        lower.contains('vgate') ||
        lower.contains('obd') ||
        lower.contains('elm') ||
        lower.contains('icar') ||
        lower.contains('veepeak') ||
        lower.contains('carista') ||
        lower.contains('ios-vlink');
  }
}

/// Реальный BLE-транспорт поверх `universal_ble` (Android / iOS / Windows / Web Bluetooth).
/// Поддерживает популярные сервисы адаптеров Vgate vLinker MC+/FD+ (18F0), ELM327 BLE (FFF0 / FFE0)
/// и Nordic UART (6E400001).
class BleAdapterTransport implements AdapterTransport {
  BleAdapterTransport({
    required this.deviceId,
    required this.deviceName,
  });

  final String deviceId;
  final String deviceName;

  static const List<String> knownObdServicePrefixes = [
    '000018f0', // Vgate vLinker MC+ / FD+ / iCar Pro BLE 4.0
    '18f0',
    '0000fff0', // Стандартные ELM327 BLE / OBDLink CX
    'fff0',
    '0000ffe0', // HM-10 / китайские BLE OBD
    'ffe0',
    '6e400001', // Nordic UART Service
  ];

  /// Полные 128-битные UUID сервисов OBD-II для доступа через Web Bluetooth (Chrome/Edge).
  static const List<String> webOptionalServiceUuids = [
    '000018f0-0000-1000-8000-00805f9b34fb',
    '0000fff0-0000-1000-8000-00805f9b34fb',
    '0000ffe0-0000-1000-8000-00805f9b34fb',
    '6e400001-b5a3-f393-e0a9-e50e24dcca9e',
  ];

  final List<TransportLogEntry> _logs = [];
  bool _connected = false;

  String? _serviceUuid;
  String? _writeCharUuid;
  String? _notifyCharUuid;
  bool _writeWithoutResponse = false;

  StreamSubscription<Uint8List>? _rxSub;
  final StringBuffer _rxBuffer = StringBuffer();
  Completer<String>? _pendingResponse;

  @override
  String get name => '$deviceName [BLE]';

  @override
  bool get isConnected => _connected;

  @override
  List<TransportLogEntry> get logs => List.unmodifiable(_logs);

  @override
  void clearLogs() => _logs.clear();

  /// Сканирует ближайшие BLE-устройства в течение [duration] и возвращает список адаптеров.
  static Future<List<DiscoveredBleAdapter>> scanAdapters({
    Duration duration = const Duration(seconds: 5),
  }) async {
    final availability = await UniversalBle.getBluetoothAvailabilityState();
    if (availability == AvailabilityState.unsupported) {
      throw StateError(
        kIsWeb
            ? 'Этот браузер не поддерживает Web Bluetooth (например, Safari на iOS). '
                'Для подключения к реальному авто откройте сайт в Chrome на Android/ПК '
                'либо установите нативное приложение.'
            : 'Bluetooth LE не поддерживается на этом устройстве.',
      );
    }
    if (availability == AvailabilityState.poweredOff) {
      throw StateError('Bluetooth выключен. Включите Bluetooth на устройстве и повторите поиск.');
    }
    if (availability == AvailabilityState.unauthorized) {
      throw StateError('Нет разрешения на доступ к Bluetooth. Разрешите доступ в настройках устройства.');
    }

    final found = <String, DiscoveredBleAdapter>{};
    if (!kIsWeb) {
      await UniversalBle.requestPermissions();
    }

    final sub = UniversalBle.scanStream.listen((device) {
      final label = (device.name ?? '').trim();
      if (label.isEmpty) return;
      found[device.deviceId] = DiscoveredBleAdapter(
        deviceId: device.deviceId,
        name: label,
        rssi: device.rssi,
      );
    });

    try {
      await UniversalBle.startScan(
        skipDuplicates: false,
        platformConfig: PlatformConfig(
          web: WebOptions(optionalServices: webOptionalServiceUuids),
        ),
      );
      await Future<void>.delayed(
        kIsWeb ? const Duration(milliseconds: 400) : duration,
      );
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('NotFoundError') || msg.contains('cancelled') || msg.contains('canceled')) {
        return const [];
      }
      rethrow;
    } finally {
      try {
        await UniversalBle.stopScan();
      } catch (_) {}
      await sub.cancel();
    }

    final list = found.values.toList();
    // Поднимаем адаптеры, похожие на OBD/vLinker, наверх списка
    list.sort((a, b) {
      if (a.looksLikeObd != b.looksLikeObd) {
        return a.looksLikeObd ? -1 : 1;
      }
      return (b.rssi ?? -100).compareTo(a.rssi ?? -100);
    });
    return list;
  }

  @override
  Future<void> connect() async {
    _log('RX', 'BLE CONNECTING $deviceName ($deviceId)...');
    await UniversalBle.connect(deviceId, timeout: const Duration(seconds: 15));

    final services = await UniversalBle.discoverServices(deviceId);
    _resolveCharacteristics(services);

    if (_serviceUuid == null || _writeCharUuid == null || _notifyCharUuid == null) {
      await UniversalBle.disconnect(deviceId);
      throw StateError(
        'Устройство "$deviceName" не содержит стандартных GATT-характеристик OBD-II (18F0 / FFF0 / FFE0 / NUS).',
      );
    }

    await UniversalBle.subscribeNotifications(
      deviceId,
      _serviceUuid!,
      _notifyCharUuid!,
    );

    _rxSub = UniversalBle.characteristicValueStream(
      deviceId,
      _notifyCharUuid!,
      serviceId: _serviceUuid,
    ).listen(_onChunkReceived);

    _connected = true;
    _log('RX', 'BLE CONNECTED (service=$_serviceUuid)');
  }

  void _resolveCharacteristics(List<BleService> services) {
    // Сначала ищем известные OBD-сервисы, иначе берём первый сервис с write+notify
    final sorted = List<BleService>.from(services)
      ..sort((a, b) {
        final aMatch = knownObdServicePrefixes.any((p) => a.uuid.toLowerCase().startsWith(p));
        final bMatch = knownObdServicePrefixes.any((p) => b.uuid.toLowerCase().startsWith(p));
        if (aMatch != bMatch) return aMatch ? -1 : 1;
        return 0;
      });

    for (final svc in sorted) {
      String? wChar;
      bool wNoResp = false;
      String? nChar;
      for (final c in svc.characteristics) {
        final props = c.properties;
        if (wChar == null &&
            (props.contains(CharacteristicProperty.write) ||
                props.contains(CharacteristicProperty.writeWithoutResponse))) {
          wChar = c.uuid;
          wNoResp = !props.contains(CharacteristicProperty.write);
        }
        if (nChar == null &&
            (props.contains(CharacteristicProperty.notify) ||
                props.contains(CharacteristicProperty.indicate))) {
          nChar = c.uuid;
        }
      }
      if (wChar != null && nChar != null) {
        _serviceUuid = svc.uuid;
        _writeCharUuid = wChar;
        _notifyCharUuid = nChar;
        _writeWithoutResponse = wNoResp;
        return;
      }
    }
  }

  void _onChunkReceived(Uint8List chunk) {
    final text = ascii.decode(chunk, allowInvalid: true);
    _rxBuffer.write(text);

    if (_rxBuffer.toString().contains('>')) {
      final raw = _rxBuffer.toString();
      _rxBuffer.clear();
      final cleaned = raw
          .replaceAll('>', '')
          .replaceAll('\r', ' ')
          .replaceAll('\n', ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      _log('RX', cleaned);
      final pending = _pendingResponse;
      if (pending != null && !pending.isCompleted) {
        pending.complete(cleaned);
      }
    }
  }

  @override
  Future<void> disconnect() async {
    await _rxSub?.cancel();
    _rxSub = null;
    if (_connected) {
      await UniversalBle.disconnect(deviceId);
    }
    _connected = false;
    _log('RX', 'BLE DISCONNECTED');
  }

  @override
  Future<String> sendCommand(String command) async {
    if (!_connected || _serviceUuid == null || _writeCharUuid == null) {
      throw StateError('BLE-адаптер не подключён');
    }
    final clean = command.trim().toUpperCase();
    _log('TX', clean);

    _rxBuffer.clear();
    final completer = Completer<String>();
    _pendingResponse = completer;

    final bytes = Uint8List.fromList(ascii.encode('$clean\r'));
    await UniversalBle.write(
      deviceId,
      _serviceUuid!,
      _writeCharUuid!,
      bytes,
      withoutResponse: _writeWithoutResponse,
    );

    return completer.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        _pendingResponse = null;
        return 'NO DATA';
      },
    );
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
}
