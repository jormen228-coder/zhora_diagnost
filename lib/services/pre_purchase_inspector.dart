import '../models/dtc_entry.dart';
import '../models/vehicle_snapshot.dart';

enum BuyerVerdictLevel { green, yellow, red }

enum CheckStatus { ok, warning, critical }

class BuyerCheckItem {
  const BuyerCheckItem({
    required this.title,
    required this.valueText,
    required this.details,
    required this.status,
    this.estimatedCostRub = 0,
  });

  final String title;
  final String valueText;
  final String details;
  final CheckStatus status;
  final int estimatedCostRub;
}

class PrePurchaseReport {
  const PrePurchaseReport({
    required this.verdict,
    required this.headline,
    required this.recommendation,
    required this.estimatedInvestmentRub,
    required this.checks,
    required this.mileageTable,
    required this.mileageDiscrepancyKm,
  });

  final BuyerVerdictLevel verdict;
  final String headline;
  final String recommendation;
  final int estimatedInvestmentRub;
  final List<BuyerCheckItem> checks;
  final Map<String, int> mileageTable;
  final int mileageDiscrepancyKm;

  /// Генерирует аккуратный текстовый отчёт для отправки в Telegram/WhatsApp или сохранения.
  String buildShareableText(VehicleSnapshot snapshot) {
    final buf = StringBuffer()
      ..writeln('=== ОТЧЁТ АВТОПОДБОРЩИКА «Жора Диагност» (VAG) ===')
      ..writeln('Авто: ${snapshot.vehicleLabel}')
      ..writeln('VIN: ${snapshot.vin}')
      ..writeln('Дата: ${snapshot.timestamp.toLocal().toString().substring(0, 16)}')
      ..writeln('Вердикт: $headline')
      ..writeln('Оценка ближайших вложений: ~${_fmtRub(estimatedInvestmentRub)} ₽')
      ..writeln('')
      ..writeln('--- Сверка пробега по блокам ---');
    mileageTable.forEach((module, km) {
      buf.writeln('• $module: ${_fmtNum(km)} км');
    });
    if (mileageDiscrepancyKm > 2000) {
      buf.writeln('! ОБНАРУЖЕНО РАСХОЖДЕНИЕ: ${_fmtNum(mileageDiscrepancyKm)} км (признак скрутки)');
    }
    buf
      ..writeln('')
      ..writeln('--- Детальные проверки ---');
    for (final c in checks) {
      final mark = switch (c.status) {
        CheckStatus.ok => '[OK]',
        CheckStatus.warning => '[ВНИМАНИЕ]',
        CheckStatus.critical => '[КРИТИЧНО]',
      };
      buf.writeln('$mark ${c.title}: ${c.valueText} — ${c.details}');
    }
    buf
      ..writeln('')
      ..writeln('Рекомендация: $recommendation');
    return buf.toString();
  }

  static String _fmtRub(int n) => _fmtNum(n);

  static String _fmtNum(int n) {
    final s = n.toString();
    final out = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) out.write(' ');
      out.write(s[i]);
    }
    return out.toString();
  }
}

/// Режим Автоподборщика VAG — проверка б/у авто за 1 клик.
class PrePurchaseInspector {
  PrePurchaseReport evaluate(VehicleSnapshot snapshot) {
    final checks = <BuyerCheckItem>[];
    var totalCostRub = 0;
    var redFlags = 0;
    var yellowFlags = 0;

    // 1. Сверка пробега по всем блокам (приборка vs ДВС / DSG / ABS)
    final mileages = snapshot.mileagesByModule;
    var discrepancyKm = 0;
    if (mileages.length >= 2) {
      final values = mileages.values.toList();
      final minKm = values.reduce((a, b) => a < b ? a : b);
      final maxKm = values.reduce((a, b) => a > b ? a : b);
      discrepancyKm = maxKm - minKm;
    }

    if (discrepancyKm > 2000) {
      redFlags += 2;
      checks.add(
        BuyerCheckItem(
          title: 'Сверка пробега по блокам',
          valueText: 'Расхождение ${PrePurchaseReport._fmtNum(discrepancyKm)} км!',
          details:
              'На приборной панели указан заниженный пробег по сравнению с ДВС/DSG/ABS. '
              'Высокая вероятность скрутки одометра.',
          status: CheckStatus.critical,
        ),
      );
    } else {
      checks.add(
        BuyerCheckItem(
          title: 'Сверка пробега по блокам',
          valueText: 'Совпадает (±$discrepancyKm км)',
          details: 'Пробеги в приборке, двигателе, DSG и ABS согласованы.',
          status: CheckStatus.ok,
        ),
      );
    }

    // 2. Пробег с момента последнего сброса ошибок (OBD Mode 01 PID 31)
    final distClear = snapshot.metrics.distanceSinceClearKm;
    if (distClear < 150) {
      redFlags++;
      checks.add(
        BuyerCheckItem(
          title: 'Давность сброса ошибок',
          valueText: '$distClear км назад',
          details:
              'Ошибки стирали совсем недавно (возможно, прямо перед вашим приездом!). '
              'Часть скрытых проблем ещё не успела проявиться повторно.',
          status: CheckStatus.critical,
        ),
      );
    } else if (distClear < 1000) {
      yellowFlags++;
      checks.add(
        BuyerCheckItem(
          title: 'Давность сброса ошибок',
          valueText: '$distClear км назад',
          details: 'Ошибки сбрасывались недавно. Уточните у продавца причину визита на сервис.',
          status: CheckStatus.warning,
        ),
      );
    } else {
      checks.add(
        BuyerCheckItem(
          title: 'Давность сброса ошибок',
          valueText: '${PrePurchaseReport._fmtNum(distClear)} км назад',
          details: 'Ошибки перед продажей не затирались — данные диагностики честные.',
          status: CheckStatus.ok,
        ),
      );
    }

    // 3. Растяжение цепи ГРМ (TSI / TFSI)
    final chainDeg = snapshot.metrics.chainPhaseAngleDeg;
    if (chainDeg <= -4.5) {
      redFlags++;
      totalCostRub += 50000;
      checks.add(
        BuyerCheckItem(
          title: 'Цепь ГРМ (угол фазорегулятора)',
          valueText: '${chainDeg.toStringAsFixed(1)}°',
          details: 'Критическое растяжение (предел -4.5°). Требуется срочная замена комплекта ГРМ.',
          status: CheckStatus.critical,
          estimatedCostRub: 50000,
        ),
      );
    } else if (chainDeg <= -3.5) {
      yellowFlags++;
      totalCostRub += 45000;
      checks.add(
        BuyerCheckItem(
          title: 'Цепь ГРМ (угол фазорегулятора)',
          valueText: '${chainDeg.toStringAsFixed(1)}°',
          details: 'Средний износ. Замена понадобится в ближайшие 10–15 тыс. км.',
          status: CheckStatus.warning,
          estimatedCostRub: 45000,
        ),
      );
    } else {
      checks.add(
        BuyerCheckItem(
          title: 'Цепь ГРМ (угол фазорегулятора)',
          valueText: '${chainDeg.toStringAsFixed(1)}°',
          details: 'В заводской норме (0 .. -3.5°). Запас ресурса отличный.',
          status: CheckStatus.ok,
        ),
      );
    }

    // 4. Состояние DSG (остаток сцеплений K1/K2 и перегревы)
    final minClutch = snapshot.metrics.dsgClutch1RemainingPct <
            snapshot.metrics.dsgClutch2RemainingPct
        ? snapshot.metrics.dsgClutch1RemainingPct
        : snapshot.metrics.dsgClutch2RemainingPct;
    final overheats = snapshot.metrics.dsgOverheatCount;
    if (minClutch < 40 || overheats >= 3) {
      redFlags++;
      totalCostRub += 75000;
      checks.add(
        BuyerCheckItem(
          title: 'Коробка DSG (сцепления и перегревы)',
          valueText: 'K1: ${snapshot.metrics.dsgClutch1RemainingPct}% / '
              'K2: ${snapshot.metrics.dsgClutch2RemainingPct}% • Перегревов: $overheats',
          details: 'Сильный износ сцеплений и/или перегревы. Вероятны скорые вложения в DSG.',
          status: CheckStatus.critical,
          estimatedCostRub: 75000,
        ),
      );
    } else if (minClutch < 60 || overheats > 0) {
      yellowFlags++;
      totalCostRub += 25000;
      checks.add(
        BuyerCheckItem(
          title: 'Коробка DSG (сцепления и перегревы)',
          valueText: 'K1: ${snapshot.metrics.dsgClutch1RemainingPct}% / '
              'K2: ${snapshot.metrics.dsgClutch2RemainingPct}% • Перегревов: $overheats',
          details: 'Умеренный износ. Рекомендуется замена масла и тест-драйв на прогретой КПП.',
          status: CheckStatus.warning,
          estimatedCostRub: 25000,
        ),
      );
    } else {
      checks.add(
        BuyerCheckItem(
          title: 'Коробка DSG (сцепления и перегревы)',
          valueText: 'K1: ${snapshot.metrics.dsgClutch1RemainingPct}% / '
              'K2: ${snapshot.metrics.dsgClutch2RemainingPct}% • Перегревов: 0',
          details: 'Сцепления с хорошим запасом, перегревов не зафиксировано.',
          status: CheckStatus.ok,
        ),
      );
    }

    // 5. Критические ошибки в блоках и напряжение АКБ
    final criticalDtcs = snapshot.allDtcs
        .where((d) => d.severity == DtcSeverity.critical)
        .toList();
    if (criticalDtcs.isNotEmpty) {
      redFlags++;
      checks.add(
        BuyerCheckItem(
          title: 'Критические ошибки ЭБУ',
          valueText: '${criticalDtcs.length} шт. (${criticalDtcs.map((e) => e.code).join(', ')})',
          details: 'Присутствуют серьёзные ошибки по силовым агрегатам.',
          status: CheckStatus.critical,
        ),
      );
    } else if (snapshot.metrics.batteryVoltageV < 12.0) {
      yellowFlags++;
      totalCostRub += 12000;
      checks.add(
        BuyerCheckItem(
          title: 'АКБ и ошибки ЭБУ',
          valueText: 'АКБ ${snapshot.metrics.batteryVoltageV.toStringAsFixed(1)}V • Критических ошибок нет',
          details: 'Аккумулятор разряжен/устал (возможна замена), но серьёзных ошибок по агрегатам нет.',
          status: CheckStatus.warning,
          estimatedCostRub: 12000,
        ),
      );
    } else {
      checks.add(
        BuyerCheckItem(
          title: 'АКБ и ошибки ЭБУ',
          valueText: 'АКБ ${snapshot.metrics.batteryVoltageV.toStringAsFixed(1)}V • Ошибок: ${snapshot.allDtcs.length}',
          details: 'Электроника чистая, бортовое напряжение в норме.',
          status: CheckStatus.ok,
        ),
      );
    }

    // Итоговый вердикт
    if (redFlags >= 2) {
      return PrePurchaseReport(
        verdict: BuyerVerdictLevel.red,
        headline: 'Высокий риск — лучше отказаться',
        recommendation:
            'Найдены критические факторы (скрутка/свежий сброс/износ узлов). '
            'Если всё же рассматриваете авто — закладывайте торг не менее '
            '${PrePurchaseReport._fmtNum(totalCostRub)} ₽ и полную проверку на подъёмнике.',
        estimatedInvestmentRub: totalCostRub,
        checks: checks,
        mileageTable: mileages,
        mileageDiscrepancyKm: discrepancyKm,
      );
    } else if (redFlags == 1 || yellowFlags >= 1) {
      return PrePurchaseReport(
        verdict: BuyerVerdictLevel.yellow,
        headline: 'Можно рассматривать с торгом',
        recommendation:
            'Авто без критического обмана, но есть ближайшие траты. '
            'Обоснованный торг у капота: ~${PrePurchaseReport._fmtNum(totalCostRub)} ₽.',
        estimatedInvestmentRub: totalCostRub,
        checks: checks,
        mileageTable: mileages,
        mileageDiscrepancyKm: discrepancyKm,
      );
    } else {
      return PrePurchaseReport(
        verdict: BuyerVerdictLevel.green,
        headline: 'Отличный вариант — можно брать',
        recommendation:
            'По электронной диагностике VAG замечаний нет: пробеги честные, '
            'ошибки не затирались, цепь и DSG в отличном состоянии.',
        estimatedInvestmentRub: 0,
        checks: checks,
        mileageTable: mileages,
        mileageDiscrepancyKm: discrepancyKm,
      );
    }
  }
}
