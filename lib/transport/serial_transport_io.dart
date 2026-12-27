import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

/// Поддержка проводных USB/COM OBD-II адаптеров на Windows (ELM327 USB, Vgate vLinker FS).
class SerialPortHelper {
  static bool get isSupported => Platform.isWindows;

  /// Возвращает список активных COM-портов в Windows (через встроенный .NET SerialPort).
  static Future<List<DiscoveredSerialPort>> listAvailablePorts() async {
    if (!Platform.isWindows) return const [];
    try {
      final res = await Process.run(
        'powershell',
        [
          '-NoProfile',
          '-Command',
          '[System.IO.Ports.SerialPort]::GetPortNames() | Sort-Object',
        ],
      );
      if (res.exitCode != 0) return const [];
      final lines = (res.stdout as String)
          .split(RegExp(r'[\r\n]+'))
          .map((l) => l.trim())
          .where((l) => l.toUpperCase().startsWith('COM'))
          .toList();
      return lines
          .map((p) => DiscoveredSerialPort(portName: p, description: 'Windows USB/COM порт'))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static AdapterTransport createTransport({
    required String portName,
    int baudRate = 115200,
  }) {
    if (!Platform.isWindows) {
      throw UnsupportedError('USB/COM-порты поддерживаются в Windows-версии приложения.');
    }
    return WindowsSerialAdapterTransport(portName: portName, baudRate: baudRate);
  }
}

/// Транспорт поверх последовательного USB/COM-порта Windows для ELM327 / Vgate vLinker FS.
/// Использует встроенный .NET `System.IO.Ports.SerialPort` без внешних C++ DLL.
class WindowsSerialAdapterTransport implements AdapterTransport {
  WindowsSerialAdapterTransport({
    required this.portName,
    this.baudRate = 115200,
  });

  final String portName;
  final int baudRate;

  final List<TransportLogEntry> _logs = [];
  bool _connected = false;
  Process? _bridgeProcess;
  StreamSubscription<String>? _stdoutSub;
  Completer<String>? _pending;

  @override
  String get name => '$portName ($baudRate baud) [USB/COM]';

  @override
  bool get isConnected => _connected;

  @override
  List<TransportLogEntry> get logs => List.unmodifiable(_logs);

  @override
  void clearLogs() => _logs.clear();

  @override
  Future<void> connect() async {
    final safePort = portName.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final script = '''
\$port = New-Object System.IO.Ports.SerialPort '$safePort', $baudRate, 'None', 8, 'One'
\$port.ReadTimeout = 3500
\$port.WriteTimeout = 2000
\$port.Open()
[Console]::Out.WriteLine('__READY__')
[Console]::Out.Flush()
try {
  while (\$null -ne (\$cmd = [Console]::In.ReadLine())) {
    if (\$cmd -eq '__EXIT__') { break }
    \$port.DiscardInBuffer()
    \$port.Write("\$cmd`r")
    \$sb = New-Object System.Text.StringBuilder
    \$sw = [System.Diagnostics.Stopwatch]::StartNew()
    while (\$sw.ElapsedMilliseconds -lt 4500) {
      try {
        \$ch = [char]\$port.ReadChar()
        if (\$ch -eq '>') { break }
        [void]\$sb.Append(\$ch)
      } catch [System.TimeoutException] {
        break
      }
    }
    \$out = \$sb.ToString().Replace("`r", " ").Replace("`n", " ").Trim()
    [Console]::Out.WriteLine("__RESP__:" + \$out)
    [Console]::Out.Flush()
  }
} finally {
  if (\$port.IsOpen) { \$port.Close() }
}
''';

    _log('RX', 'OPENING $safePort @ $baudRate baud...');
    _bridgeProcess = await Process.start(
      'powershell',
      ['-NoProfile', '-Command', script],
    );

    final readyCompleter = Completer<void>();
    _stdoutSub = _bridgeProcess!.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      if (line == '__READY__' && !readyCompleter.isCompleted) {
        readyCompleter.complete();
        return;
      }
      if (line.startsWith('__RESP__:')) {
        final payload = line.substring('__RESP__:'.length).trim();
        _log('RX', payload);
        final p = _pending;
        if (p != null && !p.isCompleted) {
          p.complete(payload);
        }
      }
    });

    await readyCompleter.future.timeout(
      const Duration(seconds: 6),
      onTimeout: () async {
        await disconnect();
        throw StateError('Не удалось открыть порт $safePort (занят или отключён).');
      },
    );
    _connected = true;
    _log('RX', 'CONNECTED $safePort');
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    try {
      _bridgeProcess?.stdin.writeln('__EXIT__');
    } catch (_) {}
    await _stdoutSub?.cancel();
    _stdoutSub = null;
    _bridgeProcess?.kill();
    _bridgeProcess = null;
    _log('RX', 'COM DISCONNECTED');
  }

  @override
  Future<String> sendCommand(String command) async {
    if (!_connected || _bridgeProcess == null) {
      throw StateError('USB/COM адаптер не подключён');
    }
    final clean = command.trim().toUpperCase();
    _log('TX', clean);

    final completer = Completer<String>();
    _pending = completer;
    _bridgeProcess!.stdin.writeln(clean);

    return completer.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        _pending = null;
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
