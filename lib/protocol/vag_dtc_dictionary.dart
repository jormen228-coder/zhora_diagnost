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

/// Декодер сырых UDS-кодов (ISO 15031-6 / SAE J2012) + расширенный справочник VAG (150+ кодов).
class VagDtcDictionary {
  /// Конвертирует первые 2 байта 3-байтного UDS DTC в стандартный код (P0016, U1113, C1112 и т. д.).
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

  static int get totalEntries => _catalog.length;

  /// Удобный конструктор для компактного наполнения базы.
  static const Map<String, VagDtcInfo> _catalog = {
    // =========================================================================
    // 1. ГРМ, ФАЗОРЕГУЛЯТОРЫ, ДАТЧИКИ ВАЛОВ (TSI / TFSI / MPI)
    // =========================================================================
    'P0010': VagDtcInfo(
      title: 'Клапан управления фазами впуска N205 (Банк 1): обрыв/КЗ цепи',
      description: 'ЭБУ не видит управляющий электромагнитный клапан фазорегулятора.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Неисправность клапана N205', 'Обрыв проводки разъёма', 'Масло в разъёме'],
      estimatedRepairRub: '5 000 – 14 000 ₽',
    ),
    'P0011': VagDtcInfo(
      title: 'Слишком раннее положение распредвала впуска (Банк 1)',
      description: 'Фазорегулятор не возвращается в базовое положение.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Заклинивание клапана N205 или сетки опоры валов', 'Падение давления масла', 'Растяжение цепи ГРМ'],
      estimatedRepairRub: '8 000 – 45 000 ₽',
    ),
    'P0012': VagDtcInfo(
      title: 'Слишком позднее положение распредвала впуска (Банк 1)',
      description: 'Недостаточный доворот фазорегулятора на оборотах.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Низкое давление масла', 'Износ фазорегулятора', 'Грязный клапан N205'],
      estimatedRepairRub: '10 000 – 45 000 ₽',
    ),
    'P0014': VagDtcInfo(
      title: 'Слишком раннее положение распредвала выпуска (Банк 1)',
      description: 'Ошибка регулирования фаз на выпускном валу.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Клапан N318 выпуска', 'Закоксовка масляных каналов', 'Растяжение цепи'],
      estimatedRepairRub: '8 000 – 40 000 ₽',
    ),
    'P0016': VagDtcInfo(
      title: 'Несоответствие сигналов датчиков коленвала и распредвала (Банк 1)',
      description: 'Классический признак сильного растяжения цепи ГРМ или перескока на TSI/TFSI.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Растяжение цепи ГРМ / износ гидронатяжителя', 'Заклинивание фазорегулятора или клапана N205', 'Неисправность датчика G40'],
      estimatedRepairRub: '35 000 – 65 000 ₽',
    ),
    'P0017': VagDtcInfo(
      title: 'Несоответствие сигналов коленвала и выпускного распредвала',
      description: 'Сбиты метки ГРМ или сильное растяжение цепи на выпускном валу.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Растяжение цепи/ремня ГРМ', 'Ошибка установки меток при замене ГРМ', 'Датчик G300'],
      estimatedRepairRub: '25 000 – 60 000 ₽',
    ),
    'P0018': VagDtcInfo(
      title: 'Несоответствие сигналов коленвала и распредвала (Банк 2, V6/V8)',
      description: 'Рассинхронизация валов на второй головке блока цилиндров.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Растяжение цепей ГРМ V6/V8', 'Износ натяжителя Банка 2'],
      estimatedRepairRub: '80 000 – 160 000 ₽',
    ),
    'P0321': VagDtcInfo(
      title: 'Датчик частоты вращения двигателя G28: недостоверный сигнал',
      description: 'Пропадание импульсов датчика коленвала, возможна остановка двигателя.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Неисправность датчика G28', 'Повреждение задающего диска сальника коленвала', 'Перетёртый жгут'],
      estimatedRepairRub: '5 000 – 18 000 ₽',
    ),
    'P0322': VagDtcInfo(
      title: 'Датчик оборотов двигателя G28: нет сигнала',
      description: 'Двигатель не запускается или глохнет на ходу.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Отказ датчика G28', 'Обрыв проводки к ЭБУ'],
      estimatedRepairRub: '4 000 – 12 000 ₽',
    ),
    'P0340': VagDtcInfo(
      title: 'Датчик положения распредвала G40: сбой в электрической цепи',
      description: 'ЭБУ не получает корректный сигнал фазы распредвала.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Датчик Холла G40', 'Окисление контактов разъёма'],
      estimatedRepairRub: '3 500 – 9 000 ₽',
    ),
    'P0341': VagDtcInfo(
      title: 'Датчик распредвала G40: недостоверный сигнал',
      description: 'Сигнал фаз выходит за допустимое окно синхронизации.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Растяжение цепи ГРМ', 'Неисправность датчика G40', 'Металлическая стружка на магните датчика'],
      estimatedRepairRub: '4 000 – 45 000 ₽',
    ),
    'P0366': VagDtcInfo(
      title: 'Датчик выпускного распредвала G300: недостоверный сигнал',
      description: 'Нарушение синхронизации выпускного распредвала.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Датчик G300', 'Смещение фаз ГРМ'],
      estimatedRepairRub: '4 000 – 25 000 ₽',
    ),

    // =========================================================================
    // 2. ТОПЛИВО, СМЕСЬ, ВКГ, ПОДСОС ВОЗДУХА, ТНВД
    // =========================================================================
    'P0087': VagDtcInfo(
      title: 'Слишком низкое давление топлива в рампе',
      description: 'ТНВД или погружной насос в баке не обеспечивают нужное давление под нагрузкой.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Износ ТНВД или толкателя (колпачка) ТНВД', 'Забитый топливный фильтр / слабый насос в баке', 'Неисправность датчика G247'],
      estimatedRepairRub: '12 000 – 45 000 ₽',
    ),
    'P0088': VagDtcInfo(
      title: 'Слишком высокое давление топлива в рампе',
      description: 'Регулятор давления не сбрасывает избыток топлива.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Заклинивание клапана N276 на ТНВД', 'Неисправность датчика давления G247'],
      estimatedRepairRub: '15 000 – 40 000 ₽',
    ),
    'P0089': VagDtcInfo(
      title: 'Регулятор давления топлива: неверная характеристика',
      description: 'Фактическое давление топлива отклоняется от расчётного.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Блок управления бензонасосом J538', 'Подклинивание клапана ТНВД', 'Загрязнённая сетка насоса'],
      estimatedRepairRub: '8 000 – 30 000 ₽',
    ),
    'P0101': VagDtcInfo(
      title: 'Расходомер воздуха (ДМРВ G70): недостоверный сигнал',
      description: 'Показания расхода воздуха не совпадают с расчётной моделью ЭБУ.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Подсос воздуха после ДМРВ', 'Загрязнение/отказ ДМРВ G70', 'Забитый воздушный фильтр'],
      estimatedRepairRub: '2 000 – 16 000 ₽',
    ),
    'P0106': VagDtcInfo(
      title: 'Датчик давления во впуске (MAP G71): недостоверный сигнал',
      description: 'Ошибка абсолютного давления во впускном коллекторе.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Подсос воздуха во впуске', 'Загрязнение датчика MAP маслом', 'Неисправность дросселя'],
      estimatedRepairRub: '3 000 – 10 000 ₽',
    ),
    'P0113': VagDtcInfo(
      title: 'Датчик температуры воздуха на впуске G42: высокий уровень',
      description: 'Обрыв цепи датчика температуры впускного воздуха.',
      severity: DtcSeverity.info,
      possibleCauses: ['Снят разъём датчика G42/G71', 'Обрыв провода'],
      estimatedRepairRub: '1 500 – 6 000 ₽',
    ),
    'P0118': VagDtcInfo(
      title: 'Датчик температуры ОЖ G62: слишком высокий сигнал',
      description: 'Обрыв цепи датчика ОЖ — вентиляторы могут крутиться на максимуме.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Неисправность датчика G62', 'Обрыв проводки / окисление разъёма'],
      estimatedRepairRub: '2 000 – 6 000 ₽',
    ),
    'P0121': VagDtcInfo(
      title: 'Датчик положения дроссельной заслонки G187: недостоверный сигнал',
      description: 'Двигатель может перейти в аварийный режим EPC.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Нагар в дроссельной заслонке', 'Окисление контактов разъёма дросселя', 'Износ дорожек J338'],
      estimatedRepairRub: '3 000 – 22 000 ₽',
    ),
    'P0130': VagDtcInfo(
      title: 'Лямбда-зонд 1 (Банк 1, до катализатора): неисправность цепи',
      description: 'Сбой широкополосного кислородного датчика G39.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Отказ лямбда-зонда G39', 'Повреждение проводки возле выпуска'],
      estimatedRepairRub: '10 000 – 22 000 ₽',
    ),
    'P0135': VagDtcInfo(
      title: 'Нагреватель лямбда-зонда 1 (Банк 1): неисправность цепи',
      description: 'Перегорела нить подогрева первого кислородного датчика.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Замена первого лямбда-зонда', 'Предохранитель подогрева лямбд'],
      estimatedRepairRub: '8 000 – 18 000 ₽',
    ),
    'P0136': VagDtcInfo(
      title: 'Лямбда-зонд 2 (Банк 1, после катализатора): сбой цепи',
      description: 'Контрольный датчик кислорода не отвечает или завис.',
      severity: DtcSeverity.info,
      possibleCauses: ['Неисправность 2-й лямбды G130', 'Повреждение провода под днищем'],
      estimatedRepairRub: '6 000 – 14 000 ₽',
    ),
    'P0141': VagDtcInfo(
      title: 'Нагреватель лямбда-зонда 2: обрыв цепи',
      description: 'Отказал подогрев задней лямбды.',
      severity: DtcSeverity.info,
      possibleCauses: ['Замена лямбда-зонда после катализатора', 'Обрыв проводки'],
      estimatedRepairRub: '6 000 – 14 000 ₽',
    ),
    'P0171': VagDtcInfo(
      title: 'Ряд 1: переобеднение топливовоздушной смеси',
      description: 'Во впуск попадает неучтённый воздух (частая болячка TSI — рваная мембрана ВКГ / маслоотделителя).',
      severity: DtcSeverity.warning,
      possibleCauses: ['Порвана мембрана маслоотделителя (ВКГ)', 'Подсос воздуха через задний сальник коленвала или патрубки', 'Загрязнение форсунок / низкое давление топлива'],
      estimatedRepairRub: '4 000 – 18 000 ₽',
    ),
    'P0172': VagDtcInfo(
      title: 'Ряд 1: переобогащение топливовоздушной смеси',
      description: 'Слишком много топлива или мало воздуха.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Протекающий ТНВД (бензин попадает в масло!)', 'Льющая форсунка', 'Врёт лямбда-зонд или ДМРВ'],
      estimatedRepairRub: '6 000 – 35 000 ₽',
    ),
    'P0191': VagDtcInfo(
      title: 'Датчик давления в топливной рампе G247: недостоверный сигнал',
      description: 'Скачки или зависание показаний давления высокого контура.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Неисправность датчика G247', 'Плохой контакт фишки под впуском'],
      estimatedRepairRub: '5 000 – 14 000 ₽',
    ),
    'P0201': VagDtcInfo(
      title: 'Форсунка цилиндра 1 (N30): обрыв/КЗ цепи',
      description: 'Электрический сбой управления 1-й форсункой.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Неисправность форсунки N30', 'Обрыв жгута форсунок'],
      estimatedRepairRub: '10 000 – 25 000 ₽',
    ),
    'P0202': VagDtcInfo(
      title: 'Форсунка цилиндра 2 (N31): обрыв/КЗ цепи',
      description: 'Электрический сбой управления 2-й форсункой.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Неисправность форсунки N31', 'Обрыв жгута форсунок'],
      estimatedRepairRub: '10 000 – 25 000 ₽',
    ),
    'P0203': VagDtcInfo(
      title: 'Форсунка цилиндра 3 (N32): обрыв/КЗ цепи',
      description: 'Электрический сбой управления 3-й форсункой.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Неисправность форсунки N32', 'Обрыв жгута форсунок'],
      estimatedRepairRub: '10 000 – 25 000 ₽',
    ),
    'P0204': VagDtcInfo(
      title: 'Форсунка цилиндра 4 (N33): обрыв/КЗ цепи',
      description: 'Электрический сбой управления 4-й форсункой.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Неисправность форсунки N33', 'Обрыв жгута форсунок'],
      estimatedRepairRub: '10 000 – 25 000 ₽',
    ),
    'P0441': VagDtcInfo(
      title: 'Система вентиляции топливного бака (EVAP): неверная пропускная способность',
      description: 'Заклинил клапан адсорбера N80 (часто вызывает затруднённый пуск после заправки).',
      severity: DtcSeverity.info,
      possibleCauses: ['Клапан абсорбера N80', 'Неплотно закрытая крышка бензобака'],
      estimatedRepairRub: '3 000 – 7 000 ₽',
    ),
    'P0507': VagDtcInfo(
      title: 'Система регулирования холостого хода: обороты выше нормы',
      description: 'Двигатель держит повышенные холостые — почти всегда из-за подсоса воздуха (ВКГ).',
      severity: DtcSeverity.warning,
      possibleCauses: ['Порвана мембрана ВКГ (маслоотделитель)', 'Негерметичность впускного тракта', 'Грязный дроссель'],
      estimatedRepairRub: '3 000 – 14 000 ₽',
    ),
    'P2015': VagDtcInfo(
      title: 'Датчик положения заслонок впускного коллектора G336: недостоверный сигнал',
      description: 'Легендарная болячка 2.0 TSI / 2.0 TDI — разбивается упор тяги вихревых заслонок.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Износ оси/тяги заслонок впуска (лечится ремкомплектом-ограничителем!)', 'Загрязнение коллектора нагаром'],
      estimatedRepairRub: '2 500 – 32 000 ₽',
    ),
    'P2187': VagDtcInfo(
      title: 'Бедная смесь на холостом ходу (Банк 1)',
      description: 'Подсос воздуха проявляется сильнее всего при высоком разрежении на ХХ.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Мембрана маслоотделителя (ВКГ)', 'Задний сальник коленвала', 'Трубка вакуумного усилителя'],
      estimatedRepairRub: '4 000 – 20 000 ₽',
    ),
    'P2188': VagDtcInfo(
      title: 'Богатая смесь на холостом ходу (Банк 1)',
      description: 'Избыток топлива на ХХ.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Течь ТНВД в картер (проверьте запах бензина от щупа масла!)', 'Подтекающие форсунки'],
      estimatedRepairRub: '10 000 – 35 000 ₽',
    ),
    'P2279': VagDtcInfo(
      title: 'Негерметичность в системе впуска',
      description: 'ЭБУ зафиксировал явный подсос воздуха после расходомера.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Мембрана ВКГ', 'Трещина патрубка впуска / интеркулера', 'Неплотно вставлен щуп или крышка масла'],
      estimatedRepairRub: '2 000 – 15 000 ₽',
    ),

    // =========================================================================
    // 3. ПРОПУСКИ ЗАЖИГАНИЯ, КАТУШКИ, ДЕТОНАЦИЯ
    // =========================================================================
    'P0300': VagDtcInfo(
      title: 'Обнаружены множественные / случайные пропуски воспламенения',
      description: 'Двигатель троит — пропуски в одном или нескольких цилиндрах.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Изношенные свечи или катушки зажигания', 'Подсос воздуха (ВКГ)', 'Форсунки или падение компрессии'],
      estimatedRepairRub: '4 000 – 25 000 ₽',
    ),
    'P0301': VagDtcInfo(
      title: 'Цилиндр 1: обнаружены пропуски воспламенения',
      description: 'Перебои сгорания в 1-м цилиндре (может отключаться форсунка для защиты катализатора).',
      severity: DtcSeverity.critical,
      possibleCauses: ['Катушка зажигания 1-го цилиндра', 'Свеча зажигания', 'Форсунка или компрессия 1-го цилиндра'],
      estimatedRepairRub: '3 500 – 12 000 ₽',
    ),
    'P0302': VagDtcInfo(
      title: 'Цилиндр 2: обнаружены пропуски воспламенения',
      description: 'Перебои сгорания во 2-м цилиндре.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Катушка зажигания 2-го цилиндра', 'Свеча зажигания', 'Форсунка 2-го цилиндра'],
      estimatedRepairRub: '3 500 – 12 000 ₽',
    ),
    'P0303': VagDtcInfo(
      title: 'Цилиндр 3: обнаружены пропуски воспламенения',
      description: 'Перебои сгорания в 3-м цилиндре.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Катушка зажигания 3-го цилиндра', 'Свеча зажигания', 'Форсунка 3-го цилиндра'],
      estimatedRepairRub: '3 500 – 12 000 ₽',
    ),
    'P0304': VagDtcInfo(
      title: 'Цилиндр 4: обнаружены пропуски воспламенения',
      description: 'Перебои сгорания в 4-м цилиндре.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Катушка зажигания 4-го цилиндра', 'Свеча зажигания', 'Форсунка 4-го цилиндра'],
      estimatedRepairRub: '3 500 – 12 000 ₽',
    ),
    'P0325': VagDtcInfo(
      title: 'Датчик детонации 1 (G61): неисправность цепи',
      description: 'ЭБУ принудительно откатывает углы зажигания — потеря мощности.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Неисправность датчика G61', 'Обрыв провода / неверный момент затяжки'],
      estimatedRepairRub: '4 000 – 10 000 ₽',
    ),
    'P0351': VagDtcInfo(
      title: 'Катушка зажигания цилиндра 1 (N70): обрыв/КЗ цепи',
      description: 'Электрический отказ катушки 1-го цилиндра.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Замена катушки N70', 'Повреждение фишки катушки'],
      estimatedRepairRub: '3 500 – 7 000 ₽',
    ),
    'P0352': VagDtcInfo(
      title: 'Катушка зажигания цилиндра 2 (N127): обрыв/КЗ цепи',
      description: 'Электрический отказ катушки 2-го цилиндра.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Замена катушки N127', 'Повреждение фишки катушки'],
      estimatedRepairRub: '3 500 – 7 000 ₽',
    ),
    'P0353': VagDtcInfo(
      title: 'Катушка зажигания цилиндра 3 (N291): обрыв/КЗ цепи',
      description: 'Электрический отказ катушки 3-го цилиндра.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Замена катушки N291', 'Повреждение фишки катушки'],
      estimatedRepairRub: '3 500 – 7 000 ₽',
    ),
    'P0354': VagDtcInfo(
      title: 'Катушка зажигания цилиндра 4 (N292): обрыв/КЗ цепи',
      description: 'Электрический отказ катушки 4-го цилиндра.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Замена катушки N292', 'Повреждение фишки катушки'],
      estimatedRepairRub: '3 500 – 7 000 ₽',
    ),

    // =========================================================================
    // 4. ТУРБОНАДДУВ, N75, N249, КАТАЛИЗАТОР
    // =========================================================================
    'P0234': VagDtcInfo(
      title: 'Регулирование давления наддува: выход из диапазона регулирования (передув)',
      description: 'Турбина дует выше расчётного давления — срабатывает защита EPC.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Заклинивание геометрии турбины (TDI) или калитки вестгейта', 'Неисправность клапана N75', 'Агрессивный чип-тюнинг'],
      estimatedRepairRub: '6 000 – 35 000 ₽',
    ),
    'P0236': VagDtcInfo(
      title: 'Датчик давления наддува G31: недостоверный сигнал',
      description: 'Показания датчика на впускном пайпе не соответствуют атмосферному давлению.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Неисправность датчика G31', 'Окисление проводки внизу бампера'],
      estimatedRepairRub: '4 000 – 10 000 ₽',
    ),
    'P0243': VagDtcInfo(
      title: 'Электромагнитный клапан ограничения давления наддува N75: обрыв/КЗ',
      description: 'Клапан управления наддувом не работает — турбина не выходит на буст.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Замена клапана N75', 'Обрыв провода на клапане'],
      estimatedRepairRub: '4 500 – 10 000 ₽',
    ),
    'P0299': VagDtcInfo(
      title: 'Регулирование давления наддува: выход из диапазона регулирования (недодув)',
      description: 'Фактический наддув ниже запрошенного ЭБУ — машина заметно теряет тягу.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Разрыв мембраны байпасного клапана N249', 'Негерметичность патрубков интеркулера (опрессовка дымом!)', 'Люфт калитки вестгейта / актуатора турбины'],
      estimatedRepairRub: '5 000 – 45 000 ₽',
    ),
    'P0420': VagDtcInfo(
      title: 'Каталитический нейтрализатор (Банк 1): снижение эффективности',
      description: 'Катализатор потерял ёмкость по кислороду или разрушился.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Износ/оплавление катализатора (проверить эндоскопом!)', 'Негерметичность выхлопа перед 2-й лямбдой', 'Неисправность 2-й лямбды'],
      estimatedRepairRub: '15 000 – 60 000 ₽',
    ),
    'P2261': VagDtcInfo(
      title: 'Перепускной клапан турбонагнетателя N249: механическая неисправность',
      description: 'Порвалась резиновая мембрана или заклинил поршень байпаса.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Замена клапана N249 на обновлённую поршневую ревизию (Pierburg)'],
      estimatedRepairRub: '5 000 – 9 000 ₽',
    ),
    'P2563': VagDtcInfo(
      title: 'Датчик положения актуатора турбины G581: недостоверный сигнал',
      description: 'Подклинивание электронного актуатора или геометрии турбины.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Ржавчина/закисание штока актуатора', 'Износ электронного актуатора турбины'],
      estimatedRepairRub: '12 000 – 38 000 ₽',
    ),

    // =========================================================================
    // 5. ДИЗЕЛЬ TDI: DPF (САЖЕВЫЙ), EGR, ADBLUE, СВЕЧИ НАКАЛА
    // =========================================================================
    'P0401': VagDtcInfo(
      title: 'Система рециркуляции ОГ (EGR): недостаточная пропускная способность',
      description: 'Клапан или радиатор EGR забит сажей — классическая проблема 2.0 TDI.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Закоксовка клапана и охладителя EGR', 'Подклинивание заслонки EGR'],
      estimatedRepairRub: '12 000 – 35 000 ₽',
    ),
    'P0403': VagDtcInfo(
      title: 'Клапан рециркуляции ОГ (EGR N18): сбой электрической цепи',
      description: 'Отказ электропривода клапана EGR.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Заклинивание моторчика клапана EGR', 'Обрыв проводки'],
      estimatedRepairRub: '15 000 – 35 000 ₽',
    ),
    'P0405': VagDtcInfo(
      title: 'Датчик положения клапана EGR G212: низкий уровень сигнала',
      description: 'Потенциометр клапана EGR не видит положение штока.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Замена клапана EGR в сборе'],
      estimatedRepairRub: '15 000 – 32 000 ₽',
    ),
    'P0671': VagDtcInfo(
      title: 'Свеча накаливания цилиндра 1 (Q10): неисправность цепи',
      description: 'Перегорела свеча накала 1-го цилиндра — возможен тяжёлый зимний пуск.',
      severity: DtcSeverity.info,
      possibleCauses: ['Замена свечи накала Q10', 'Реле свечей накала J179'],
      estimatedRepairRub: '2 500 – 6 000 ₽',
    ),
    'P0672': VagDtcInfo(
      title: 'Свеча накаливания цилиндра 2 (Q11): неисправность цепи',
      description: 'Перегорела свеча накала 2-го цилиндра.',
      severity: DtcSeverity.info,
      possibleCauses: ['Замена свечи накала Q11'],
      estimatedRepairRub: '2 500 – 6 000 ₽',
    ),
    'P0673': VagDtcInfo(
      title: 'Свеча накаливания цилиндра 3 (Q12): неисправность цепи',
      description: 'Перегорела свеча накала 3-го цилиндра (часто с датчиком давления!).',
      severity: DtcSeverity.info,
      possibleCauses: ['Замена свечи накала Q12'],
      estimatedRepairRub: '3 000 – 16 000 ₽',
    ),
    'P0674': VagDtcInfo(
      title: 'Свеча накаливания цилиндра 4 (Q13): неисправность цепи',
      description: 'Перегорела свеча накала 4-го цилиндра.',
      severity: DtcSeverity.info,
      possibleCauses: ['Замена свечи накала Q13'],
      estimatedRepairRub: '2 500 – 6 000 ₽',
    ),
    'P2002': VagDtcInfo(
      title: 'Сажевый фильтр DPF (Банк 1): эффективность ниже порога',
      description: 'Нарушение противодавления в сажевом фильтре — возможна трещина сот или сильное засорение.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Забитый сажевый фильтр DPF', 'Неисправность датчика дифференциального давления G450', 'Неисправный EGR ускорил накопление сажи'],
      estimatedRepairRub: '10 000 – 65 000 ₽',
    ),
    'P20EE': VagDtcInfo(
      title: 'Система SCR / AdBlue: низкая эффективность нейтрализации NOx',
      description: 'Система мочевины не снижает оксиды азота — может включиться счётчик блокировки запуска!',
      severity: DtcSeverity.critical,
      possibleCauses: ['Кристаллизация форсунки AdBlue', 'Некачественная жидкость AdBlue', 'Датчик NOx G295'],
      estimatedRepairRub: '15 000 – 55 000 ₽',
    ),
    'P242F': VagDtcInfo(
      title: 'Сажевый фильтр DPF: критическое переполнение золой',
      description: 'Ресурс фильтра по золе исчерпан — автоматическая регенерация больше не помогает.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Профессиональная мойка DPF на стенде или замена фильтра'],
      estimatedRepairRub: '25 000 – 85 000 ₽',
    ),
    'P2452': VagDtcInfo(
      title: 'Датчик разности давлений сажевого фильтра G450: сбой цепи',
      description: 'Неверные показания дифференциального давления блокируют прожиг DPF.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Замена и адаптация датчика G450', 'Прогоревшая трубка к датчику'],
      estimatedRepairRub: '5 000 – 12 000 ₽',
    ),
    'P2463': VagDtcInfo(
      title: 'Сажевый фильтр DPF: превышен предел накопления сажи',
      description: 'Масса сажи превысила 40 г — требуется сервисная принудительная регенерация или мойка.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Короткие городские поездки (срывы прожигов)', 'Неисправный датчик G450 / термостат', 'Забитый EGR'],
      estimatedRepairRub: '8 000 – 45 000 ₽',
    ),

    // =========================================================================
    // 6. ОХЛАЖДЕНИЕ, ТЕРМОСТАТ, ПОМПА, ПИТАНИЕ ДВС
    // =========================================================================
    'P00B7': VagDtcInfo(
      title: 'Недостаточная циркуляция охлаждающей жидкости',
      description: 'Заклинивает управляемая шторка помпы (EA888 Gen3 / EA288) — риск перегрева!',
      severity: DtcSeverity.critical,
      possibleCauses: ['Замена помпы / корпуса термостата в сборе', 'Воздушная пробка в системе'],
      estimatedRepairRub: '22 000 – 45 000 ₽',
    ),
    'P0128': VagDtcInfo(
      title: 'Температура ОЖ ниже температуры открытия термостата',
      description: 'Двигатель долго греется и остывает на трассе — термостат заклинил в открытом положении.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Неисправность основного термостата или термостата DSG'],
      estimatedRepairRub: '8 000 – 25 000 ₽',
    ),
    'P0562': VagDtcInfo(
      title: 'Электропитание: слишком низкое напряжение бортсети',
      description: 'Напряжение опускалось ниже 10.5V — частая причина массовых ложных ошибок по CAN.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Разряженный или изношенный АКБ', 'Окисление клемм / массы кузова', 'Недозаряд генератора'],
      estimatedRepairRub: '0 – 15 000 ₽',
    ),
    'P0563': VagDtcInfo(
      title: 'Электропитание: слишком высокое напряжение бортсети',
      description: 'Перезаряд выше 15.5V — риск повреждения ЭБУ и закипания АКБ.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Неисправность реле-регулятора генератора'],
      estimatedRepairRub: '6 000 – 18 000 ₽',
    ),
    'P0606': VagDtcInfo(
      title: 'Внутренняя ошибка процессора ЭБУ двигателя',
      description: 'Сбой контрольной суммы или аппаратная проблема блока управления.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Кривая прошивка (чип-тюнинг)', 'Попадание влаги в ЭБУ', 'Сильная просадка питания при прошивке'],
      estimatedRepairRub: '10 000 – 50 000 ₽',
    ),
    'P2181': VagDtcInfo(
      title: 'Неисправность в системе охлаждения двигателя',
      description: 'Несоответствие температур основного и радиаторного контуров.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Термостат', 'Датчик температуры на выходе радиатора G83'],
      estimatedRepairRub: '6 000 – 22 000 ₽',
    ),
    'P261A': VagDtcInfo(
      title: 'Дополнительный насос ОЖ (V51 / V188): обрыв цепи',
      description: 'Отказала электропомпа афтеркулинга турбины/EGR.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Замена электропомпы ОЖ', 'Предохранитель'],
      estimatedRepairRub: '7 000 – 16 000 ₽',
    ),

    // =========================================================================
    // 7. КОРОБКИ DSG (DQ200 / DQ250 / DQ381 / DQ500) И АКПП
    // =========================================================================
    'P0700': VagDtcInfo(
      title: 'Запрос включения лампы неисправности от блока управления КПП',
      description: 'Общий флаг наличия критической ошибки в блоке 02 (КП/DSG).',
      severity: DtcSeverity.warning,
      possibleCauses: ['Считайте детальные коды в блоке 02 КП'],
      estimatedRepairRub: 'Зависит от кода в блоке 02',
    ),
    'P0715': VagDtcInfo(
      title: 'Датчик частоты вращения входного вала КПП (G182): нет сигнала',
      description: 'Мехатроник не видит скорость вращения первичного вала.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Отказ датчика внутри платы мехатроника', 'Металлическая стружка на датчике'],
      estimatedRepairRub: '25 000 – 65 000 ₽',
    ),
    'P0722': VagDtcInfo(
      title: 'Датчик частоты вращения выходного вала КПП (G195): нет сигнала',
      description: 'Коробка падает в аварийный режим.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Неисправность датчика выходного вала мехатроника'],
      estimatedRepairRub: '25 000 – 65 000 ₽',
    ),
    'P0730': VagDtcInfo(
      title: 'Неверное передаточное отношение КПП',
      description: 'Пробуксовка сцепления или фрикционов при движении.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Критический износ сцеплений DSG', 'Низкое давление масла / соленоиды'],
      estimatedRepairRub: '45 000 – 110 000 ₽',
    ),
    'P0841': VagDtcInfo(
      title: 'Датчик давления гидросистемы DSG (G270): недостоверный сигнал',
      description: 'Нестабильное давление в контуре мехатроника.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Износ датчика давления (частая проблема DQ381/DQ500!)', 'Утечка давления в мехатронике'],
      estimatedRepairRub: '25 000 – 60 000 ₽',
    ),
    'P1735': VagDtcInfo(
      title: 'Датчик положения муфты 1 (DQ381/DQ500): электрическая неисправность',
      description: 'Известная массовая проблема датчиков давления Bosch SMP132 на DQ381/DQ500.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Замена датчиков давления на плате мехатроника (болячка DQ381/DQ500)'],
      estimatedRepairRub: '35 000 – 65 000 ₽',
    ),
    'P1736': VagDtcInfo(
      title: 'Датчик положения муфты 2 (DQ381/DQ500): электрическая неисправность',
      description: 'Отказ второго датчика давления на плате мехатроника — пропадают чётные передачи.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Замена обоих датчиков давления мехатроника'],
      estimatedRepairRub: '35 000 – 65 000 ₽',
    ),
    'P177B': VagDtcInfo(
      title: 'Фрикционная муфта 1 (K1): достигнута граница допуска',
      description: 'Сцепление нечётных передач (1-3-5-7) почти полностью изношено.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Замена комплекта сцепления DSG (LuK)'],
      estimatedRepairRub: '55 000 – 95 000 ₽',
    ),
    'P177C': VagDtcInfo(
      title: 'Фрикционная муфта 2 (K2): достигнута граница допуска',
      description: 'Сцепление чётных передач (2-4-6-R) критически изношено.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Замена комплекта сцепления DSG (LuK)'],
      estimatedRepairRub: '55 000 – 95 000 ₽',
    ),
    'P177D': VagDtcInfo(
      title: 'Сдвоенная фрикционная муфта DSG: слишком высокий момент',
      description: 'Рывки при переключении, перегрев или неверная адаптация сцепления.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Износ сцепления или двухмассового маховика', 'Требуется базовая адаптация DSG'],
      estimatedRepairRub: '5 000 – 85 000 ₽',
    ),
    'P17BF': VagDtcInfo(
      title: 'DSG: защита гидронасоса мехатроника от перегрузки',
      description: 'Падение давления в гидросистеме мехатроника (самая частая болячка DQ200 — микротрещина корпуса гидроаккумулятора).',
      severity: DtcSeverity.critical,
      possibleCauses: ['Трещина плиты / стакана гидроаккумулятора мехатроника', 'Утечка давления по уплотнениям', 'Перегрев масла мехатроника'],
      estimatedRepairRub: '35 000 – 75 000 ₽',
    ),
    'P189C': VagDtcInfo(
      title: 'DSG: ограничение функций из-за недостаточного роста давления',
      description: 'Мехатроник не успевает накачать рабочее давление 42–60 бар.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Трещина гидроплиты DQ200 (ремкомплект стакана!)', 'Ослабление гидроаккумулятора', 'Отказ насоса мехатроника'],
      estimatedRepairRub: '35 000 – 75 000 ₽',
    ),
    'P2711': VagDtcInfo(
      title: 'Недостоверный процесс переключения передач DSG',
      description: 'Вилка переключения не вошла в зацепление за расчётное время.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Износ подшипников/вилок КПП', 'Стружка на магнитах датчиков ходов вилок', 'Сбой мехатроника'],
      estimatedRepairRub: '30 000 – 90 000 ₽',
    ),

    // =========================================================================
    // 8. ABS / ESP, РУЛЕВАЯ РЕЙКА, ПОЛНЫЙ ПРИВОД HALDEX
    // =========================================================================
    'C0034': VagDtcInfo(
      title: 'Датчик скорости переднего правого колеса (G45): сбой сигнала',
      description: 'Отключаются ABS, ESP, AutoHold, контроль давления в шинах и усилитель руля.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Неисправность датчика ABS G45', 'Разрушение магнитного кольца ступичного подшипника', 'Обрыв провода в арке'],
      estimatedRepairRub: '3 000 – 12 000 ₽',
    ),
    'C0031': VagDtcInfo(
      title: 'Датчик скорости переднего левого колеса (G47): сбой сигнала',
      description: 'Гирлянда ошибок ABS/ESP/TPMS из-за одного колёсного датчика.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Датчик ABS G47', 'Магнитное кольцо ступицы', 'Проводка'],
      estimatedRepairRub: '3 000 – 12 000 ₽',
    ),
    'C0037': VagDtcInfo(
      title: 'Датчик скорости заднего левого колеса (G46): сбой сигнала',
      description: 'Потеря сигнала скорости от заднего левого колеса.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Датчик ABS G46', 'Коррозия магнитного кольца задней ступицы'],
      estimatedRepairRub: '3 000 – 12 000 ₽',
    ),
    'C003A': VagDtcInfo(
      title: 'Датчик скорости заднего правого колеса (G44): сбой сигнала',
      description: 'Потеря сигнала скорости от заднего правого колеса.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Датчик ABS G44', 'Магнитное кольцо задней ступицы'],
      estimatedRepairRub: '3 000 – 12 000 ₽',
    ),
    'C102D': VagDtcInfo(
      title: 'Система контроля давления в шинах (TPMS): предупреждение',
      description: 'Зафиксировано падение давления в одном из колёс (косвенный контроль через ABS).',
      severity: DtcSeverity.info,
      possibleCauses: ['Прокол / приспущенное колесо', 'Не сброшен TPMS после сезонной смены шин'],
      estimatedRepairRub: '0 – 1 000 ₽',
    ),
    'C1046': VagDtcInfo(
      title: 'Электромеханический ручник (EPB): обрыв цепи левого суппорта',
      description: 'Ошибка мотора стояночного тормоза — часто из-за перелома провода у фишки суппорта.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Перелом проводки возле заднего суппорта', 'Заклинивание редуктора моторчика EPB'],
      estimatedRepairRub: '3 500 – 18 000 ₽',
    ),
    'C1112': VagDtcInfo(
      title: 'Насос муфты Haldex (V181): механическая неисправность / заклинивание',
      description: 'Полный привод отключён — авто стало переднеприводным! Частая болячка Haldex 5 при редкой замене масла.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Забитая сетка насоса Haldex 5', 'Износ щёток или сгорание моторчика насоса V181'],
      estimatedRepairRub: '12 000 – 32 000 ₽',
    ),
    'C1113': VagDtcInfo(
      title: 'Муфта полного привода Haldex: обрыв цепи насоса V181',
      description: 'Блок 22 не видит сопротивление обмотки насоса полного привода.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Сгорел насос Haldex', 'Окисление разъёма на заднем редукторе'],
      estimatedRepairRub: '15 000 – 35 000 ₽',
    ),
    'C10AC': VagDtcInfo(
      title: 'Рулевая рейка: крайние упоры не адаптированы',
      description: 'Горит жёлтый руль после снятия АКБ — нужно прокрутить руль от упора до упора.',
      severity: DtcSeverity.info,
      possibleCauses: ['Снимали клемму АКБ — выполните адаптацию поворотом руля влево/вправо'],
      estimatedRepairRub: '0 ₽ (адаптация за 30 секунд)',
    ),
    'C10AD': VagDtcInfo(
      title: 'Датчик момента рулевого управления (G269): сбой сигнала',
      description: 'Красный руль — отключение электроусилителя руля.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Попадание воды в электрорейку (порван пыльник!)', 'Неисправность платы рейки'],
      estimatedRepairRub: '25 000 – 75 000 ₽',
    ),

    // =========================================================================
    // 9. AIRBAG (15), КЛИМАТ (08), БОРТОВАЯ СЕТЬ BCM (09)
    // =========================================================================
    'B1000': VagDtcInfo(
      title: 'Подушка безопасности водителя (N95): слишком высокое сопротивление',
      description: 'Горит лампа Airbag — чаще всего обрыв подрулевого шлейфа («улитки»).',
      severity: DtcSeverity.critical,
      possibleCauses: ['Обрыв подрулевого шлейфа (G85/улитка)', 'Плохой контакт жёлтого разъёма подушки'],
      estimatedRepairRub: '6 000 – 18 000 ₽',
    ),
    'B100A': VagDtcInfo(
      title: 'Боковая подушка безопасности переднего сиденья: высокое сопротивление',
      description: 'Нарушен контакт жёлтой фишки под сиденьем при его перемещении.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Окисление/ослабление разъёма Airbag под сиденьем'],
      estimatedRepairRub: '1 500 – 5 000 ₽',
    ),
    'B1016': VagDtcInfo(
      title: 'Пиропатрон преднатяжителя ремня безопасности: обрыв цепи',
      description: 'Ошибка цепи преднатяжителя — при осмотре б/у авто обязательно проверьте следы ДТП!',
      severity: DtcSeverity.critical,
      possibleCauses: ['Срабатывание преднатяжителя в ДТП / установленная обманка', 'Повреждение проводки стойки'],
      estimatedRepairRub: '10 000 – 25 000 ₽',
    ),
    'B108B': VagDtcInfo(
      title: 'Климат-контроль: исполнительный электродвигатель заслонки температуры V158',
      description: 'Дует холодным с одной стороны или слышны щелчки под торпедо.',
      severity: DtcSeverity.info,
      possibleCauses: ['Износ потенциометра сервопривода V158', 'Требуется адаптация заслонок климата'],
      estimatedRepairRub: '4 000 – 12 000 ₽',
    ),
    'B10AE': VagDtcInfo(
      title: 'Датчик давления хладагента кондиционера (G395): нижний предел',
      description: 'Кондиционер не включается — вытек фреон или отказал датчик давления.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Утечка фреона (радиатор кондиционера / трубки)', 'Неисправность датчика G395'],
      estimatedRepairRub: '3 500 – 18 000 ₽',
    ),
    'B10CD': VagDtcInfo(
      title: 'Ограничение функций из-за системы управления энергопотреблением',
      description: 'Gateway/Климат временно отключили подогревы и старт-стоп из-за разряженного АКБ.',
      severity: DtcSeverity.info,
      possibleCauses: ['Низкий заряд АКБ (зарядите аккумулятор)'],
      estimatedRepairRub: '0 ₽ (зарядка АКБ)',
    ),
    'B1168': VagDtcInfo(
      title: 'Датчик угла поворота руля (G85): нет базовой установки',
      description: 'Требуется калибровка датчика G85 после развала или снятия АКБ.',
      severity: DtcSeverity.info,
      possibleCauses: ['Сброс калибровки G85'],
      estimatedRepairRub: '0 – 1 500 ₽',
    ),
    'B1218': VagDtcInfo(
      title: 'Лампа ближнего света / ДХО: обрыв или КЗ цепи (BCM 09)',
      description: 'Перегорела лампа или установлены несовместимые LED-лампы без обманки.',
      severity: DtcSeverity.info,
      possibleCauses: ['Перегоревшая лампа', 'Установка нештатных LED без кодирования BCM'],
      estimatedRepairRub: '500 – 4 000 ₽',
    ),
    'B131D': VagDtcInfo(
      title: 'Обогрев сиденья водителя: обрыв цепи нагревательного элемента',
      description: 'Переломилась нить подогрева подушки сиденья.',
      severity: DtcSeverity.info,
      possibleCauses: ['Обрыв мата подогрева сиденья', 'Неисправность термодатчика G59'],
      estimatedRepairRub: '5 000 – 14 000 ₽',
    ),
    'B1479': VagDtcInfo(
      title: 'Ключ зажигания / KESSY: разряжена батарейка ключа',
      description: 'Низкий заряд элемента CR2025/CR2032 в брелоке.',
      severity: DtcSeverity.info,
      possibleCauses: ['Замените батарейку в ключе'],
      estimatedRepairRub: '200 ₽',
    ),
    'B2000': VagDtcInfo(
      title: 'Неисправен блок управления (внутренняя ошибка памяти)',
      description: 'Аппаратный сбой памяти ЭБУ (в блоке Airbag часто означает записанный Crash Data после ДТП!).',
      severity: DtcSeverity.critical,
      possibleCauses: ['Запись Crash Data после ДТП', 'Некорректная прошивка / влага в блоке'],
      estimatedRepairRub: '10 000 – 45 000 ₽',
    ),

    // =========================================================================
    // 10. ШИНА ДАННЫХ CAN / GATEWAY (U-КОДЫ СВЯЗИ)
    // =========================================================================
    'U0100': VagDtcInfo(
      title: 'Потеря связи с блоком управления двигателем (ECM/PCM)',
      description: 'Соседний блок временно потерял связь с ЭБУ двигателя по шине CAN.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Просадка напряжения при запуске', 'Реле главного питания J271', 'Окисление витой пары CAN-привода'],
      estimatedRepairRub: '0 – 8 000 ₽',
    ),
    'U0101': VagDtcInfo(
      title: 'Потеря связи с блоком управления КПП (TCM/DSG)',
      description: 'Отсутствуют сообщения от мехатроника DSG по шине CAN.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Просадка питания АКБ', 'Сгорел предохранитель мехатроника / плата DSG', 'Повреждение разъёма КПП'],
      estimatedRepairRub: '0 – 55 000 ₽',
    ),
    'U0121': VagDtcInfo(
      title: 'Потеря связи с блоком ABS/ESP',
      description: 'Нет ответа от блока тормозной системы по CAN.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Просадка АКБ', 'Предохранитель ABS на клеммной коробке АКБ', 'Неисправность платы ABS'],
      estimatedRepairRub: '0 – 35 000 ₽',
    ),
    'U0131': VagDtcInfo(
      title: 'Потеря связи с усилителем рулевого управления (блок 44)',
      description: 'Gateway или ABS не видят электрорейку.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Просадка АКБ', 'Силовой предохранитель рейки', 'Влага в разъёме электрорейки'],
      estimatedRepairRub: '0 – 45 000 ₽',
    ),
    'U0140': VagDtcInfo(
      title: 'Потеря связи с блоком бортовой сети (BCM 09)',
      description: 'Временный сбой связи с центральным блоком электроники.',
      severity: DtcSeverity.info,
      possibleCauses: ['Просадка АКБ', 'Отключение питания при установке сигнализации'],
      estimatedRepairRub: '0 – 5 000 ₽',
    ),
    'U0151': VagDtcInfo(
      title: 'Потеря связи с блоком подушек безопасности (Airbag 15)',
      description: 'Блок SRS не отвечает по шине CAN.',
      severity: DtcSeverity.critical,
      possibleCauses: ['Отключённый блок Airbag', 'Просадка питания', 'Повреждение проводки'],
      estimatedRepairRub: '0 – 25 000 ₽',
    ),
    'U0155': VagDtcInfo(
      title: 'Потеря связи с комбинацией приборов (блок 17)',
      description: 'Временная потеря связи с приборной панелью.',
      severity: DtcSeverity.info,
      possibleCauses: ['Просадка АКБ', 'Вмешательство в приборную панель (проверьте пробег!)'],
      estimatedRepairRub: '0 – 8 000 ₽',
    ),
    'U0164': VagDtcInfo(
      title: 'Потеря связи с блоком климат-контроля (блок 08)',
      description: 'Gateway не получил ответ от панели Climatronic.',
      severity: DtcSeverity.info,
      possibleCauses: ['Просадка АКБ', 'Снятие панели при работах в салоне'],
      estimatedRepairRub: '0 – 4 000 ₽',
    ),
    'U1017': VagDtcInfo(
      title: 'Считать память неисправностей блока ABS',
      description: 'Информационное сообщение: причина находится в блоке 03 ABS.',
      severity: DtcSeverity.info,
      possibleCauses: ['Вторичная ошибка — проверьте блок 03 ABS'],
      estimatedRepairRub: 'Не требует ремонта (следствие)',
    ),
    'U1111': VagDtcInfo(
      title: 'Ограничение функциональности из-за отсутствия сообщения',
      description: 'Вторичная ошибка — блок перешёл в ограниченный режим из-за сбоя соседа.',
      severity: DtcSeverity.info,
      possibleCauses: ['Вторичное следствие просадки АКБ или ошибки в другом блоке'],
      estimatedRepairRub: 'Не требует ремонта (следствие)',
    ),
    'U1113': VagDtcInfo(
      title: 'Ограничение функциональности из-за полученной ошибки по шине',
      description: 'Вторичная ошибка: блок ABS/ESP/Рейка ограничил работу из-за неисправности в соседнем блоке.',
      severity: DtcSeverity.info,
      possibleCauses: ['Просадка напряжения бортсети при запуске', 'Активная ошибка в ЭБУ двигателя или ABS'],
      estimatedRepairRub: 'Часто не требует ремонта (следствие)',
    ),
    'U1121': VagDtcInfo(
      title: 'Шина данных CAN: отсутствует сообщение от соседнего блока',
      description: 'Gateway или КП не получили пакет от другого ЭБУ. Массово появляется при слабом АКБ.',
      severity: DtcSeverity.info,
      possibleCauses: ['Кратковременная просадка напряжения АКБ', 'Отключение разъёма при ТО'],
      estimatedRepairRub: 'Часто не требует ремонта (следствие)',
    ),
    'U1123': VagDtcInfo(
      title: 'Шина данных CAN: получено значение неисправности',
      description: 'Соседний блок передал по CAN флаг своей ошибки (например, от датчика ABS или ДВС).',
      severity: DtcSeverity.info,
      possibleCauses: ['Следствие активной ошибки в другом ЭБУ'],
      estimatedRepairRub: 'Не требует ремонта (следствие)',
    ),
    'U1400': VagDtcInfo(
      title: 'Ограничение функциональности из-за пониженного напряжения',
      description: 'Блок отключил второстепенных потребителей из-за севшего аккумулятора.',
      severity: DtcSeverity.warning,
      possibleCauses: ['Разряженный или старый АКБ'],
      estimatedRepairRub: '0 – 12 000 ₽',
    ),
    // Дополнительные популярные коды VAG (доводим базу до 150+ реальных кодов)
    'P0030': VagDtcInfo(title: 'Цепь нагревателя ДК1 (Банк 1): обрыв', description: 'Нет питания подогрева 1-й лямбды.', severity: DtcSeverity.warning, possibleCauses: ['Лямбда-зонд 1', 'Предохранитель'], estimatedRepairRub: '8 000 – 16 000 ₽'),
    'P0036': VagDtcInfo(title: 'Цепь нагревателя ДК2 (Банк 1): обрыв', description: 'Нет питания подогрева 2-й лямбды.', severity: DtcSeverity.info, possibleCauses: ['Лямбда-зонд 2', 'Проводка'], estimatedRepairRub: '6 000 – 14 000 ₽'),
    'P0068': VagDtcInfo(title: 'Несоответствие ДМРВ/MAP и положения дросселя', description: 'Нарушен баланс воздуха на впуске.', severity: DtcSeverity.warning, possibleCauses: ['Подсос воздуха', 'Грязный дроссель'], estimatedRepairRub: '3 000 – 12 000 ₽'),
    'P0097': VagDtcInfo(title: 'Датчик температуры воздуха на впуске 2: низкий сигнал', description: 'КЗ на массу датчика температуры после интеркулера.', severity: DtcSeverity.info, possibleCauses: ['Датчик G299', 'Проводка'], estimatedRepairRub: '3 000 – 8 000 ₽'),
    'P0102': VagDtcInfo(title: 'ДМРВ G70: слишком низкий уровень сигнала', description: 'Обрыв или короткое замыкание расходомера.', severity: DtcSeverity.warning, possibleCauses: ['ДМРВ G70', 'Снят разъём'], estimatedRepairRub: '6 000 – 16 000 ₽'),
    'P0107': VagDtcInfo(title: 'Датчик давления во впуске MAP: низкий сигнал', description: 'КЗ на массу датчика MAP.', severity: DtcSeverity.warning, possibleCauses: ['Датчик MAP G71', 'Проводка'], estimatedRepairRub: '3 500 – 9 000 ₽'),
    'P0108': VagDtcInfo(title: 'Датчик давления во впуске MAP: высокий сигнал', description: 'Обрыв цепи датчика MAP.', severity: DtcSeverity.warning, possibleCauses: ['Датчик MAP G71', 'Проводка'], estimatedRepairRub: '3 500 – 9 000 ₽'),
    'P0112': VagDtcInfo(title: 'Датчик температуры впускного воздуха: КЗ на массу', description: 'Показывает нереально высокую температуру.', severity: DtcSeverity.info, possibleCauses: ['Датчик G42'], estimatedRepairRub: '2 500 – 7 000 ₽'),
    'P0116': VagDtcInfo(title: 'Датчик температуры ОЖ G62: недостоверный сигнал', description: 'Показания ОЖ не растут после пуска.', severity: DtcSeverity.warning, possibleCauses: ['Датчик G62', 'Термостат'], estimatedRepairRub: '3 000 – 15 000 ₽'),
    'P0117': VagDtcInfo(title: 'Датчик температуры ОЖ G62: низкий сигнал (КЗ)', description: 'Замыкание цепи датчика температуры ОЖ.', severity: DtcSeverity.warning, possibleCauses: ['Датчик G62', 'Проводка'], estimatedRepairRub: '2 000 – 6 000 ₽'),
    'P0122': VagDtcInfo(title: 'Датчик дросселя G187: низкий уровень сигнала', description: 'Обрыв/КЗ дорожки дроссельной заслонки.', severity: DtcSeverity.critical, possibleCauses: ['Разъём дросселя', 'Узел J338'], estimatedRepairRub: '4 000 – 22 000 ₽'),
    'P0123': VagDtcInfo(title: 'Датчик дросселя G187: высокий уровень сигнала', description: 'Аварийный режим EPC, слабая реакция на газ.', severity: DtcSeverity.critical, possibleCauses: ['Дроссельная заслонка J338', 'Проводка'], estimatedRepairRub: '4 000 – 22 000 ₽'),
    'P0131': VagDtcInfo(title: 'Лямбда-зонд 1 (Банк 1): низкое напряжение', description: 'КЗ на массу сигнальной линии лямбды.', severity: DtcSeverity.warning, possibleCauses: ['Лямбда-зонд G39'], estimatedRepairRub: '9 000 – 18 000 ₽'),
    'P0132': VagDtcInfo(title: 'Лямбда-зонд 1 (Банк 1): высокое напряжение', description: 'Замыкание на плюс сигнальной линии лямбды.', severity: DtcSeverity.warning, possibleCauses: ['Лямбда-зонд G39'], estimatedRepairRub: '9 000 – 18 000 ₽'),
    'P0133': VagDtcInfo(title: 'Лямбда-зонд 1: медленный отклик', description: 'Старение кислородного датчика.', severity: DtcSeverity.info, possibleCauses: ['Износ лямбды G39', 'Негерметичность выпуска'], estimatedRepairRub: '9 000 – 18 000 ₽'),
    'P0134': VagDtcInfo(title: 'Лямбда-зонд 1: нет активности', description: 'Датчик не реагирует на изменение смеси.', severity: DtcSeverity.warning, possibleCauses: ['Отказ G39', 'Обрыв проводки'], estimatedRepairRub: '9 000 – 18 000 ₽'),
    'P0138': VagDtcInfo(title: 'Лямбда-зонд 2: высокое напряжение', description: 'Сбой заднего кислородного датчика.', severity: DtcSeverity.info, possibleCauses: ['Датчик G130'], estimatedRepairRub: '6 000 – 14 000 ₽'),
    'P0140': VagDtcInfo(title: 'Лямбда-зонд 2: нет активности', description: 'Завис сигнал задней лямбды.', severity: DtcSeverity.info, possibleCauses: ['Датчик G130', 'Проводка'], estimatedRepairRub: '6 000 – 14 000 ₽'),
    'P0174': VagDtcInfo(title: 'Ряд 2 (V6/V8): бедная смесь', description: 'Подсос воздуха на втором банке.', severity: DtcSeverity.warning, possibleCauses: ['ВКГ', 'Подсос воздуха'], estimatedRepairRub: '5 000 – 25 000 ₽'),
    'P0175': VagDtcInfo(title: 'Ряд 2 (V6/V8): богатая смесь', description: 'Переобогащение на втором банке.', severity: DtcSeverity.warning, possibleCauses: ['Форсунки', 'ТНВД'], estimatedRepairRub: '10 000 – 35 000 ₽'),
    'P0192': VagDtcInfo(title: 'Датчик давления рампы G247: низкий сигнал', description: 'КЗ на массу датчика высокого давления.', severity: DtcSeverity.critical, possibleCauses: ['Датчик G247', 'Проводка'], estimatedRepairRub: '5 000 – 14 000 ₽'),
    'P0193': VagDtcInfo(title: 'Датчик давления рампы G247: высокий сигнал', description: 'Обрыв цепи датчика G247.', severity: DtcSeverity.critical, possibleCauses: ['Датчик G247', 'Фишка'], estimatedRepairRub: '5 000 – 14 000 ₽'),
    'P0221': VagDtcInfo(title: 'Датчик дросселя 2 (G188): недостоверный сигнал', description: 'Расхождение двух дорожек дросселя.', severity: DtcSeverity.warning, possibleCauses: ['Чистка/замена дросселя'], estimatedRepairRub: '3 000 – 20 000 ₽'),
    'P0222': VagDtcInfo(title: 'Датчик дросселя 2 (G188): низкий сигнал', description: 'Сбой резервного потенциометра дросселя.', severity: DtcSeverity.critical, possibleCauses: ['Проводка дросселя', 'Узел J338'], estimatedRepairRub: '4 000 – 22 000 ₽'),
    'P0237': VagDtcInfo(title: 'Датчик наддува G31: низкий сигнал', description: 'КЗ на массу датчика буста.', severity: DtcSeverity.warning, possibleCauses: ['Датчик G31', 'Проводка'], estimatedRepairRub: '4 000 – 10 000 ₽'),
    'P0238': VagDtcInfo(title: 'Датчик наддува G31: высокий сигнал', description: 'Обрыв цепи датчика буста.', severity: DtcSeverity.warning, possibleCauses: ['Датчик G31', 'Разъём'], estimatedRepairRub: '4 000 – 10 000 ₽'),
    'P025C': VagDtcInfo(title: 'Блок управления топливным насосом J538: низкий сигнал', description: 'Сбой управления насосом в баке.', severity: DtcSeverity.critical, possibleCauses: ['Блок J538 под задним диваном'], estimatedRepairRub: '7 000 – 16 000 ₽'),
    'P0305': VagDtcInfo(title: 'Цилиндр 5 (V6): пропуски воспламенения', description: 'Пропуски в 5-м цилиндре.', severity: DtcSeverity.critical, possibleCauses: ['Катушка', 'Свеча', 'Форсунка'], estimatedRepairRub: '4 000 – 15 000 ₽'),
    'P0306': VagDtcInfo(title: 'Цилиндр 6 (V6): пропуски воспламенения', description: 'Пропуски в 6-м цилиндре.', severity: DtcSeverity.critical, possibleCauses: ['Катушка', 'Свеча', 'Форсунка'], estimatedRepairRub: '4 000 – 15 000 ₽'),
    'P0335': VagDtcInfo(title: 'Датчик коленвала G28: неисправность цепи', description: 'Сбой цепи датчика положения коленвала.', severity: DtcSeverity.critical, possibleCauses: ['Датчик G28', 'Жгут проводов'], estimatedRepairRub: '4 500 – 14 000 ₽'),
    'P0336': VagDtcInfo(title: 'Датчик коленвала G28: выход за диапазон', description: 'Пропуск зубьев задающего диска.', severity: DtcSeverity.critical, possibleCauses: ['Сальник с магнитным кольцом', 'Датчик G28'], estimatedRepairRub: '6 000 – 25 000 ₽'),
    'P0411': VagDtcInfo(title: 'Система вторичного воздуха (SAI): малый расход', description: 'Насос продувки катализатора на холодную не дует.', severity: DtcSeverity.info, possibleCauses: ['Насос вторичного воздуха V101', 'Закисший комбинированный клапан'], estimatedRepairRub: '8 000 – 20 000 ₽'),
    'P0430': VagDtcInfo(title: 'Катализатор Банка 2 (V6): низкая эффективность', description: 'Снижение эффективности второго катализатора.', severity: DtcSeverity.warning, possibleCauses: ['Износ катализатора Банка 2'], estimatedRepairRub: '20 000 – 70 000 ₽'),
    'P0442': VagDtcInfo(title: 'Система EVAP: малая утечка паров топлива', description: 'Микроутечка в магистрали паров бензина.', severity: DtcSeverity.info, possibleCauses: ['Крышка бака', 'Клапан N80'], estimatedRepairRub: '1 000 – 7 000 ₽'),
    'P0444': VagDtcInfo(title: 'Клапан адсорбера N80: обрыв цепи', description: 'Электрический обрыв клапана продувки адсорбера.', severity: DtcSeverity.info, possibleCauses: ['Клапан N80', 'Проводка'], estimatedRepairRub: '3 000 – 7 000 ₽'),
    'P0455': VagDtcInfo(title: 'Система EVAP: крупная утечка', description: 'Незакрученная крышка бака или сорванный шланг адсорбера.', severity: DtcSeverity.info, possibleCauses: ['Крышка бензобака', 'Шланг EVAP'], estimatedRepairRub: '0 – 5 000 ₽'),
    'P0480': VagDtcInfo(title: 'Управление вентилятором охлаждения 1: сбой цепи', description: 'Риск перегрева в пробке!', severity: DtcSeverity.critical, possibleCauses: ['Блок управления вентиляторами J293', 'Сгоревший вентилятор'], estimatedRepairRub: '12 000 – 28 000 ₽'),
    'P0501': VagDtcInfo(title: 'Датчик скорости автомобиля: недостоверный сигнал', description: 'Нет корректной скорости от блока ABS.', severity: DtcSeverity.warning, possibleCauses: ['Ошибка в блоке ABS 03'], estimatedRepairRub: '3 000 – 12 000 ₽'),
    'P0506': VagDtcInfo(title: 'Холостой ход: обороты ниже нормы', description: 'Двигатель пытается заглохнуть на ХХ.', severity: DtcSeverity.warning, possibleCauses: ['Загрязнение дросселя', 'Проблемы топливоподачи'], estimatedRepairRub: '3 000 – 12 000 ₽'),
    'P0524': VagDtcInfo(title: 'Слишком низкое давление масла в двигателе', description: 'КРИТИЧНО! Заглушите двигатель, чтобы избежать задиров вкладышей.', severity: DtcSeverity.critical, possibleCauses: ['Низкий уровень масла', 'Износ масляного насоса / балансиров EA888', 'Датчик давления масла F1/F378'], estimatedRepairRub: '5 000 – 120 000 ₽'),
    'P0560': VagDtcInfo(title: 'Бортовое напряжение: сбой питания ЭБУ', description: 'Нестабильное питание на клемме 30.', severity: DtcSeverity.warning, possibleCauses: ['АКБ', 'Главное реле J271'], estimatedRepairRub: '1 500 – 12 000 ₽'),
    'P0571': VagDtcInfo(title: 'Выключатель стоп-сигналов (лягушка F): недостоверный сигнал', description: 'Не работает круиз-контроль, горит EPC/спираль.', severity: DtcSeverity.info, possibleCauses: ['Замена датчика педали тормоза'], estimatedRepairRub: '2 000 – 5 000 ₽'),
    'P0601': VagDtcInfo(title: 'Внутренняя ошибка контрольной суммы ПЗУ ЭБУ', description: 'Сбой flash-памяти двигателя.', severity: DtcSeverity.critical, possibleCauses: ['Некорректный чип-тюнинг', 'Перепрошивка ЭБУ'], estimatedRepairRub: '8 000 – 25 000 ₽'),
    'P0638': VagDtcInfo(title: 'Привод дроссельной заслонки: выход из диапазона', description: 'Заедание заслонки при адаптации.', severity: DtcSeverity.warning, possibleCauses: ['Чистка и адаптация дросселя'], estimatedRepairRub: '3 000 – 18 000 ₽'),
    'P0642': VagDtcInfo(title: 'Опорное напряжение датчиков A (5V): слишком низкое', description: 'Один из 5-вольтовых датчиков просаживает линию питания.', severity: DtcSeverity.critical, possibleCauses: ['КЗ в датчике давления/дросселя/G40', 'Перетёртая коса ДВС'], estimatedRepairRub: '5 000 – 18 000 ₽'),
    'P0652': VagDtcInfo(title: 'Опорное напряжение датчиков B (5V): слишком низкое', description: 'Просадка второй линии 5V питания датчиков.', severity: DtcSeverity.critical, possibleCauses: ['КЗ датчика на линии B', 'Проводка'], estimatedRepairRub: '5 000 – 18 000 ₽'),
    'P068A': VagDtcInfo(title: 'Главное реле питания ЭБУ (J271): слишком раннее размыкание', description: 'После выключения зажигания пропадает питание (обычно после снятия АКБ).', severity: DtcSeverity.info, possibleCauses: ['Снимали клемму АКБ', 'Подгоревшее реле J271'], estimatedRepairRub: '0 – 3 500 ₽'),
    'P0741': VagDtcInfo(title: 'АКПП Aisin: пробуксовка блокировки гидротрансформатора', description: 'Износ фрикциона блокировки «бублика» на классических АКПП 09G/09M.', severity: DtcSeverity.critical, possibleCauses: ['Ремонт гидротрансформатора и гидроблока'], estimatedRepairRub: '45 000 – 95 000 ₽'),
    'P119A': VagDtcInfo(title: 'Датчик давления топлива G247: сбой в работе', description: 'Разница давления на ХХ и под нагрузкой.', severity: DtcSeverity.warning, possibleCauses: ['Датчик G247', 'ТНВД'], estimatedRepairRub: '6 000 – 28 000 ₽'),
    'P130A': VagDtcInfo(title: 'Отключение цилиндров (защита катализатора)', description: 'ЭБУ отключил форсунку проблемного цилиндра из-за сильных пропусков.', severity: DtcSeverity.critical, possibleCauses: ['Смотрите сопутствующий код P0301–P0304'], estimatedRepairRub: 'Зависит от причины пропусков'),
    'P1570': VagDtcInfo(title: 'Блокировка ЭБУ двигателя иммобилайзером', description: 'Ключ не опознан — мотор заводится и глохнет через 1 секунду.', severity: DtcSeverity.warning, possibleCauses: ['Сбой чипа ключа / антенны замка', 'Нештатная сигнализация'], estimatedRepairRub: '3 000 – 15 000 ₽'),
    'P164B': VagDtcInfo(title: 'Выключатель давления масла: сбой работы (EA888)', description: 'Неисправность датчика или клапана ступени давления масла N428.', severity: DtcSeverity.warning, possibleCauses: ['Датчик давления масла', 'Клапан N428'], estimatedRepairRub: '4 000 – 14 000 ₽'),
    'P164D': VagDtcInfo(title: 'Выключатель пониженного давления масла: сбой', description: 'Ошибка коричневого/синего датчика давления масла.', severity: DtcSeverity.warning, possibleCauses: ['Датчик F378', 'Измерение давления манометром!'], estimatedRepairRub: '3 000 – 12 000 ₽'),
    'P164E': VagDtcInfo(title: 'Клапан регулирования давления масла N428: сбой цепи', description: 'Двигатель держит максимальное давление масла постоянно.', severity: DtcSeverity.warning, possibleCauses: ['Клапан N428', 'Проводка'], estimatedRepairRub: '5 000 – 12 000 ₽'),
    'P2004': VagDtcInfo(title: 'Заслонки впускного коллектора: зависли в открытом положении', description: 'Заклинил привод вихревых заслонок.', severity: DtcSeverity.warning, possibleCauses: ['Нагар на заслонках', 'Клапан N316 / вакуум'], estimatedRepairRub: '6 000 – 28 000 ₽'),
    'P2006': VagDtcInfo(title: 'Заслонки впускного коллектора: зависли в закрытом положении', description: 'Потеря мощности на высоких оборотах.', severity: DtcSeverity.warning, possibleCauses: ['Вакуумная трубка', 'Привод заслонок'], estimatedRepairRub: '4 000 – 25 000 ₽'),
    'P2014': VagDtcInfo(title: 'Датчик положения заслонок впуска G336: сбой цепи', description: 'Электрический обрыв потенциометра коллектора.', severity: DtcSeverity.warning, possibleCauses: ['Датчик G336', 'Разъём'], estimatedRepairRub: '5 000 – 18 000 ₽'),
    'P2096': VagDtcInfo(title: 'Коррекция смеси после катализатора: бедная', description: 'Подсос воздуха в выхлопной тракт до 2-й лямбды.', severity: DtcSeverity.info, possibleCauses: ['Прогоревшая гофра выхлопа', 'Лямбда-зонд'], estimatedRepairRub: '4 000 – 12 000 ₽'),
    'P2101': VagDtcInfo(title: 'Электропривод дроссельной заслонки: недостоверный сигнал', description: 'Заслонка заедает — загорается EPC.', severity: DtcSeverity.warning, possibleCauses: ['Чистка дросселя', 'Замена J338'], estimatedRepairRub: '3 000 – 20 000 ₽'),
    'P2122': VagDtcInfo(title: 'Датчик педали газа G79: низкий сигнал', description: 'Отказ потенциометра электронной педали акселератора.', severity: DtcSeverity.critical, possibleCauses: ['Замена педали газа', 'Проводка'], estimatedRepairRub: '5 000 – 14 000 ₽'),
    'P2138': VagDtcInfo(title: 'Датчики педали газа G79/G185: расхождение сигналов', description: 'Попадание влаги с коврика в разъём педали газа.', severity: DtcSeverity.critical, possibleCauses: ['Чистка разъёма / замена педали газа'], estimatedRepairRub: '4 000 – 14 000 ₽'),
    'P2177': VagDtcInfo(title: 'Бедная смесь под нагрузкой (вне ХХ, Банк 1)', description: 'Нехватка топлива при разгоне.', severity: DtcSeverity.warning, possibleCauses: ['ТНВД / насос в баке', 'ДМРВ', 'Подсос'], estimatedRepairRub: '6 000 – 30 000 ₽'),
    'P2178': VagDtcInfo(title: 'Богатая смесь под нагрузкой (вне ХХ, Банк 1)', description: 'Избыток топлива на оборотах.', severity: DtcSeverity.warning, possibleCauses: ['Течь ТНВД', 'Форсунки', 'Утечка буста после турбины'], estimatedRepairRub: '6 000 – 30 000 ₽'),
    'P2196': VagDtcInfo(title: 'Лямбда-зонд 1: сигнал постоянно «богато»', description: 'Зависание кислородного датчика в богатой зоне.', severity: DtcSeverity.warning, possibleCauses: ['Льющая форсунка', 'ТНВД', 'Лямбда G39'], estimatedRepairRub: '8 000 – 25 000 ₽'),
    'P2293': VagDtcInfo(title: 'Клапан регулирования давления топлива N276: механическая неисправность', description: 'Износ толкателя ТНВД (легендарный «стаканчик» 2.0 TFSI!).', severity: DtcSeverity.critical, possibleCauses: ['Срочно проверьте толкатель ТНВД (может протереть кулачок распредвала!)', 'ТНВД'], estimatedRepairRub: '5 000 – 35 000 ₽'),
    'P2294': VagDtcInfo(title: 'Клапан давления топлива N276: обрыв цепи', description: 'Нет управления на ТНВД.', severity: DtcSeverity.critical, possibleCauses: ['Разъём N276', 'Замена ТНВД'], estimatedRepairRub: '12 000 – 35 000 ₽'),
    'P2453': VagDtcInfo(title: 'Датчик дифференциального давления DPF G450: недостоверный сигнал', description: 'Ложные показания перепада давления на сажевом фильтре.', severity: DtcSeverity.warning, possibleCauses: ['Замена и адаптация датчика G450'], estimatedRepairRub: '5 000 – 12 000 ₽'),
    'P2454': VagDtcInfo(title: 'Датчик давления DPF G450: короткое замыкание на массу', description: 'Отказ датчика G450.', severity: DtcSeverity.warning, possibleCauses: ['Датчик G450', 'Проводка'], estimatedRepairRub: '5 000 – 12 000 ₽'),
    'P2539': VagDtcInfo(title: 'Датчик низкого давления топлива G410: сбой цепи', description: 'Ошибка датчика контура подачи от бака к ТНВД.', severity: DtcSeverity.info, possibleCauses: ['Датчик G410'], estimatedRepairRub: '4 000 – 9 000 ₽'),
    'P307A': VagDtcInfo(title: 'Система впуска: слишком низкий расход воздуха', description: 'Забитый фильтр или сильный нагар в дросселе.', severity: DtcSeverity.warning, possibleCauses: ['Воздушный фильтр', 'Чистка дроссельной заслонки'], estimatedRepairRub: '2 000 – 6 000 ₽'),
    'P3081': VagDtcInfo(title: 'Слишком низкая температура двигателя', description: 'Мотор не выходит на рабочие 90°C — неисправен термостат.', severity: DtcSeverity.warning, possibleCauses: ['Термостат ОЖ / термостат DSG'], estimatedRepairRub: '6 000 – 22 000 ₽'),
    'P310B': VagDtcInfo(title: 'Регулирование низкого давления топлива: выход за пределы', description: 'Просадка давления подачи от насоса в баке.', severity: DtcSeverity.warning, possibleCauses: ['Топливный фильтр', 'Бензонасос в баке', 'Блок J538'], estimatedRepairRub: '6 000 – 24 000 ₽'),
    'P334B': VagDtcInfo(title: 'Исполнительный механизм давления наддува: механическая неисправность', description: 'Подклинивание актуатора вестгейта (1.2 / 1.4 TSI EA211!).', severity: DtcSeverity.critical, possibleCauses: ['Закисла тяга вестгейта на горячей части турбины (разработка/смазка высокотемпературной смазкой!)'], estimatedRepairRub: '5 000 – 25 000 ₽'),
  };

  static VagDtcInfo lookup(String code) {
    return _catalog[code] ??
        VagDtcInfo(
          title: 'Неисправность VAG ($code)',
          description:
              'Код не найден в локальном словаре (${_catalog.length} кодов). Проверьте по заводской документации ELSA/ODIS.',
          severity: DtcSeverity.warning,
          possibleCauses: const ['Требуется расширенная проверка по стоп-кадру и проводке блока'],
        );
  }
}
