/// Описание одного изменённого байта в длинном кодировании (Long Coding).
class CodingByteDiff {
  const CodingByteDiff({
    required this.byteIndex,
    required this.oldByteHex,
    required this.newByteHex,
  });

  final int byteIndex;
  final String oldByteHex;
  final String newByteHex;
}

/// Безопасный пресет популярной скрытой функции VAG (блок 17 — Приборная панель).
class VagCodingFeature {
  const VagCodingFeature({
    required this.id,
    required this.ecuAddress,
    required this.title,
    required this.description,
    required this.byteIndex,
    required this.bitIndex,
  });

  final String id;
  final String ecuAddress;
  final String title;
  final String description;
  final int byteIndex;
  final int bitIndex;
}

/// Сервис Time Machine для безопасного кодирования VAG:
/// сравнение байтов, чтение/переключение битов и откат к любому сохранённому снимку.
class CodingTimeMachine {
  static const List<VagCodingFeature> popularClusterFeatures = [
    VagCodingFeature(
      id: 'needle_sweep',
      ecuAddress: '17',
      title: 'Тест стрелок при запуске (Staging)',
      description: 'При включении зажигания стрелки спидометра и тахометра проходят полный круг (Блок 17, Байт 1, Бит 0).',
      byteIndex: 1,
      bitIndex: 0,
    ),
    VagCodingFeature(
      id: 'refuel_volume',
      ecuAddress: '17',
      title: 'Свободное место в топливном баке (л)',
      description: 'Показывает на бортовом компьютере, сколько литров можно залить до полного бака (Блок 17, Байт 10, Бит 4).',
      byteIndex: 10,
      bitIndex: 4,
    ),
    VagCodingFeature(
      id: 'lap_timer',
      ecuAddress: '17',
      title: 'Секундомер круга (Lap Timer)',
      description: 'Активирует спортивный таймер круга в меню приборной панели (Блок 17, Байт 1, Бит 3).',
      byteIndex: 1,
      bitIndex: 3,
    ),
  ];

  /// Проверяет, включён ли конкретный бит в HEX-строке кодировки.
  bool isBitEnabled(String codingHex, int byteIndex, int bitIndex) {
    final bytes = _hexToBytes(codingHex);
    if (byteIndex < 0 || byteIndex >= bytes.length) return false;
    return ((bytes[byteIndex] >> bitIndex) & 0x01) == 1;
  }

  /// Возвращает новую HEX-строку кодировки с переключённым битом.
  String setBit(String codingHex, int byteIndex, int bitIndex, bool enabled) {
    final bytes = _hexToBytes(codingHex);
    if (byteIndex < 0 || byteIndex >= bytes.length) return codingHex;
    if (enabled) {
      bytes[byteIndex] |= (1 << bitIndex);
    } else {
      bytes[byteIndex] &= ~(1 << bitIndex);
    }
    return _bytesToHex(bytes);
  }

  /// Сравнивает две строки кодировки побайтово и возвращает список отличий.
  List<CodingByteDiff> diff(String oldHex, String newHex) {
    final a = _hexToBytes(oldHex);
    final b = _hexToBytes(newHex);
    final maxLen = a.length > b.length ? a.length : b.length;
    final changes = <CodingByteDiff>[];
    for (var i = 0; i < maxLen; i++) {
      final va = i < a.length ? _h2(a[i]) : '--';
      final vb = i < b.length ? _h2(b[i]) : '--';
      if (va != vb) {
        changes.add(
          CodingByteDiff(byteIndex: i, oldByteHex: va, newByteHex: vb),
        );
      }
    }
    return changes;
  }

  /// Форматирует HEX-строку группами по 2 символа для удобного чтения.
  static String formatHex(String hex) {
    final clean = hex.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    final parts = <String>[];
    for (var i = 0; i + 1 < clean.length; i += 2) {
      parts.add(clean.substring(i, i + 2));
    }
    return parts.join(' ');
  }

  static List<int> _hexToBytes(String hex) {
    final clean = hex.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    final out = <int>[];
    for (var i = 0; i + 1 < clean.length; i += 2) {
      out.add(int.parse(clean.substring(i, i + 2), radix: 16));
    }
    return out;
  }

  static String _bytesToHex(List<int> bytes) => bytes.map(_h2).join();

  static String _h2(int v) => (v & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0');
}
