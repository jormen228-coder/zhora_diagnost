import 'package:material_ui/material_ui.dart';

import '../../models/vehicle_snapshot.dart';
import '../app_theme.dart';
import 'apple_components.dart';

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
    final p = AppPalette.of(context);
    final snap = snapshot;
    if (snap == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final chainPoints = history
        .map((s) => _ChartPoint(
              label: _shortDate(s.timestamp),
              value: s.metrics.chainPhaseAngleDeg.abs(),
            ))
        .toList();

    final clutchPoints = history
        .map((s) => _ChartPoint(
              label: _shortDate(s.timestamp),
              value: s.metrics.dsgClutch1RemainingPct.toDouble(),
            ))
        .toList();

    final chainAngle = snap.metrics.chainPhaseAngleDeg;
    final chainHint = chainAngle <= -4.5
        ? 'Порог −4.5° пройден — нужна замена'
        : chainAngle <= -3.5
            ? 'Запас ~10–15 тыс. км'
            : 'В норме';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        const Text(
          'Здоровье',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.6),
        ),
        const SizedBox(height: 2),
        Text(
          'Снимков в истории: ${history.length}',
          style: TextStyle(color: p.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 16),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Цепь ГРМ',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, letterSpacing: -0.2),
                      ),
                    ),
                    Text(
                      '${chainAngle.toStringAsFixed(1)}°',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: chainAngle <= -4.5 ? p.danger : p.ok,
                      ),
                    ),
                  ],
                ),
                Text(chainHint, style: TextStyle(fontSize: 12.5, color: p.textMuted)),
                const SizedBox(height: 12),
                SizedBox(
                  height: 140,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _TrendChartPainter(
                      palette: p,
                      points: chainPoints,
                      minY: 0,
                      maxY: 6.0,
                      thresholdY: 4.5,
                      lineColor: p.warning,
                      thresholdColor: p.danger,
                      unitSuffix: '°',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Сцепление DSG K1',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, letterSpacing: -0.2),
                      ),
                    ),
                    Text(
                      '${snap.metrics.dsgClutch1RemainingPct}%',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: p.accent,
                      ),
                    ),
                  ],
                ),
                Text(
                  'K2: ${snap.metrics.dsgClutch2RemainingPct}% • Перегревов: ${snap.metrics.dsgOverheatCount}',
                  style: TextStyle(fontSize: 12.5, color: p.textMuted),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 140,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _TrendChartPainter(
                      palette: p,
                      points: clutchPoints,
                      minY: 0,
                      maxY: 100,
                      thresholdY: 40,
                      lineColor: p.accent,
                      thresholdColor: p.danger,
                      unitSuffix: '%',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        if (snap.metrics.dpfSootMassG != null) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Сажевый фильтр DPF',
                          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        '${snap.metrics.dpfSootMassG!.toStringAsFixed(1)} г',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: snap.metrics.dpfSootMassG! >= 40 ? p.danger : p.ok,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: (snap.metrics.dpfSootMassG! / 55.0).clamp(0.0, 1.0),
                      minHeight: 7,
                      backgroundColor: p.gridLine,
                      color: snap.metrics.dpfSootMassG! >= 40 ? p.danger : p.warning,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    snap.metrics.dpfSootMassG! >= 40 ? 'Предел 40 г превышен' : 'Норма',
                    style: TextStyle(fontSize: 12.5, color: p.textMuted),
                  ),
                ],
              ),
            ),
          ),
        ],

        const AppleSectionHeader(title: 'История снимков'),
        AppleGroupedCard(
          children: history.reversed.map((item) {
            return ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              title: Text(
                item.note ?? 'Снимок',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              subtitle: Text(
                '${_shortDate(item.timestamp)} • Цепь ${item.metrics.chainPhaseAngleDeg.toStringAsFixed(1)}° • DSG ${item.metrics.dsgClutch1RemainingPct}%',
                style: TextStyle(fontSize: 12, color: p.textMuted),
              ),
              trailing: Text(
                '${item.allDtcs.length} ош.',
                style: TextStyle(fontSize: 12.5, color: p.textFaint),
              ),
            );
          }).toList(),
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
    required this.palette,
    required this.points,
    required this.minY,
    required this.maxY,
    required this.thresholdY,
    required this.lineColor,
    required this.thresholdColor,
    required this.unitSuffix,
  });

  final AppPalette palette;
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

    const leftPad = 34.0;
    const rightPad = 14.0;
    const topPad = 14.0;
    const bottomPad = 22.0;
    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;

    double yFor(double v) {
      final norm = ((v - minY) / (maxY - minY)).clamp(0.0, 1.0);
      return topPad + chartH * (1 - norm);
    }

    final gridPaint = Paint()
      ..color = palette.gridLine
      ..strokeWidth = 0.8;
    for (var i = 0; i <= 3; i++) {
      final y = topPad + chartH * (i / 3);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width - rightPad, y), gridPaint);
    }

    final thY = yFor(thresholdY);
    canvas.drawLine(
      Offset(leftPad, thY),
      Offset(size.width - rightPad, thY),
      Paint()
        ..color = thresholdColor.withValues(alpha: 0.45)
        ..strokeWidth = 1.2,
    );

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

    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    final dotPaint = Paint()..color = lineColor;
    for (var i = 0; i < offsets.length; i++) {
      canvas.drawCircle(offsets[i], 4.0, dotPaint);
      _drawText(
        canvas,
        '${points[i].value.toStringAsFixed(points[i].value < 10 ? 1 : 0)}$unitSuffix',
        Offset(offsets[i].dx - 12, offsets[i].dy - 17),
        palette.textPrimary,
        10,
      );
      _drawText(
        canvas,
        points[i].label,
        Offset(offsets[i].dx - 18, size.height - 15),
        palette.textFaint,
        10,
      );
    }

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
      text: TextSpan(text: text, style: TextStyle(color: color, fontSize: size)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) => true;
}
