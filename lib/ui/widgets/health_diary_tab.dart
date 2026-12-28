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

  void _openSnapshotDetails(BuildContext context, VehicleSnapshot item) {
    final p = AppPalette.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.note ?? 'Снимок диагностики',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              Text(
                '${item.timestamp.toLocal().toString().substring(0, 16)} • ${item.adapterName}',
                style: TextStyle(fontSize: 12.5, color: p.textMuted),
              ),
              const SizedBox(height: 14),
              AppleGroupedCard(
                children: [
                  AppleKeyValueRow(
                    label: 'Пробег',
                    value: '${item.maxMileageKm} км',
                    monospaceValue: true,
                  ),
                  AppleKeyValueRow(
                    label: 'Напряжение АКБ',
                    value: '${item.metrics.batteryVoltageV.toStringAsFixed(1)} V',
                    valueColor: item.metrics.batteryVoltageV < 12.0 ? p.warning : p.textPrimary,
                  ),
                  AppleKeyValueRow(
                    label: 'Цепь ГРМ',
                    value: '${item.metrics.chainPhaseAngleDeg.toStringAsFixed(1)}°',
                    valueColor: item.metrics.chainPhaseAngleDeg <= -4.5 ? p.danger : p.ok,
                  ),
                  AppleKeyValueRow(
                    label: 'DSG K1 / K2',
                    value: '${item.metrics.dsgClutch1RemainingPct}% / ${item.metrics.dsgClutch2RemainingPct}%',
                  ),
                  if (item.metrics.dpfSootMassG != null)
                    AppleKeyValueRow(
                      label: 'Сажа DPF',
                      value: '${item.metrics.dpfSootMassG!.toStringAsFixed(1)} г',
                      valueColor: item.metrics.dpfSootMassG! >= 40 ? p.danger : p.ok,
                    ),
                ],
              ),
              if (item.allDtcs.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Ошибки на момент снимка (${item.allDtcs.length})',
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                AppleGroupedCard(
                  children: item.allDtcs.map((d) {
                    return ListTile(
                      dense: true,
                      title: Text('${d.code} • ${d.title}', style: const TextStyle(fontSize: 13.5)),
                      subtitle: Text('${d.ecuAddress} ${d.ecuName}', style: TextStyle(fontSize: 12, color: p.textMuted)),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Оставляет не более 1 последней точки на каждую календарную дату (и макс. 6 точек),
  /// чтобы ось X и подписи значений никогда не склеивались на мобильном экране.
  List<VehicleSnapshot> _chartSnapshots(List<VehicleSnapshot> source) {
    final byDate = <String, VehicleSnapshot>{};
    for (final s in source) {
      byDate[_shortDate(s.timestamp)] = s;
    }
    final unique = byDate.values.toList();
    if (unique.length <= 6) return unique;
    return unique.sublist(unique.length - 6);
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final snap = snapshot;
    if (snap == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final series = _chartSnapshots(history);

    final chainPoints = series
        .map((s) => _ChartPoint(
              label: _shortDate(s.timestamp),
              value: s.metrics.chainPhaseAngleDeg.abs(),
              displayText: '${s.metrics.chainPhaseAngleDeg.toStringAsFixed(1)}°',
            ))
        .toList();

    final clutchPoints = series
        .map((s) => _ChartPoint(
              label: _shortDate(s.timestamp),
              value: s.metrics.dsgClutch1RemainingPct.toDouble(),
              displayText: '${s.metrics.dsgClutch1RemainingPct}%',
            ))
        .toList();

    final chainAngle = snap.metrics.chainPhaseAngleDeg;
    final chainHint = chainAngle <= -4.5
        ? 'Порог −4.5° пройден — нужна замена'
        : chainAngle <= -3.5
            ? 'Запас ~10–15 тыс. км'
            : 'В норме (допуск до −4.5°)';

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
                  height: 156,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _TrendChartPainter(
                      palette: p,
                      points: chainPoints,
                      minY: 0,
                      maxY: 6.2,
                      thresholdY: 4.5,
                      thresholdLabel: '−4.5°',
                      lineColor: p.warning,
                      thresholdColor: p.danger,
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
                  height: 156,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _TrendChartPainter(
                      palette: p,
                      points: clutchPoints,
                      minY: 0,
                      maxY: 100,
                      thresholdY: 40,
                      thresholdLabel: '40%',
                      lineColor: p.accent,
                      thresholdColor: p.danger,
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
          children: history.reversed.take(10).map((item) {
            return ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              title: Text(
                item.note ?? 'Снимок',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              subtitle: Text(
                '${_shortDate(item.timestamp)} • Цепь ${item.metrics.chainPhaseAngleDeg.toStringAsFixed(1)}° • DSG ${item.metrics.dsgClutch1RemainingPct}%',
                style: TextStyle(fontSize: 12, color: p.textMuted),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${item.allDtcs.length} ош.',
                    style: TextStyle(fontSize: 12.5, color: p.textFaint),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, size: 18, color: p.textFaint),
                ],
              ),
              onTap: () => _openSnapshotDetails(context, item),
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
  const _ChartPoint({
    required this.label,
    required this.value,
    required this.displayText,
  });

  final String label;
  final double value;
  final String displayText;
}

class _TrendChartPainter extends CustomPainter {
  _TrendChartPainter({
    required this.palette,
    required this.points,
    required this.minY,
    required this.maxY,
    required this.thresholdY,
    required this.thresholdLabel,
    required this.lineColor,
    required this.thresholdColor,
  });

  final AppPalette palette;
  final List<_ChartPoint> points;
  final double minY;
  final double maxY;
  final double thresholdY;
  final String thresholdLabel;
  final Color lineColor;
  final Color thresholdColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const leftPad = 40.0;
    const rightPad = 16.0;
    const topPad = 20.0;
    const bottomPad = 24.0;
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

    // Рисуем точки и подписи с проверкой минимального горизонтального зазора (без наложений!)
    final dotPaint = Paint()..color = lineColor;
    double lastValueX = -999;
    double lastDateX = -999;

    for (var i = 0; i < offsets.length; i++) {
      final pt = offsets[i];
      canvas.drawCircle(pt, 4.0, dotPaint);

      final isEdge = i == 0 || i == offsets.length - 1;
      if (isEdge || (pt.dx - lastValueX) >= 42) {
        final valTp = _layoutText(points[i].displayText, palette.textPrimary, 10.5, bold: true);
        final drawX = (pt.dx - valTp.width / 2).clamp(leftPad, size.width - rightPad - valTp.width);
        // Если подпись сверху попадает на красную линию порога или за верхний край — ставим её под точкой
        final aboveY = pt.dy - valTp.height - 6;
        final hitsThreshold = (aboveY <= thY + 3 && aboveY + valTp.height >= thY - 3);
        final drawY = (aboveY < 2 || hitsThreshold) ? (pt.dy + 7) : aboveY;
        valTp.paint(canvas, Offset(drawX, drawY));
        lastValueX = pt.dx;
      }

      if (isEdge || (pt.dx - lastDateX) >= 62) {
        // Пропускаем предпоследнюю дату, если она слишком близко к последней
        final tooCloseToLast = i != offsets.length - 1 && (offsets.last.dx - pt.dx) < 58;
        if (!tooCloseToLast) {
          final dateTp = _layoutText(points[i].label, palette.textFaint, 10);
          final drawX = (pt.dx - dateTp.width / 2).clamp(leftPad, size.width - rightPad - dateTp.width);
          dateTp.paint(canvas, Offset(drawX, size.height - 16));
          lastDateX = pt.dx;
        }
      }
    }

    final thTp = _layoutText(thresholdLabel, thresholdColor, 10, bold: true);
    thTp.paint(canvas, Offset(2, (thY - thTp.height / 2).clamp(0, size.height - 20)));
  }

  TextPainter _layoutText(String text, Color color, double size, {bool bold = false}) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) => true;
}
