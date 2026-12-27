import 'package:material_ui/material_ui.dart';

import '../../models/vehicle_snapshot.dart';

class HealthDiaryTab extends StatelessWidget {
  const HealthDiaryTab({
    super.key,
    required this.snapshot,
    required this.history,
  });

  final VehicleSnapshot? snapshot;
  final List<VehicleSnapshot> history;

  @override
  Widget build(BuildContext context) {
    final snap = snapshot;
    if (snap == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final chainPoints = history
        .map((s) => _ChartPoint(
              label: _shortDate(s.timestamp),
              value: s.metrics.chainPhaseAngleDeg.abs(), // показываем абсолютный износ в градусах
            ))
        .toList();

    final clutchPoints = history
        .map((s) => _ChartPoint(
              label: _shortDate(s.timestamp),
              value: s.metrics.dsgClutch1RemainingPct.toDouble(),
            ))
        .toList();

    final chainAngle = snap.metrics.chainPhaseAngleDeg;
    final chainForecast = chainAngle <= -4.5
        ? 'Предел достигнут (${chainAngle.toStringAsFixed(1)}°). Рекомендуется срочная замена цепи ГРМ.'
        : chainAngle <= -3.5
            ? 'Умеренный износ (${chainAngle.toStringAsFixed(1)}°). Ориентировочный остаток ресурса: ~10–15 тыс. км.'
            : 'Отличное состояние (${chainAngle.toStringAsFixed(1)}°). Запас ресурса более 35 тыс. км.';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Дневник здоровья VAG (динамика по снимкам)',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(
          'VIN: ${snap.vin} • Сохранено снимков в истории: ${history.length}',
          style: const TextStyle(color: Colors.white60, fontSize: 13),
        ),
        const SizedBox(height: 16),

        // --- График 1: Растяжение цепи ГРМ ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.linear_scale, color: Color(0xFFFBBF24)),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Растяжение цепи ГРМ (|угол|, критический порог 4.5°)',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ),
                    Text(
                      '${chainAngle.toStringAsFixed(1)}°',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: chainAngle <= -4.5
                            ? const Color(0xFFF87171)
                            : const Color(0xFF4ADE80),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 150,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _TrendChartPainter(
                      points: chainPoints,
                      minY: 0,
                      maxY: 6.0,
                      thresholdY: 4.5,
                      lineColor: const Color(0xFFFBBF24),
                      thresholdColor: const Color(0xFFF87171),
                      unitSuffix: '°',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  chainForecast,
                  style: const TextStyle(fontSize: 13, color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // --- График 2: Остаток сцепления DSG ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.settings_suggest, color: Color(0xFF38BDF8)),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Остаток ресурса сцепления DSG K1 (порог 40%)',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ),
                    Text(
                      '${snap.metrics.dsgClutch1RemainingPct}%',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF38BDF8),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 150,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _TrendChartPainter(
                      points: clutchPoints,
                      minY: 0,
                      maxY: 100,
                      thresholdY: 40,
                      lineColor: const Color(0xFF38BDF8),
                      thresholdColor: const Color(0xFFF87171),
                      unitSuffix: '%',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Сцепление K2: ${snap.metrics.dsgClutch2RemainingPct}% • '
                  'Перегревов DSG: ${snap.metrics.dsgOverheatCount} • '
                  'Макс. коррекция форсунок: ${snap.metrics.injectorCorrectionMaxMg.toStringAsFixed(2)} мг/цикл',
                  style: const TextStyle(fontSize: 13, color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // --- Карточка сажевого фильтра DPF (только для дизельных TDI) ---
        if (snap.metrics.dpfSootMassG != null) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.filter_alt_outlined, color: Color(0xFFF87171)),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Сажевый фильтр DPF (TDI, предел 40 г)',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ),
                      Text(
                        '${snap.metrics.dpfSootMassG!.toStringAsFixed(1)} г',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: snap.metrics.dpfSootMassG! >= 40
                              ? const Color(0xFFF87171)
                              : const Color(0xFF4ADE80),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: (snap.metrics.dpfSootMassG! / 55.0).clamp(0.0, 1.0),
                      minHeight: 10,
                      backgroundColor: Colors.white12,
                      color: snap.metrics.dpfSootMassG! >= 40
                          ? const Color(0xFFF87171)
                          : const Color(0xFFFBBF24),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    snap.metrics.dpfSootMassG! >= 40
                        ? 'Критическое накопление сажи! Рекомендуется мойка фильтра на стенде и проверка датчика G450.'
                        : 'Сажевый фильтр в рабочем состоянии, регенерации проходят штатно.',
                    style: const TextStyle(fontSize: 13, color: Colors.white70),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // --- Журнал снимков ---
        const Text(
          'История снимков автомобиля',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...history.reversed.map(
          (item) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const Icon(Icons.timeline, color: Color(0xFF38BDF8)),
              title: Text(
                item.note ?? 'Диагностический снимок',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${_shortDate(item.timestamp)} • Цепь: ${item.metrics.chainPhaseAngleDeg.toStringAsFixed(1)}° • '
                'DSG K1: ${item.metrics.dsgClutch1RemainingPct}% • АКБ: ${item.metrics.batteryVoltageV.toStringAsFixed(1)}V',
                style: const TextStyle(fontSize: 12, color: Colors.white60),
              ),
              trailing: Text(
                '${item.allDtcs.length} ош.',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ),
          ),
        ),
      ],
    );
  }

  static String _shortDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = (dt.year % 100).toString().padLeft(2, '0');
    return '$d.$m.$y';
  }
}

class _ChartPoint {
  const _ChartPoint({required this.label, required this.value});
  final String label;
  final double value;
}

class _TrendChartPainter extends CustomPainter {
  _TrendChartPainter({
    required this.points,
    required this.minY,
    required this.maxY,
    required this.thresholdY,
    required this.lineColor,
    required this.thresholdColor,
    required this.unitSuffix,
  });

  final List<_ChartPoint> points;
  final double minY;
  final double maxY;
  final double thresholdY;
  final Color lineColor;
  final Color thresholdColor;
  final String unitSuffix;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const leftPad = 36.0;
    const rightPad = 16.0;
    const topPad = 14.0;
    const bottomPad = 24.0;
    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;

    double yFor(double v) {
      final norm = ((v - minY) / (maxY - minY)).clamp(0.0, 1.0);
      return topPad + chartH * (1 - norm);
    }

    // Сетка
    final gridPaint = Paint()
      ..color = Colors.white12
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = topPad + chartH * (i / 3);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width - rightPad, y), gridPaint);
    }

    // Пороговая линия
    final thY = yFor(thresholdY);
    final thPaint = Paint()
      ..color = thresholdColor.withValues(alpha: 0.7)
      ..strokeWidth = 1.5;
    canvas.drawLine(Offset(leftPad, thY), Offset(size.width - rightPad, thY), thPaint);

    // Кривая значений
    final path = Path();
    final offsets = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final x = points.length == 1
          ? leftPad + chartW / 2
          : leftPad + chartW * (i / (points.length - 1));
      final y = yFor(points[i].value);
      offsets.add(Offset(x, y));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    final linePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, linePaint);

    final dotPaint = Paint()..color = lineColor;
    for (var i = 0; i < offsets.length; i++) {
      canvas.drawCircle(offsets[i], 4.5, dotPaint);
      _drawText(
        canvas,
        '${points[i].value.toStringAsFixed(points[i].value < 10 ? 1 : 0)}$unitSuffix',
        Offset(offsets[i].dx - 14, offsets[i].dy - 18),
        Colors.white,
        10,
      );
      _drawText(
        canvas,
        points[i].label,
        Offset(offsets[i].dx - 20, size.height - 16),
        Colors.white54,
        10,
      );
    }

    // Подпись порога слева
    _drawText(
      canvas,
      '${thresholdY.toStringAsFixed(thresholdY < 10 ? 1 : 0)}$unitSuffix',
      Offset(2, thY - 6),
      thresholdColor,
      10,
    );
  }

  void _drawText(Canvas canvas, String text, Offset pos, Color color, double size) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: size),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) => true;
}
