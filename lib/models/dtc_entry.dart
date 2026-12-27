/// Стоп-кадр (Freeze Frame) в момент возникновения ошибки.
class FreezeFrameData {
  const FreezeFrameData({
    required this.mileageKm,
    required this.voltageV,
    required this.engineRpm,
    required this.coolantTempC,
  });

  final int mileageKm;
  final double voltageV;
  final int engineRpm;
  final int coolantTempC;

  Map<String, dynamic> toJson() => {
        'mileageKm': mileageKm,
        'voltageV': voltageV,
        'engineRpm': engineRpm,
        'coolantTempC': coolantTempC,
      };
}

/// Статус ошибки согласно UDS (ISO 14229 statusOfDTC).
enum DtcSeverity { critical, warning, info }

/// Одна диагностическая ошибка (DTC), считанная из блока.
class DtcEntry {
  const DtcEntry({
    required this.ecuAddress,
    required this.ecuName,
    required this.code,
    required this.rawUdsHex,
    required this.statusByte,
    required this.title,
    required this.description,
    required this.severity,
    this.possibleCauses = const [],
    this.estimatedRepairRub,
    this.freezeFrame,
  });

  final String ecuAddress;
  final String ecuName;

  /// Человекочитаемый код (например, P0016, U1113, P0562).
  final String code;

  /// Сырой 3-байтный UDS код (например, 001600).
  final String rawUdsHex;

  /// Байт статуса UDS (бит 0 = testFailed/активна, бит 3 = confirmed).
  final int statusByte;

  final String title;
  final String description;
  final DtcSeverity severity;
  final List<String> possibleCauses;
  final String? estimatedRepairRub;
  final FreezeFrameData? freezeFrame;

  /// Ошибка активна прямо сейчас (бит 0 = 1).
  bool get isActive => (statusByte & 0x01) != 0;

  /// Ошибка подтверждена и сохранена в памяти (бит 3 = 1).
  bool get isConfirmed => (statusByte & 0x08) != 0;

  String get statusLabel => isActive ? 'Активна' : 'Спорадическая (в памяти)';

  Map<String, dynamic> toJson() => {
        'ecuAddress': ecuAddress,
        'code': code,
        'rawUdsHex': rawUdsHex,
        'statusByte': statusByte,
        'title': title,
        'isActive': isActive,
        if (freezeFrame != null) 'freezeFrame': freezeFrame!.toJson(),
      };
}
