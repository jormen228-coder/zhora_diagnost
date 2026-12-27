import '../models/dtc_entry.dart';

class VagDtcInfo {
  const VagDtcInfo({
    required this.title,
    required this.description,
    required this.severity,
    required this.possibleCauses,
    this.estimatedRepairRub,
  });

  final String title;
  final String description;
  final DtcSeverity severity;
  final List<String> possibleCauses;
  final String? estimatedRepairRub;
}

/// Декодер сырых UDS-кодов (ISO 15031-6 / SAE J2012) + локальный справочник VAG на русском.
class VagDtcDictionary {
  /// Конвертирует первые 2 байта 3-байтного UDS DTC в стандартный код (P0016, U1113 и т. д.).
  static String decodeStandardCode(int b0, int b1) {
    const prefixes = ['P', 'C', 'B', 'U'];
    final prefix = prefixes[(b0 >> 6) & 0x03];
    final digit1 = (b0 >> 4) & 0x03;
    final digit2 = b0 & 0x0F;
    final digit3 = (b1 >> 4) & 0x0F;
    final digit4 = b1 & 0x0F;
    return '$prefix$digit1'
        '${digit2.toRadixString(16).toUpperCase()}'
        '${digit3.toRadixString(16).toUpperCase()}'
        '${digit4.toRadixString(16).toUpperCase()}';
  }

  static const Map<String, VagDtcInfo> _catalog = {
    'P0016': VagDtcInfo(
      title: 'Несоответствие сигналов датчиков коленвала и распредвала (Банк 1)',
      description:
          'Классический признак сильного растяжения цепи ГРМ или перескока на двигателях TSI/TFSI.',
      severity: DtcSeverity.critical,
      possibleCauses: [
        'Растяжение цепи ГРМ / износ гидронатяжителя',
        'Заклинивание фазорегулятора или клапана N205',
        'Неисправность датчика положения распредвала G40',
      ],
      estimatedRepairRub: '35 000 – 65 000 ₽',
    ),
    'P0562': VagDtcInfo(
      title: 'Электропитание: слишком низкое напряжение бортсети',
      description:
          'Напряжение питания опускалось ниже критического порога (< 10.5V), из-за чего блоки могли временно терять связь.',
      severity: DtcSeverity.warning,
      possibleCauses: [
        'Разряженный или изношенный аккумулятор (АКБ)',
        'Окисление клемм или плохой контакт массы кузова',
        'Недозаряд генератора / регулятора напряжения',
      ],
      estimatedRepairRub: '0 – 15 000 ₽',
    ),
    'P17BF': VagDtcInfo(
      title: 'DSG: защита гидронасоса мехатроника от перегрузки',
      description:
          'Падение давления в гидросистеме мехатроника (частая болячка DQ200 — микротрещина корпуса гидроаккумулятора).',
      severity: DtcSeverity.critical,
      possibleCauses: [
        'Трещина плиты / стакана гидроаккумулятора мехатроника',
        'Износ насоса или утечка давления по уплотнениям',
        'Перегрев и деградация масла мехатроника',
      ],
      estimatedRepairRub: '40 000 – 85 000 ₽',
    ),
    'U1113': VagDtcInfo(
      title: 'Ограничение функциональности из-за полученной ошибки по шине',
      description:
          'Вторичная ошибка: блок ABS/ESP ограничил работу из-за неисправности или просадки питания в соседнем блоке.',
      severity: DtcSeverity.info,
      possibleCauses: [
        'Просадка напряжения бортсети при запуске',
        'Активная ошибка в ЭБУ двигателя или рулевой рейке',
      ],
      estimatedRepairRub: 'Часто не требует ремонта (следствие)',
    ),
    'U1121': VagDtcInfo(
      title: 'Шина данных CAN: отсутствует сообщение от соседнего блока',
      description:
          'Gateway или КП не получили вовремя пакет от другого ЭБУ. Часто возникает массово при слабом АКБ.',
      severity: DtcSeverity.info,
      possibleCauses: [
        'Кратковременная просадка напряжения АКБ',
        'Отключение разъёма при обслуживании',
        'Обрыв/окисление витой пары CAN-шины',
      ],
      estimatedRepairRub: 'Часто не требует ремонта (следствие)',
    ),
    'U0100': VagDtcInfo(
      title: 'Потеря связи с блоком управления двигателем (ECM/PCM)',
      description:
          'Блок рулевой рейки временно потерял связь с ЭБУ двигателя по шине CAN.',
      severity: DtcSeverity.warning,
      possibleCauses: [
        'Просадка напряжения при прокрутке стартером',
        'Реле главного питания ЭБУ двигателя (J271)',
        'Окисление проводки CAN-привода',
      ],
      estimatedRepairRub: '0 – 8 000 ₽',
    ),
  };

  static VagDtcInfo lookup(String code) {
    return _catalog[code] ??
        VagDtcInfo(
          title: 'Неисправность VAG ($code)',
          description:
              'Код не найден в локальном базовом словаре. Проверьте по заводской документации ELSA/ODIS.',
          severity: DtcSeverity.warning,
          possibleCauses: const ['Требуется расширенная проверка по стоп-кадру'],
        );
  }
}
