import '../transport/adapter_transport.dart';

/// Слой управления адаптером ELM327 / STN (Vgate vLinker, OBDLink, USB COM).
/// Отвечает за инициализацию шины CAN (500 кбит/с, 11-бит), адресацию блоков VAG,
/// многопакетную склейку ISO-TP (ISO 15765-2) и обработку UDS `7F xx 78` (Response Pending).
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
    await transport.sendCommand('ATL0'); // Выключить лишние переносы строк
    await transport.sendCommand('ATS1'); // Гарантировать пробелы между HEX-байтами
    await transport.sendCommand('ATH0'); // Без CAN-заголовков в ответе
    await transport.sendCommand('ATSP6'); // ISO 15765-4 CAN (11 bit, 500 kbaud)
    await transport.sendCommand('ATAL'); // Разрешить длинные ISO-TP сообщения
    await transport.sendCommand('ATCAF1'); // Автоформатирование ISO-TP
    await transport.sendCommand('ATST 64'); // Увеличенный таймаут ожидания ЭБУ (~400 мс)
  }

  /// Чтение текущего напряжения АКБ с разъёма OBD-II.
  Future<double> readBatteryVoltage() async {
    final raw = await transport.sendCommand('ATRV');
    final cleaned = raw.replaceAll(RegExp(r'[^0-9.]'), '');
    return double.tryParse(cleaned) ?? 12.0;
  }

  /// Переключение CAN-заголовков и ISO-TP Flow Control на конкретный блок VAG.
  Future<void> selectCanModule({
    required String txId,
    required String rxId,
  }) async {
    await transport.sendCommand('ATSH $txId');
    await transport.sendCommand('ATCRA $rxId');
    await transport.sendCommand('ATFCSH $txId');
    await transport.sendCommand('ATFCSD 30 00 00');
    await transport.sendCommand('ATFCSM 1');
  }

  /// Отправка UDS/OBD HEX-команды и разбор ответа (включая многопакетный ISO-TP и `7F xx 78`).
  Future<List<int>> sendHexBytes(String hexCommand, {int maxPendingRetries = 3}) async {
    var raw = await transport.sendCommand(hexCommand);
    var bytes = parseIsoTpResponse(raw);

    // Если блок ответил только `7F <SID> 78` (Response Pending — блок занят записью/проверкой),
    // даём ему паузу и повторяем запрос до получения реального ответа.
    var attempt = 0;
    while (isResponsePendingOnly(bytes) && attempt < maxPendingRetries) {
      attempt++;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      raw = await transport.sendCommand(hexCommand);
      bytes = parseIsoTpResponse(raw);
    }
    return bytes;
  }

  /// Проверяет, состоит ли ответ исключительно из UDS NRC `0x78` (Response Pending).
  static bool isResponsePendingOnly(List<int> bytes) {
    return bytes.length == 3 && bytes[0] == 0x7F && bytes[2] == 0x78;
  }

  /// Совместимый псевдоним для парсера ответов.
  static List<int> parseHexResponse(String raw) => parseIsoTpResponse(raw);

  /// Универсальный парсер ответов ELM327 / STN с поддержкой многопакетного ISO-TP (ISO 15765-2):
  /// 1. Однокадровый ответ (`62 22 03 02 B9 DA`).
  /// 2. Многокадровый ответ ELM327 (`014\n0: 62 F1 90 ...\n1: ...\n2: ...`) — даже в одну строку.
  /// 3. Сырой ISO-TP без `ATCAF1` (`10 14 62 F1 90 ...` + `21 ...` + `22 ...`).
  /// 4. Автоматически отфильтровывает промежуточные кадры `7F <SID> 78` (Response Pending),
  ///    если за ними следует финальный ответ блока.
  static List<int> parseIsoTpResponse(String raw) {
    // На реальных адаптерах первый ответ после ATSP6 часто начинается с `SEARCHING...` / `BUS INIT: OK`
    final upper = raw
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'SEARCHING\.{0,3}'), ' ')
        .replaceAll(RegExp(r'BUS\s+INIT:\s*(OK|\.{3})'), ' ')
        .trim();
    if (upper.isEmpty ||
        upper.contains('NO DATA') ||
        upper.contains('ERROR') ||
        upper.contains('UNABLE') ||
        upper.contains('STOPPED')) {
      return const [];
    }

    // Удаляем все промежуточные `7F <SID> 78`, если за ними есть полезный ответ
    final strippedPending = upper
        .replaceAll(RegExp(r'(^|[\r\n\s])7F\s+[0-9A-F]{2}\s+78(?=[\r\n\s]+[0-9A-F])'), ' ')
        .trim();

    // --- Вариант 1: ELM327 многопакетный формат с индексами кадров `0:`, `1:`, `2:` ---
    if (RegExp(r'\b[0-9A-F]:').hasMatch(strippedPending)) {
      return _parseIndexedElmMultiFrame(strippedPending);
    }

    // --- Вариант 2: Многострочный сырой ISO-TP (First Frame 1x yy + Consecutive 21/22...) ---
    final rawLines = strippedPending
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (rawLines.length > 1) {
      final firstLineBytes = _extractByteTokens(rawLines.first);
      if (firstLineBytes.length >= 3 && (firstLineBytes[0] & 0xF0) == 0x10) {
        return _parseRawIsoTpLines(rawLines);
      }
    }

    // --- Вариант 3: Обычный однокадровый ответ ---
    return _extractByteTokens(strippedPending);
  }

  /// Разбирает многокадровый ответ ELM327 вида:
  /// `014`
  /// `0: 62 F1 90 57 56 47`
  /// `1: 5A 5A 5A 35 4E 5A 4A`
  /// `2: 57 38 34 32 31 30 39`
  static List<int> _parseIndexedElmMultiFrame(String text) {
    int? declaredLength;
    final headerMatch = RegExp(r'^\s*([0-9A-F]{3})\b').firstMatch(text);
    if (headerMatch != null) {
      declaredLength = int.tryParse(headerMatch.group(1)!, radix: 16);
    }

    final frameMatches = RegExp(r'\b([0-9A-F]):').allMatches(text).toList();
    if (frameMatches.isEmpty) {
      return _extractByteTokens(text);
    }

    final frames = <(int seq, List<int> data)>[];
    for (var i = 0; i < frameMatches.length; i++) {
      final m = frameMatches[i];
      final seq = int.parse(m.group(1)!, radix: 16);
      final start = m.end;
      final end = (i + 1 < frameMatches.length) ? frameMatches[i + 1].start : text.length;
      final chunk = text.substring(start, end);
      frames.add((seq, _extractByteTokens(chunk)));
    }

    // Сборка данных в порядке следования кадров (учитывая циклический 0..F при длинных пакетах > 16 кадров)
    final assembled = <int>[];
    for (final frame in frames) {
      assembled.addAll(frame.$2);
    }

    if (declaredLength != null && declaredLength > 0 && assembled.length > declaredLength) {
      return assembled.sublist(0, declaredLength);
    }
    return assembled;
  }

  /// Разбирает сырые многострочные ISO-TP фреймы:
  /// `10 14 62 F1 90 57 56 47`
  /// `21 5A 5A 5A 35 4E 5A 4A`
  /// `22 57 38 34 32 31 30 39`
  static List<int> _parseRawIsoTpLines(List<String> lines) {
    final first = _extractByteTokens(lines.first);
    final declaredLength = ((first[0] & 0x0F) << 8) | first[1];
    final assembled = <int>[...first.sublist(2)];

    for (var i = 1; i < lines.length; i++) {
      final lineBytes = _extractByteTokens(lines[i]);
      if (lineBytes.isEmpty) continue;
      if ((lineBytes[0] & 0xF0) == 0x20) {
        assembled.addAll(lineBytes.sublist(1));
      } else {
        assembled.addAll(lineBytes);
      }
    }

    if (declaredLength > 0 && assembled.length > declaredLength) {
      return assembled.sublist(0, declaredLength);
    }
    return assembled;
  }

  static List<int> _extractByteTokens(String s) {
    // Разбираем только строго 2-символьные HEX-байты (не захватывая 3-символьные заголовки длины `014`)
    final matches = RegExp(r'(?<![0-9A-F:])[0-9A-F]{2}(?![0-9A-F:])').allMatches(s);
    return matches.map((m) => int.parse(m.group(0)!, radix: 16)).toList();
  }
}
