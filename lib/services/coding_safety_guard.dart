import '../models/vehicle_snapshot.dart';

enum CodingSafetySeverity { ok, warning, blocked }

class CodingSafetyReport {
  const CodingSafetyReport({
    required this.severity,
    required this.message,
    this.checksum,
  });

  final CodingSafetySeverity severity;
  final String message;
  final String? checksum;

  bool get isBlocked => severity == CodingSafetySeverity.blocked;
  bool get hasWarning => severity == CodingSafetySeverity.warning;
}

/// Защита автомобиля VAG перед записью длинного кодирования (`UDS 2E 06 00`).
/// Проверяет:
/// 1. Напряжение АКБ (порог >= 11.8 V на реальном адаптере, чтобы ЭБУ не уснул во время записи).
/// 2. Валидность HEX-строки и точное совпадение длины с текущей кодировкой блока.
/// 3. Наличие заводского бэкапа Time Machine перед модификацией.
/// 4. Совпадение Part Number ЭБУ при откате из снимка (чтобы не записать чужую ревизию).
class CodingSafetyGuard {
  static const double minSafeBatteryVoltageV = 11.8;

  static final RegExp _hexOnly = RegExp(r'^[0-9A-F]+$');

  /// Вычисляет стабильную контрольную сумму (FNV-1a 32-bit hex) для всех кодировок снимка.
  static String computeCodingsChecksum(Map<String, String> codingsByModule) {
    if (codingsByModule.isEmpty) return '00000000';
    final keys = codingsByModule.keys.toList()..sort();
    final canonical = keys
        .map((k) => '$k:${codingsByModule[k]!.replaceAll(RegExp(r'\s+'), '').toUpperCase()}')
        .join('|');
    var hash = 0x811C9DC5;
    for (final unit in canonical.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).toUpperCase().padLeft(8, '0');
  }

  /// Проводит полный аудит безопасности перед записью кодировки в ЭБУ.
  static CodingSafetyReport evaluateWrite({
    required VehicleSnapshot currentSnapshot,
    required List<VehicleSnapshot> history,
    required String ecuAddress,
    required String newCodingHex,
    required bool isHardwareAdapter,
    String? sourcePartNumber,
  }) {
    final cleanNew = newCodingHex.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (cleanNew.isEmpty || cleanNew.length.isOdd || !_hexOnly.hasMatch(cleanNew)) {
      return const CodingSafetyReport(
        severity: CodingSafetySeverity.blocked,
        message: 'Некорректный формат HEX-кодировки — запись заблокирована.',
      );
    }

    final currentModule = currentSnapshot.modules
        .where((m) => m.address == ecuAddress)
        .firstOrNull;
    if (currentModule == null || !currentModule.reachable) {
      return CodingSafetyReport(
        severity: CodingSafetySeverity.blocked,
        message: 'Блок $ecuAddress не отвечает по шине CAN — запись заблокирована.',
      );
    }

    final currentHex = (currentModule.longCodingHex ?? '')
        .replaceAll(RegExp(r'\s+'), '')
        .toUpperCase();
    if (currentHex.isNotEmpty && currentHex.length != cleanNew.length) {
      return CodingSafetyReport(
        severity: CodingSafetySeverity.blocked,
        message: 'Длина новой кодировки (${cleanNew.length ~/ 2} Б) не совпадает '
            'с текущей (${currentHex.length ~/ 2} Б) — запись заблокирована.',
      );
    }

    // Проверка Part Number (при откате из архивного снимка)
    if (sourcePartNumber != null &&
        currentModule.partNumber != null &&
        sourcePartNumber.isNotEmpty &&
        currentModule.partNumber!.isNotEmpty &&
        sourcePartNumber != currentModule.partNumber) {
      return CodingSafetyReport(
        severity: CodingSafetySeverity.blocked,
        message: 'Несовпадение Part Number ЭБУ ($sourcePartNumber ≠ ${currentModule.partNumber}) — '
            'запись чужой кодировки заблокирована.',
      );
    }

    // Проверка наличия заводского бэкапа Time Machine
    final hasBackup = history.any((s) => (s.codingsByModule[ecuAddress] ?? '').isNotEmpty);
    if (!hasBackup && currentHex.isEmpty) {
      return CodingSafetyReport(
        severity: CodingSafetySeverity.blocked,
        message: 'Отсутствует бэкап Time Machine для блока $ecuAddress — сначала выполните Auto-Scan.',
      );
    }

    final checksum = computeCodingsChecksum(currentSnapshot.codingsByModule);
    final voltage = currentSnapshot.metrics.batteryVoltageV;

    // Проверка напряжения АКБ (< 11.8 V): жёсткий блок на реальном адаптере, предупреждение в эмуляторе
    if (voltage < minSafeBatteryVoltageV) {
      if (isHardwareAdapter) {
        return CodingSafetyReport(
          severity: CodingSafetySeverity.blocked,
          checksum: checksum,
          message: 'Низкое напряжение АКБ (${voltage.toStringAsFixed(1)} V < $minSafeBatteryVoltageV V)! '
              'Подключите зарядное устройство или заведите двигатель, чтобы не повредить ЭБУ при записи.',
        );
      }
      return CodingSafetyReport(
        severity: CodingSafetySeverity.warning,
        checksum: checksum,
        message: 'АКБ ${voltage.toStringAsFixed(1)} V (на живом авто запись блокируется ниже $minSafeBatteryVoltageV V)',
      );
    }

    return CodingSafetyReport(
      severity: CodingSafetySeverity.ok,
      checksum: checksum,
      message: 'Проверки безопасности пройдены (АКБ ${voltage.toStringAsFixed(1)} V, бэкап #$checksum).',
    );
  }
}
