import '../models/dtc_entry.dart';
import '../models/vehicle_snapshot.dart';

/// Один выявленный кластер «Первопричина → следствия».
class RootCauseCluster {
  const RootCauseCluster({
    required this.id,
    required this.title,
    required this.summary,
    required this.severity,
    required this.primaryDtc,
    required this.consequenceDtcs,
    required this.actionChecklist,
    required this.moneySavedHint,
  });

  final String id;
  final String title;
  final String summary;
  final DtcSeverity severity;
  final DtcEntry? primaryDtc;
  final List<DtcEntry> consequenceDtcs;

  /// Пошаговый чек-лист проверки от самого дешёвого к дорогому.
  final List<String> actionChecklist;

  /// Подсказка, какие ненужные замены удалось избежать.
  final String moneySavedHint;

  int get totalAffectedCount =>
      (primaryDtc != null ? 1 : 0) + consequenceDtcs.length;
}

/// Детектор первопричины 2.0 (Root-Cause Engine).
/// Распознаёт 10+ комплексных диагностических паттернов VAG по связкам кодов,
/// стоп-кадрам (Freeze Frame) и живым DID-параметрам.
class RootCauseAnalyzer {
  List<RootCauseCluster> analyze(VehicleSnapshot snapshot) {
    final dtcs = List<DtcEntry>.from(snapshot.allDtcs);
    if (dtcs.isEmpty) return const [];

    final clusters = <RootCauseCluster>[];
    final consumed = <DtcEntry>{};

    // --- Паттерн 1: Каскад из-за просадки напряжения АКБ (< 10.5V в Freeze Frame или P0562 / U1400 / B10CD) ---
    final lowVoltageDtcs = dtcs.where((d) {
      final lowFfVolt = d.freezeFrame != null && d.freezeFrame!.voltageV < 10.5;
      return d.code == 'P0562' || d.code == 'U1400' || d.code == 'B10CD' || lowFfVolt;
    }).toList();

    if (lowVoltageDtcs.isNotEmpty) {
      DtcEntry primary = lowVoltageDtcs.first;
      for (final d in lowVoltageDtcs) {
        if (d.code == 'P0562') {
          primary = d;
          break;
        }
      }
      final refKm = primary.freezeFrame?.mileageKm;
      final minV = lowVoltageDtcs
          .map((d) => d.freezeFrame?.voltageV ?? snapshot.metrics.batteryVoltageV)
          .reduce((a, b) => a < b ? a : b);

      final consequences = <DtcEntry>[];
      for (final d in dtcs) {
        if (identical(d, primary)) continue;
        final isLowV = d.freezeFrame != null && d.freezeFrame!.voltageV < 10.5;
        final sameMileage = refKm != null &&
            d.freezeFrame != null &&
            (d.freezeFrame!.mileageKm - refKm).abs() <= 20;
        if (isLowV ||
            d.code == 'B10CD' ||
            d.code == 'U1400' ||
            (d.code.startsWith('U') && sameMileage)) {
          consequences.add(d);
        }
      }

      consumed.add(primary);
      consumed.addAll(consequences);

      clusters.add(
        RootCauseCluster(
          id: 'voltage_cascade',
          title: 'Просадка напряжения АКБ до ${minV.toStringAsFixed(1)}V',
          summary: consequences.isEmpty
              ? 'Зафиксировано низкое напряжение бортсети. Проверьте заряд АКБ и клеммы.'
              : 'Эта просадка питания вызвала сразу ${consequences.length} вторичных ошибок '
                  'связи в соседних блоках (${consequences.map((e) => e.ecuName).toSet().join(', ')}) '
                  'на одном пробеге. Менять датчики и блоки НЕ нужно!',
          severity: DtcSeverity.warning,
          primaryDtc: primary,
          consequenceDtcs: consequences,
          actionChecklist: const [
            '1. Измерьте напряжение АКБ под нагрузкой (покой ≥ 12.4V, при заведённом ДВС 13.8–14.5V).',
            '2. Очистите и подтяните клеммы АКБ и точку массы под площадкой аккумулятора.',
            '3. Зарядите или замените АКБ, нажмите «Сбросить ошибки» и пересканируйте авто.',
          ],
          moneySavedHint: consequences.isEmpty
              ? 'Начните с бесплатной проверки клемм и заряда АКБ.'
              : 'Экономия: избегаете ненужной диагностики и замены исправных блоков ABS/Рейки/Gateway.',
        ),
      );
    }

    // --- Паттерн 2: Растяжение цепи ГРМ (P0016 / P0017 / P0341) ---
    final chainDtcs = dtcs
        .where((d) =>
            !consumed.contains(d) &&
            const {'P0016', 'P0017', 'P0011', 'P0341'}.contains(d.code))
        .toList();
    if (chainDtcs.isNotEmpty) {
      final primary = chainDtcs.first;
      consumed.addAll(chainDtcs);
      final angle = snapshot.metrics.chainPhaseAngleDeg;
      clusters.add(
        RootCauseCluster(
          id: 'timing_chain',
          title: 'Критическое растяжение цепи ГРМ (${angle.toStringAsFixed(1)}°)',
          summary:
              'Коды синхронизации (${chainDtcs.map((e) => e.code).join(', ')}) подтверждены углом фазорегулятора '
              '${angle.toStringAsFixed(1)}° (предел -4.5°). Высокий риск перескока цепи при холодном пуске.',
          severity: DtcSeverity.critical,
          primaryDtc: primary,
          consequenceDtcs: chainDtcs.skip(1).toList(),
          actionChecklist: const [
            '1. Избегайте высоких оборотов и запуска с толкача.',
            '2. Проверьте выход штока гидронатяжителя через смотровое окошко (норма до 4–5 зубцов).',
            '3. Запланируйте замену комплекта цепи ГРМ, натяжителя и башмаков.',
          ],
          moneySavedHint:
              'Своевременная замена цепи (~45 000 ₽) спасает от капитального ремонта ГБЦ (200 000+ ₽).',
        ),
      );
    }

    // --- Паттерн 3: Мехатроник / давление DSG (P17BF / P189C / P1735 / P1736 / P177B / P177C) ---
    final dsgDtcs = dtcs
        .where((d) =>
            !consumed.contains(d) &&
            const {'P17BF', 'P189C', 'P1735', 'P1736', 'P177B', 'P177C', 'P0841'}.contains(d.code))
        .toList();
    if (dsgDtcs.isNotEmpty) {
      final primary = dsgDtcs.first;
      consumed.addAll(dsgDtcs);
      clusters.add(
        RootCauseCluster(
          id: 'dsg_mechatronics',
          title: 'Мехатроник / сцепление DSG (${dsgDtcs.map((e) => e.code).join(', ')})',
          summary:
              'Проблема гидросистемы или сцеплений КПП. Остаток сцеплений K1/K2: '
              '${snapshot.metrics.dsgClutch1RemainingPct}% / ${snapshot.metrics.dsgClutch2RemainingPct}%, '
              'зафиксировано перегревов: ${snapshot.metrics.dsgOverheatCount}.',
          severity: DtcSeverity.critical,
          primaryDtc: primary,
          consequenceDtcs: dsgDtcs.skip(1).toList(),
          actionChecklist: const [
            '1. Проверьте время набора давления (42–60 бар) и частоту включений насоса мехатроника.',
            '2. Для DQ200 рассмотрите усиленный ремонтный стакан гидроаккумулятора (в 3 раза дешевле замены мехатроника).',
            '3. Замените гидравлическое масло и выполните базовую адаптацию сцеплений.',
          ],
          moneySavedHint:
              'Ремонт гидроаккумулятора (~35 000 ₽) экономит до 80 000 ₽ против замены мехатроника в сборе.',
        ),
      );
    }

    // --- Паттерн 4: Подсос воздуха / порванная мембрана ВКГ (P0171 + P0507 / P2187 / P2279) ---
    final pcvDtcs = dtcs
        .where((d) =>
            !consumed.contains(d) &&
            const {'P0171', 'P0507', 'P2187', 'P2279'}.contains(d.code))
        .toList();
    if (pcvDtcs.isNotEmpty) {
      final primary = pcvDtcs.first;
      consumed.addAll(pcvDtcs);
      clusters.add(
        RootCauseCluster(
          id: 'pcv_air_leak',
          title: 'Подсос воздуха / мембрана ВКГ (${pcvDtcs.map((e) => e.code).join(', ')})',
          summary:
              'Связка бедной смеси и повышенных холостых оборотов — фирменный симптом порванной '
              'мембраны маслоотделителя (ВКГ) или негерметичности впуска на моторах VAG.',
          severity: DtcSeverity.warning,
          primaryDtc: primary,
          consequenceDtcs: pcvDtcs.skip(1).toList(),
          actionChecklist: const [
            '1. На заведённом двигателе попробуйте слегка приоткрыть маслозаливную крышку — если её сильно присасывает и мотор троит/свистит, мембрана ВКГ порвана.',
            '2. Сделайте опрессовку впуска дымогенератором (проверьте патрубки и задний сальник КВ).',
            '3. Замените мембрану или маслоотделитель в сборе (оригинал последней ревизии).',
          ],
          moneySavedHint:
              'Замена мембраны/ВКГ (~5 000 ₽) спасает от выдавливания заднего сальника коленвала (~28 000 ₽).',
        ),
      );
    }

    // --- Паттерн 5: Пропуски зажигания по цилиндрам (P0300 + P0301..P0304 + P130A) ---
    final misfireDtcs = dtcs
        .where((d) =>
            !consumed.contains(d) &&
            const {'P0300', 'P0301', 'P0302', 'P0303', 'P0304', 'P130A', 'P0351', 'P0352', 'P0353', 'P0354'}
                .contains(d.code))
        .toList();
    if (misfireDtcs.isNotEmpty) {
      final specific = misfireDtcs.where((d) => d.code != 'P0300' && d.code != 'P130A').toList();
      final primary = specific.isNotEmpty ? specific.first : misfireDtcs.first;
      final cylNum = RegExp(r'P030([1-6])').firstMatch(primary.code)?.group(1);
      consumed.addAll(misfireDtcs);

      clusters.add(
        RootCauseCluster(
          id: 'cylinder_misfire',
          title: cylNum != null
              ? 'Пропуски воспламенения в цилиндре №$cylNum (${misfireDtcs.map((e) => e.code).join(', ')})'
              : 'Множественные пропуски зажигания (${misfireDtcs.map((e) => e.code).join(', ')})',
          summary: cylNum != null
              ? 'Нарушено воспламенение в цилиндре $cylNum. В 80% случаев на VAG виновата катушка зажигания или свеча.'
              : 'Зафиксированы пропуски зажигания. Не ездите с мигающим Check Engine — несгоревший бензин расплавит катализатор!',
          severity: DtcSeverity.critical,
          primaryDtc: primary,
          consequenceDtcs: misfireDtcs.where((d) => !identical(d, primary)).toList(),
          actionChecklist: [
            if (cylNum != null)
              '1. Бесплатный тест за 5 минут: поменяйте местами катушку цилиндра №$cylNum с цилиндром №${cylNum == '1' ? '2' : '1'}, сбросьте ошибки и пересканируйте. Если ошибка «переехала» — меняйте катушку!'
            else
              '1. Выкрутите и осмотрите свечи зажигания (зазор, трещины изолятора, масло в колодцах).',
            '2. Если ошибка осталась в том же цилиндре — переставьте свечу на соседний цилиндр для проверки.',
            '3. Если не помогло — проверьте форсунку и замерьте компрессию в цилиндре.',
          ],
          moneySavedHint:
              'Перестановка катушки бесплатно и точно указывает на виновника без покупки лишних деталей.',
        ),
      );
    }

    // --- Паттерн 6: Недодув / передув турбины (P0299 / P0234 / P2261 / P0243 / P2563) ---
    final boostDtcs = dtcs
        .where((d) =>
            !consumed.contains(d) &&
            const {'P0299', 'P0234', 'P2261', 'P0243', 'P2563', 'P334B'}.contains(d.code))
        .toList();
    if (boostDtcs.isNotEmpty) {
      final primary = boostDtcs.first;
      consumed.addAll(boostDtcs);
      final isUnderboost = boostDtcs.any((d) => d.code == 'P0299' || d.code == 'P2261');
      clusters.add(
        RootCauseCluster(
          id: 'turbo_boost',
          title: isUnderboost
              ? 'Недодув турбины / утечка буста (${boostDtcs.map((e) => e.code).join(', ')})'
              : 'Ошибка регулирования наддува (${boostDtcs.map((e) => e.code).join(', ')})',
          summary:
              'Фактическое давление наддува не совпадает с запросом ЭБУ (откройте вкладку «Датчики» — на графике буста виден разрыв между запросом и фактом).',
          severity: DtcSeverity.critical,
          primaryDtc: primary,
          consequenceDtcs: boostDtcs.skip(1).toList(),
          actionChecklist: const [
            '1. Снимите и проверьте байпасный клапан N249 (на разрыв мембраны) — самая частая и дешёвая причина недодува.',
            '2. Проведите опрессовку впуска от турбины до дросселя (дымогенератор / давление 1 бар).',
            '3. Проверьте люфт калитки вестгейта и ход штока актуатора турбины.',
          ],
          moneySavedHint:
              'Проверка байпаса N249 (~6 000 ₽) и хомутов часто спасает от ненужного ремонта турбины за 60 000+ ₽.',
        ),
      );
    }

    // --- Паттерн 7: Дизель TDI — забитый сажевый фильтр DPF + EGR (P2002 / P2463 / P242F / P0401) ---
    final dpfDtcs = dtcs
        .where((d) =>
            !consumed.contains(d) &&
            const {'P2002', 'P2463', 'P242F', 'P2452', 'P2453', 'P0401', 'P0403'}.contains(d.code))
        .toList();
    if (dpfDtcs.isNotEmpty) {
      final primary = dpfDtcs.first;
      consumed.addAll(dpfDtcs);
      final sootText = snapshot.metrics.dpfSootMassG != null
          ? ' Текущая масса сажи: ${snapshot.metrics.dpfSootMassG!.toStringAsFixed(1)} г (порог 40 г).'
          : '';
      clusters.add(
        RootCauseCluster(
          id: 'tdi_dpf_egr',
          title: 'Переполнение сажевого фильтра DPF / EGR (${dpfDtcs.map((e) => e.code).join(', ')})',
          summary:
              'Классическая связка 2.0 TDI: неисправный EGR или срывы прожигов забили DPF сажей.$sootText',
          severity: DtcSeverity.critical,
          primaryDtc: primary,
          consequenceDtcs: dpfDtcs.skip(1).toList(),
          actionChecklist: const [
            '1. Проверьте показания датчика дифференциального давления G450 на заглушенном ДВС (должно быть ~0 гПа).',
            '2. Устраните причину срыва прожигов (проверьте термостат и клапан EGR).',
            '3. При саже > 45 г не запускайте прожиг на месте (риск пожара) — отдайте DPF на гидродинамическую мойку.',
          ],
          moneySavedHint:
              'Профессиональная мойка DPF (~18 000 ₽) + исправный датчик G450 сохраняют ресурс турбины.',
        ),
      );
    }

    // --- Паттерн 8: Отказ полного привода Haldex (C1112 / C1113) ---
    final haldexDtcs = dtcs
        .where((d) => !consumed.contains(d) && const {'C1112', 'C1113'}.contains(d.code))
        .toList();
    if (haldexDtcs.isNotEmpty) {
      final primary = haldexDtcs.first;
      consumed.addAll(haldexDtcs);
      clusters.add(
        RootCauseCluster(
          id: 'haldex_pump',
          title: 'Отключён полный привод — насос муфты Haldex (${primary.code})',
          summary:
              'Насос подкачки муфты Haldex заклинил или вышел из строя — автомобиль сейчас фактически переднеприводный!',
          severity: DtcSeverity.critical,
          primaryDtc: primary,
          consequenceDtcs: haldexDtcs.skip(1).toList(),
          actionChecklist: const [
            '1. Слейте масло из муфты Haldex и снимите насос V181 — осмотрите сетку-фильтр на слизь.',
            '2. Проверьте сопротивление и ток потребления насоса (норма 1–3 А; >5 А или обрыв = ремонт/замена).',
            '3. Промойте корпус муфты, залейте свежее масло Haldex (G060175A2) и выполните адаптацию насоса.',
          ],
          moneySavedHint:
              'Своевременная чистка сетки и замена масла раз в 30–40 тыс. км продлевает жизнь насосу в 3 раза.',
        ),
      );
    }

    // --- Паттерн 9: Датчик скорости колеса ABS (C0031 / C0034 / C0037 / C003A) ---
    final absWheelDtcs = dtcs
        .where((d) => !consumed.contains(d) && const {'C0031', 'C0034', 'C0037', 'C003A'}.contains(d.code))
        .toList();
    if (absWheelDtcs.isNotEmpty) {
      final primary = absWheelDtcs.first;
      consumed.addAll(absWheelDtcs);
      clusters.add(
        RootCauseCluster(
          id: 'abs_wheel_sensor',
          title: 'Датчик ABS колеса (${primary.code}) — причина «гирлянды» на приборке',
          summary:
              'Один неисправный датчик скорости колеса или магнитное кольцо ступицы одновременно отключают ABS, ESP, AutoHold и контроль шин.',
          severity: DtcSeverity.warning,
          primaryDtc: primary,
          consequenceDtcs: absWheelDtcs.skip(1).toList(),
          actionChecklist: const [
            '1. Снимите колесо и осмотрите проводку датчика ABS на предмет перетирания.',
            '2. Выкрутите датчик и проверьте магнитное кольцо ступичного подшипника на вздутие/коррозию.',
            '3. Замените датчик (ATE/Bosch) или ступицу с магнитным кольцом.',
          ],
          moneySavedHint:
              'Устраняет сразу 4–5 предупреждений на приборной панели заменой одного датчика за ~3 500 ₽.',
        ),
      );
    }

    // --- Паттерн 10: Катализатор (P0420 / P0430) ---
    final catDtcs = dtcs
        .where((d) => !consumed.contains(d) && const {'P0420', 'P0430'}.contains(d.code))
        .toList();
    if (catDtcs.isNotEmpty) {
      final primary = catDtcs.first;
      consumed.addAll(catDtcs);
      clusters.add(
        RootCauseCluster(
          id: 'catalyst_efficiency',
          title: 'Низкая эффективность катализатора (${primary.code})',
          summary:
              'Вторая лямбда повторяет синусоиду первой — катализатор изношен или есть подсос воздуха в выхлоп.',
          severity: DtcSeverity.warning,
          primaryDtc: primary,
          consequenceDtcs: catDtcs.skip(1).toList(),
          actionChecklist: const [
            '1. Проверьте герметичность гофры глушителя и стыков до 2-го лямбда-зонда.',
            '2. Осмотрите соты катализатора видеоэндоскопом на оплавление и разрушение.',
            '3. Не затягивайте с проверкой: крошка разрушенного катализатора опасна для ЦПГ.',
          ],
          moneySavedHint:
              'Проверка герметичности гофры (~3 000 ₽) иногда решает P0420 без замены катализатора.',
        ),
      );
    }

    // --- Остальные независимые ошибки ---
    for (final d in dtcs) {
      if (consumed.contains(d)) continue;
      consumed.add(d);
      clusters.add(
        RootCauseCluster(
          id: 'single_${d.ecuAddress}_${d.code}',
          title: '${d.code} — ${d.title}',
          summary: d.description,
          severity: d.severity,
          primaryDtc: d,
          consequenceDtcs: const [],
          actionChecklist: d.possibleCauses.isEmpty
              ? const ['Выполните детальную проверку по стоп-кадру и проводке блока.']
              : d.possibleCauses
                  .asMap()
                  .entries
                  .map((e) => '${e.key + 1}. Проверить: ${e.value}')
                  .toList(),
          moneySavedHint: d.estimatedRepairRub != null
              ? 'Ориентировочный бюджет ремонта: ${d.estimatedRepairRub}'
              : 'Уточните стоимость запчастей после визуальной проверки.',
        ),
      );
    }

    return clusters;
  }
}
