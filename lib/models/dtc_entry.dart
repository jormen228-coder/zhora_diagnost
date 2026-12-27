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

  factory FreezeFrameData.fromJson(Map<String, dynamic> json) {
    return FreezeFrameData(
      mileageKm: (json['mileageKm'] as num?)?.toInt() ?? 0,
      voltageV: (json['voltageV'] as num?)?.toDouble() ?? 12.0,
      engineRpm: (json['engineRpm'] as num?)?.toInt() ?? 0,
      coolantTempC: (json['coolantTempC'] as num?)?.toInt() ?? 80,
    );
  }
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
        'ecuName': ecuName,
        'code': code,
        'rawUdsHex': rawUdsHex,
        'statusByte': statusByte,
        'title': title,
        'description': description,
        'severity': severity.name,
        'possibleCauses': possibleCauses,
        'estimatedRepairRub': estimatedRepairRub,
        if (freezeFrame != null) 'freezeFrame': freezeFrame!.toJson(),
      };

  factory DtcEntry.fromJson(Map<String, dynamic> json) {
    final sevName = json['severity'] as String? ?? 'warning';
    final sev = DtcSeverity.values.firstWhere(
      (e) => e.name == sevName,
      orElse: () => DtcSeverity.warning,
    );
    final ffJson = json['freezeFrame'] as Map<String, dynamic>?;
    return DtcEntry(
      ecuAddress: json['ecuAddress'] as String? ?? '01',
      ecuName: json['ecuName'] as String? ?? 'ЭБУ',
      code: json['code'] as String? ?? 'P0000',
      rawUdsHex: json['rawUdsHex'] as String? ?? '000000',
      statusByte: (json['statusByte'] as num?)?.toInt() ?? 0x08,
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      severity: sev,
      possibleCauses: (json['possibleCauses'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      estimatedRepairRub: json['estimatedRepairRub'] as String?,
      freezeFrame: ffJson != null ? FreezeFrameData.fromJson(ffJson) : null,
    );
  }
}
