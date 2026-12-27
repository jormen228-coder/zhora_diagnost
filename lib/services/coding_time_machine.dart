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

/// Безопасный пресет популярной скрытой функции VAG (Long Coding Helper).
class VagCodingFeature {
  const VagCodingFeature({
    required this.id,
    required this.ecuAddress,
    required this.category,
    required this.title,
    required this.description,
    required this.byteIndex,
    required this.bitIndex,
  });

  final String id;
  final String ecuAddress;
  final String category;
  final String title;
  final String description;
  final int byteIndex;
  final int bitIndex;
}

/// Сервис Time Machine + Long Coding Helper для VAG (как в Васе Диагносте, но с автобэкапом).
class CodingTimeMachine {
  /// 20 популярных скрытых функций VAG по блокам 17, 09, 08 и 44.
  static const List<VagCodingFeature> allFeatures = [
    // --- Блок 17: Приборная панель ---
    VagCodingFeature(
      id: 'needle_sweep',
      ecuAddress: '17',
      category: 'Приборка',
      title: 'Тест стрелок при запуске (Staging)',
      description: 'Стрелки спидометра и тахометра проходят полный круг при включении зажигания.',
      byteIndex: 1,
      bitIndex: 0,
    ),
    VagCodingFeature(
      id: 'lap_timer',
      ecuAddress: '17',
      category: 'Приборка',
      title: 'Секундомер круга (Lap Timer)',
      description: 'Спортивный таймер круга и температура масла в меню БК.',
      byteIndex: 1,
      bitIndex: 3,
    ),
    VagCodingFeature(
      id: 'refuel_volume',
      ecuAddress: '17',
      category: 'Приборка',
      title: 'Свободное место в топливном баке (л)',
      description: 'Показывает на БК, сколько литров влезет до полного бака.',
      byteIndex: 10,
      bitIndex: 4,
    ),
    VagCodingFeature(
      id: 'seatbelt_chime_off',
      ecuAddress: '17',
      category: 'Приборка',
      title: 'Мягкое напоминание ремня безопасности',
      description: 'Изменяет звуковой сигнал непристёгнутого ремня на короткий (Блок 17, Байт 0, Бит 2).',
      byteIndex: 0,
      bitIndex: 2,
    ),
    VagCodingFeature(
      id: 'digital_speed_kmh',
      ecuAddress: '17',
      category: 'Приборка',
      title: 'Крупный цифровой спидометр на БК',
      description: 'Включает отображение текущей скорости крупными цифрами по центру.',
      byteIndex: 0,
      bitIndex: 4,
    ),
    VagCodingFeature(
      id: 'ignition_warning_door',
      ecuAddress: '17',
      category: 'Приборка',
      title: 'Отключить писк открытой двери при зажигании',
      description: 'Убирает раздражающий зуммер, когда открыта водительская дверь.',
      byteIndex: 4,
      bitIndex: 1,
    ),

    // --- Блок 09: Бортовая сеть (BCM) ---
    VagCodingFeature(
      id: 'cornering_fog',
      ecuAddress: '09',
      category: 'Свет и BCM',
      title: 'Подсветка поворотов ПТФ (Cornering)',
      description: 'При повороте руля или включении поворотника плавно загорается нужная противотуманка.',
      byteIndex: 14,
      bitIndex: 7,
    ),
    VagCodingFeature(
      id: 'coming_leaving_home',
      ecuAddress: '09',
      category: 'Свет и BCM',
      title: 'Функция Coming Home / Leaving Home через ПТФ',
      description: 'Подсвечивает дорогу к дому противотуманками вместо ксенона/LED, продлевая ресурс фар.',
      byteIndex: 12,
      bitIndex: 2,
    ),
    VagCodingFeature(
      id: 'comfort_turn_5',
      ecuAddress: '09',
      category: 'Свет и BCM',
      title: 'Комфортный поворотник (расширенный цикл)',
      description: 'Активирует расширенный режим мигания при лёгком касании рычажка.',
      byteIndex: 12,
      bitIndex: 5,
    ),
    VagCodingFeature(
      id: 'tear_drop_wiper',
      ecuAddress: '09',
      category: 'Свет и BCM',
      title: 'Дотирка капель дворниками (Tear-Drop)',
      description: 'Через 5 секунд после омывания стекла дворники делают один дополнительный взмах.',
      byteIndex: 1,
      bitIndex: 3,
    ),
    VagCodingFeature(
      id: 'rain_closing',
      ecuAddress: '09',
      category: 'Комфорт',
      title: 'Автозакрытие окон в дождь (Rain Closing)',
      description: 'Закрывает окна и люк при срабатывании датчика дождя на припаркованной машине.',
      byteIndex: 4,
      bitIndex: 5,
    ),
    VagCodingFeature(
      id: 'drl_handbrake_off',
      ecuAddress: '09',
      category: 'Свет и BCM',
      title: 'Гасить ДХО при поднятом ручнике',
      description: 'Удобно зимой на автозапуске и стоянке — дневные огни выключаются на ручнике.',
      byteIndex: 11,
      bitIndex: 0,
    ),
    VagCodingFeature(
      id: 'horn_lock_confirm',
      ecuAddress: '09',
      category: 'Комфорт',
      title: 'Короткий звуковой сигнал при закрытии ЦЗ',
      description: 'Тихий подтверждающий «пик» сирены при постановке на охрану.',
      byteIndex: 5,
      bitIndex: 1,
    ),
    VagCodingFeature(
      id: 'mirror_dip_reverse',
      ecuAddress: '09',
      category: 'Комфорт',
      title: 'Опускание правого зеркала при заднем ходе',
      description: 'Помогает видеть бордюр при параллельной парковке.',
      byteIndex: 4,
      bitIndex: 2,
    ),
    VagCodingFeature(
      id: 'emergency_brake_flash',
      ecuAddress: '09',
      category: 'Безопасность',
      title: 'Мигание стоп-сигналов при экстренном торможении',
      description: 'Активирует стробоскоп стоп-сигналов и аварийку при резком торможении > 60 км/ч.',
      byteIndex: 16,
      bitIndex: 1,
    ),

    // --- Блок 08: Климат-контроль (Climatronic) ---
    VagCodingFeature(
      id: 'blower_speed_auto',
      ecuAddress: '08',
      category: 'Климат',
      title: 'Отображение скорости вентилятора в режиме AUTO',
      description: 'Показывает горящими диодами реальную ступень обдува даже в автоматическом режиме.',
      byteIndex: 11,
      bitIndex: 6,
    ),
    VagCodingFeature(
      id: 'seat_heat_memory',
      ecuAddress: '08',
      category: 'Климат',
      title: 'Память подогрева передних сидений',
      description: 'Сохраняет выбранный уровень подогрева после выключения зажигания.',
      byteIndex: 3,
      bitIndex: 2,
    ),
    VagCodingFeature(
      id: 'auto_recirc_washer',
      ecuAddress: '08',
      category: 'Климат',
      title: 'Авторециркуляция при включении омывателя',
      description: 'Заслонка климата закрывается на 15 сек, чтобы запах омывайки не попадал в салон.',
      byteIndex: 5,
      bitIndex: 4,
    ),

    // --- Блок 44: Рулевая рейка ---
    VagCodingFeature(
      id: 'steering_dynamic_profile',
      ecuAddress: '44',
      category: 'Рулевое',
      title: 'Упругий «спортивный» профиль руля (Audi S-line)',
      description: 'Делает руль более информативным и плотным на трассовой скорости.',
      byteIndex: 0,
      bitIndex: 2,
    ),
    VagCodingFeature(
      id: 'tsc_torque_steer',
      ecuAddress: '44',
      category: 'Рулевое',
      title: 'Компенсация увода при разгоне (TSC)',
      description: 'Уменьшает силовое подруливание на мощных переднеприводных TSI/GTI.',
      byteIndex: 2,
      bitIndex: 0,
    ),
  ];

  static List<VagCodingFeature> get popularClusterFeatures =>
      featuresForEcu('17');

  static List<VagCodingFeature> featuresForEcu(String ecuAddress) =>
      allFeatures.where((f) => f.ecuAddress == ecuAddress).toList(growable: false);

  /// Ищет описание конкретного байта и бита (для Long Coding Helper).
  static VagCodingFeature? describeBit(String ecuAddress, int byteIndex, int bitIndex) {
    for (final f in allFeatures) {
      if (f.ecuAddress == ecuAddress &&
          f.byteIndex == byteIndex &&
          f.bitIndex == bitIndex) {
        return f;
      }
    }
    return null;
  }

  /// Проверяет, включён ли конкретный бит в HEX-строке кодировки.
  bool isBitEnabled(String codingHex, int byteIndex, int bitIndex) {
    final bytes = hexToBytes(codingHex);
    if (byteIndex < 0 || byteIndex >= bytes.length) return false;
    return ((bytes[byteIndex] >> bitIndex) & 0x01) == 1;
  }

  /// Возвращает новую HEX-строку кодировки с переключённым битом.
  String setBit(String codingHex, int byteIndex, int bitIndex, bool enabled) {
    final bytes = hexToBytes(codingHex);
    if (byteIndex < 0 || byteIndex >= bytes.length) return codingHex;
    if (enabled) {
      bytes[byteIndex] |= (1 << bitIndex);
    } else {
      bytes[byteIndex] &= ~(1 << bitIndex);
    }
    return bytesToHex(bytes);
  }

  /// Сравнивает две строки кодировки побайтово и возвращает список отличий.
  List<CodingByteDiff> diff(String oldHex, String newHex) {
    final a = hexToBytes(oldHex);
    final b = hexToBytes(newHex);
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

  static String formatHex(String hex) {
    final clean = hex.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    final parts = <String>[];
    for (var i = 0; i + 1 < clean.length; i += 2) {
      parts.add(clean.substring(i, i + 2));
    }
    return parts.join(' ');
  }

  static List<int> hexToBytes(String hex) {
    final clean = hex.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    final out = <int>[];
    for (var i = 0; i + 1 < clean.length; i += 2) {
      out.add(int.parse(clean.substring(i, i + 2), radix: 16));
    }
    return out;
  }

  static String bytesToHex(List<int> bytes) => bytes.map(_h2).join();

  static String _h2(int v) => (v & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0');
}
