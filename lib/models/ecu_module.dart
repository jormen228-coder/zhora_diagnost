/// Описание электронного блока управления (ЭБУ) группы VAG.
class VagEcuDefinition {
  const VagEcuDefinition({
    required this.address,
    required this.name,
    required this.shortName,
    required this.txId,
    required this.rxId,
    this.supportsMileage = false,
    this.supportsCoding = false,
  });

  /// Классический адрес блока VAG (как в Васе Диагносте): 01, 02, 03, 17, 19, 44.
  final String address;
  final String name;
  final String shortName;

  /// CAN TX заголовок (команда ATSH) и RX фильтр (команда ATCRA).
  final String txId;
  final String rxId;

  final bool supportsMileage;
  final bool supportsCoding;
}

/// Стандартный список основных блоков VAG (платформы MQB / MLB / PQ35-UDS).
class VagEcuCatalog {
  static const List<VagEcuDefinition> standardModules = [
    VagEcuDefinition(
      address: '01',
      name: 'Электроника двигателя',
      shortName: 'Двигатель',
      txId: '7E0',
      rxId: '7E8',
      supportsMileage: true,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '02',
      name: 'Электроника КП (DSG)',
      shortName: 'КП / DSG',
      txId: '7E1',
      rxId: '7E9',
      supportsMileage: true,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '03',
      name: 'Электроника тормозной системы (ABS/ESP)',
      shortName: 'ABS / ESP',
      txId: '713',
      rxId: '77D',
      supportsMileage: true,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '17',
      name: 'Комбинация приборов',
      shortName: 'Приборка',
      txId: '714',
      rxId: '77E',
      supportsMileage: true,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '19',
      name: 'Диагностический интерфейс шин данных (Gateway)',
      shortName: 'Gateway',
      txId: '710',
      rxId: '77A',
      supportsMileage: false,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '44',
      name: 'Усилитель рулевого управления',
      shortName: 'Рулевая рейка',
      txId: '712',
      rxId: '77C',
      supportsMileage: false,
      supportsCoding: true,
    ),
  ];

  static VagEcuDefinition? byAddress(String address) {
    for (final m in standardModules) {
      if (m.address == address) return m;
    }
    return null;
  }

  static VagEcuDefinition? byTxId(String txId) {
    final normalized = txId.trim().toUpperCase();
    for (final m in standardModules) {
      if (m.txId == normalized) return m;
    }
    return null;
  }
}
