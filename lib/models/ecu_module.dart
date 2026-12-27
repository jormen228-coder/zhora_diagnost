/// Описание электронного блока управления (ЭБУ) группы VAG.
class VagEcuDefinition {
  const VagEcuDefinition({
    required this.address,
    required this.name,
    required this.shortName,
    required this.txId,
    required this.rxId,
    required this.mapX,
    required this.mapY,
    this.supportsMileage = false,
    this.supportsCoding = false,
  });

  /// Классический адрес блока VAG (как в Васе Диагносте): 01, 02, 03, 08, 09, 15, 17, 19, 22, 44.
  final String address;
  final String name;
  final String shortName;

  /// CAN TX заголовок (команда ATSH) и RX фильтр (команда ATCRA).
  final String txId;
  final String rxId;

  /// Нормализованные координаты узла на 2D-схеме автомобиля (вид сверху, 0.0..1.0).
  final double mapX;
  final double mapY;

  final bool supportsMileage;
  final bool supportsCoding;
}

/// Расширенный список основных блоков VAG (платформы MQB / MLB / PQ35-UDS).
/// Координаты разведены в 5 аккуратных рядов без пересечений.
class VagEcuCatalog {
  static const List<VagEcuDefinition> standardModules = [
    VagEcuDefinition(
      address: '01',
      name: 'Электроника двигателя',
      shortName: 'Двигатель',
      txId: '7E0',
      rxId: '7E8',
      mapX: 0.50,
      mapY: 0.13,
      supportsMileage: true,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '03',
      name: 'Электроника тормозной системы (ABS/ESP)',
      shortName: 'ABS / ESP',
      txId: '713',
      rxId: '77D',
      mapX: 0.17,
      mapY: 0.27,
      supportsMileage: true,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '02',
      name: 'Электроника КП (DSG / АКПП)',
      shortName: 'КП / DSG',
      txId: '7E1',
      rxId: '7E9',
      mapX: 0.50,
      mapY: 0.27,
      supportsMileage: true,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '44',
      name: 'Усилитель рулевого управления',
      shortName: 'Рейка',
      txId: '712',
      rxId: '77C',
      mapX: 0.83,
      mapY: 0.27,
      supportsMileage: false,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '17',
      name: 'Комбинация приборов',
      shortName: 'Приборка',
      txId: '714',
      rxId: '77E',
      mapX: 0.27,
      mapY: 0.43,
      supportsMileage: true,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '08',
      name: 'Электроника климат-контроля (Climatronic)',
      shortName: 'Климат',
      txId: '746',
      rxId: '7B0',
      mapX: 0.73,
      mapY: 0.43,
      supportsMileage: false,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '09',
      name: 'Блок управления бортовой сети (BCM)',
      shortName: 'BCM 09',
      txId: '70E',
      rxId: '778',
      mapX: 0.17,
      mapY: 0.59,
      supportsMileage: false,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '15',
      name: 'Подушки безопасности (SRS / Airbag)',
      shortName: 'Airbag',
      txId: '715',
      rxId: '77F',
      mapX: 0.50,
      mapY: 0.59,
      supportsMileage: false,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '19',
      name: 'Диагностический интерфейс шин данных (Gateway)',
      shortName: 'Gateway',
      txId: '710',
      rxId: '77A',
      mapX: 0.83,
      mapY: 0.59,
      supportsMileage: false,
      supportsCoding: true,
    ),
    VagEcuDefinition(
      address: '22',
      name: 'Электроника полного привода (Haldex)',
      shortName: 'Haldex',
      txId: '717',
      rxId: '781',
      mapX: 0.50,
      mapY: 0.79,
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
