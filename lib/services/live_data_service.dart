import 'dart:async';

import '../protocol/vag_uds_client.dart';

/// Сервис потоковой телеметрии (Live Data) и записи логов заезда (как в VCDS).
class LiveDataService {
  LiveDataService({this.maxBufferLength = 50});

  final int maxBufferLength;
  final List<LiveTelemetryFrame> _buffer = [];
  final List<LiveTelemetryFrame> _recordedSession = [];

  Timer? _timer;
  bool _isStreaming = false;
  bool _isRecording = false;
  bool _busyTick = false;

  bool get isStreaming => _isStreaming;
  bool get isRecording => _isRecording;
  List<LiveTelemetryFrame> get buffer => List.unmodifiable(_buffer);
  List<LiveTelemetryFrame> get recordedSession => List.unmodifiable(_recordedSession);
  LiveTelemetryFrame? get latest => _buffer.isEmpty ? null : _buffer.last;

  void startStreaming({
    required VagUdsClient client,
    required void Function() onUpdate,
    Duration interval = const Duration(milliseconds: 450),
    bool recordImmediately = false,
  }) {
    stopStreaming();
    _isStreaming = true;
    if (recordImmediately) {
      _recordedSession.clear();
      _isRecording = true;
    }

    Future<void> pollOnce() async {
      if (_busyTick || !_isStreaming) return;
      _busyTick = true;
      try {
        final frame = await client.readLiveTelemetryFrame();
        _buffer.add(frame);
        if (_buffer.length > maxBufferLength) {
          _buffer.removeAt(0);
        }
        if (_isRecording) {
          _recordedSession.add(frame);
        }
        onUpdate();
      } catch (_) {
        // Игнорируем единичный пропуск кадра
      } finally {
        _busyTick = false;
      }
    }

    // Первый кадр запрашиваем мгновенно, чтобы цифры ожили сразу по нажатию «Старт»
    pollOnce();
    _timer = Timer.periodic(interval, (_) => pollOnce());
  }

  void stopStreaming() {
    _timer?.cancel();
    _timer = null;
    _isStreaming = false;
    _isRecording = false;
  }

  void toggleRecording() {
    if (!_isRecording) {
      _recordedSession.clear();
      _isRecording = true;
    } else {
      _isRecording = false;
    }
  }

  void clearBuffer() {
    _buffer.clear();
  }

  /// Экспортирует записанную сессию (или текущий буфер) в CSV-формат,
  /// совместимый с Excel / Google Sheets / анализаторами логов VAG.
  String exportCsv({String? vehicleLabel, String? vin}) {
    final source = _recordedSession.isNotEmpty ? _recordedSession : _buffer;
    final buf = StringBuffer();
    buf.writeln('# Жора Диагност — VAG Live Data Log');
    if (vehicleLabel != null) buf.writeln('# Авто: $vehicleLabel');
    if (vin != null) buf.writeln('# VIN: $vin');
    buf.writeln(
      'Timestamp,Time_s,RPM,Speed_kmh,TargetBoost_bar,ActualBoost_bar,'
      'FuelRail_bar,OilTemp_C,DsgTemp_C,Battery_V,Retard_C1,Retard_C2,Retard_C3,Retard_C4',
    );
    if (source.isEmpty) return buf.toString();

    final t0 = source.first.timestamp;
    for (final f in source) {
      final dtSec = (f.timestamp.difference(t0).inMilliseconds / 1000.0).toStringAsFixed(2);
      final r = f.ignitionRetardCyl;
      buf.writeln(
        '${f.timestamp.toIso8601String()},$dtSec,${f.rpm},${f.speedKmh},'
        '${f.targetBoostBar.toStringAsFixed(2)},${f.actualBoostBar.toStringAsFixed(2)},'
        '${f.fuelRailBar},${f.oilTempC},${f.dsgTempC},${f.batteryVoltageV.toStringAsFixed(1)},'
        '${r[0].toStringAsFixed(1)},${r[1].toStringAsFixed(1)},${r[2].toStringAsFixed(1)},${r[3].toStringAsFixed(1)}',
      );
    }
    return buf.toString();
  }

  void dispose() {
    stopStreaming();
  }
}
