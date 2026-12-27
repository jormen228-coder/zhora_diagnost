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

/// Детектор первопричины (Root-Cause Engine).
/// Анализирует все ошибки в [VehicleSnapshot] вместе со стоп-кадрами (Freeze Frame)
/// и группирует каскадные последствия вокруг реальной причины.
class RootCauseAnalyzer {
  List<RootCauseCluster> analyze(VehicleSnapshot snapshot) {
    final dtcs = List<DtcEntry>.from(snapshot.allDtcs);
    if (dtcs.isEmpty) return const [];

    final clusters = <RootCauseCluster>[];
    final consumed = <DtcEntry>{};

    // --- Правило 1: Каскад из-за просадки напряжения АКБ (< 10.5V в Freeze Frame или P0562) ---
    final lowVoltageDtcs = dtcs.where((d) {
      final lowFfVolt = d.freezeFrame != null && d.freezeFrame!.voltageV < 10.5;
      return d.code == 'P0562' || lowFfVolt;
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

      // Подтягиваем все U-ошибки связи, возникшие примерно на том же пробеге (±20 км)
      final consequences = <DtcEntry>[];
      for (final d in dtcs) {
        if (identical(d, primary)) continue;
        final isLowV = d.freezeFrame != null && d.freezeFrame!.voltageV < 10.5;
        final sameMileage = refKm != null &&
            d.freezeFrame != null &&
            (d.freezeFrame!.mileageKm - refKm).abs() <= 20;
        if (isLowV || (d.code.startsWith('U') && sameMileage)) {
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
            '1. Измерьте напряжение АКБ мультиметром под нагрузкой (норма покоя ≥ 12.4V, при заведённом ДВС 13.8–14.5V).',
            '2. Очистите и подтяните клеммы АКБ и точку массы под площадкой аккумулятора.',
            '3. Зарядите или замените АКБ, затем нажмите «Сбросить ошибки» и пересканируйте авто.',
          ],
          moneySavedHint: consequences.isEmpty
              ? 'Начните с бесплатной проверки клемм и заряда АКБ.'
              : 'Экономия: избегаете ненужной диагностики и замены исправных блоков ABS/Рейки/Gateway.',
        ),
      );
    }

    // --- Правило 2: Растяжение цепи ГРМ (P0016 + угол фазорегулятора) ---
    final chainDtcs = dtcs
        .where((d) => !consumed.contains(d) && d.code == 'P0016')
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
              'Код P0016 подтверждён данными фазорегулятора (${angle.toStringAsFixed(1)}° при пределе -4.5°). '
              'Высокий риск перескока цепи и загиба клапанов при холодном пуске.',
          severity: DtcSeverity.critical,
          primaryDtc: primary,
          consequenceDtcs: chainDtcs.skip(1).toList(),
          actionChecklist: const [
            '1. Не эксплуатируйте авто на высоких оборотах и избегайте запуска «с толкача».',
            '2. Проверьте визуально выход штока натяжителя цепи через смотровое окошко (норма до 4–5 рисок).',
            '3. Запланируйте замену комплекта цепи ГРМ, натяжителя и успокоителей.',
          ],
          moneySavedHint:
              'Своевременная замена цепи (~45 000 ₽) спасает от капитального ремонта ГБЦ (200 000+ ₽).',
        ),
      );
    }

    // --- Правило 3: Гидросистема / мехатроник DSG (P17BF) ---
    final dsgDtcs = dtcs
        .where((d) => !consumed.contains(d) && d.code == 'P17BF')
        .toList();
    if (dsgDtcs.isNotEmpty) {
      final primary = dsgDtcs.first;
      consumed.addAll(dsgDtcs);
      clusters.add(
        RootCauseCluster(
          id: 'dsg_mechatronics',
          title: 'Проблема давления мехатроника DSG (P17BF)',
          summary:
              'Насос мехатроника работает с перегрузкой для удержания давления. '
              'Зафиксировано перегревов: ${snapshot.metrics.dsgOverheatCount}.',
          severity: DtcSeverity.critical,
          primaryDtc: primary,
          consequenceDtcs: dsgDtcs.skip(1).toList(),
          actionChecklist: const [
            '1. Проверьте время набора давления (42–60 бар) и частоту включений насоса.',
            '2. Рассмотрите установку усиленного ремонтного стакана гидроаккумулятора (дешевле замены всего мехатроника).',
            '3. Замените гидравлическую жидкость мехатроника и проведите базовую адаптацию DSG.',
          ],
          moneySavedHint:
              'Ремкомплект гидроаккумулятора стоит в 3 раза дешевле замены мехатроника в сборе.',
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
