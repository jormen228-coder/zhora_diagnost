import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/vehicle_snapshot.dart';
import '../../protocol/vag_uds_client.dart';
import '../../services/live_data_service.dart';
import '../app_theme.dart';
import 'apple_components.dart';

/// Вкладка «Датчики» в стиле Apple Health (чистые метрики + график наддува + CSV).
class LiveDataTab extends StatelessWidget {
  const LiveDataTab({
    super.key,
    required this.snapshot,
    required this.liveService,
    required this.onToggleStream,
    required this.onToggleRecord,
    this.onClearBuffer,
  });

  final VehicleSnapshot? snapshot;
  final LiveDataService liveService;
  final VoidCallback onToggleStream;
  final VoidCallback onToggleRecord;
  final VoidCallback? onClearBuffer;

  void _showCsvPreview(BuildContext context, String csv) {
    final p = AppPalette.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (_, controller) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'CSV-лог заезда',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        await Clipboard.setData(ClipboardData(text: csv));
                      } catch (_) {}
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('CSV-лог скопирован')),
                      );
                    },
                    icon: const Icon(Icons.copy_outlined, size: 16),
                    label: const Text('Копировать'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                controller: controller,
                padding: const EdgeInsets.all(16),
                child: SelectableText(
                  csv,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    color: p.textPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final latest = liveService.latest;
    final buffer = liveService.buffer;

    final narrow = MediaQuery.of(context).size.width < 460;
    final controls = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton(
          onPressed: onToggleStream,
          child: Text(liveService.isStreaming ? 'Стоп' : 'Старт'),
        ),
        OutlinedButton(
          onPressed: onToggleRecord,
          child: Text(liveService.isRecording ? 'Стоп лог' : 'Лог'),
        ),
        OutlinedButton(
          onPressed: buffer.isEmpty
              ? null
              : () async {
                  final csv = liveService.exportCsv(
                    vehicleLabel: snapshot?.vehicleLabel,
                    vin: snapshot?.vin,
                  );
                  try {
                    await Clipboard.setData(ClipboardData(text: csv));
                  } catch (_) {}
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('CSV-лог скопирован'),
                      action: SnackBarAction(
                        label: 'Просмотр',
                        onPressed: () => _showCsvPreview(context, csv),
                      ),
                    ),
                  );
                },
          child: const Text('CSV'),
        ),
        if (buffer.isNotEmpty && !liveService.isStreaming && onClearBuffer != null)
          TextButton(
            onPressed: onClearBuffer,
            child: const Text('Очистить'),
          ),
      ],
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        if (narrow) ...[
          const Text(
            'Датчики',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.6),
          ),
          Text(
            liveService.isRecording
                ? 'Запись: ${liveService.recordedSession.length} кадров'
                : liveService.isStreaming
                    ? 'Онлайн'
                    : 'Нажмите «Старт»',
            style: TextStyle(
              fontSize: 13,
              color: liveService.isRecording ? p.danger : p.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          controls,
        ] else
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Датчики',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.6),
                    ),
                    Text(
                      liveService.isRecording
                          ? 'Запись: ${liveService.recordedSession.length} кадров'
                          : liveService.isStreaming
                              ? 'Онлайн'
                              : 'Нажмите «Старт»',
                      style: TextStyle(
                        fontSize: 13,
                        color: liveService.isRecording ? p.danger : p.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              controls,
            ],
          ),
        const SizedBox(height: 16),

        // --- Чистая сетка показателей с фиксированной высотой (без переполнений) ---
        GridView(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: MediaQuery.of(context).size.width >= 600 ? 3 : 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: 78,
          ),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            AppleStatCard(
              label: 'Обороты',
              value: latest != null ? '${latest.rpm}' : '—',
              unit: 'об/м',
            ),
            AppleStatCard(
              label: 'Скорость',
              value: latest != null ? '${latest.speedKmh}' : '—',
              unit: 'км/ч',
            ),
            AppleStatCard(
              label: 'Наддув факт',
              value: latest != null ? latest.actualBoostBar.toStringAsFixed(2) : '—',
              unit: 'бар',
              valueColor: latest != null && (latest.targetBoostBar - latest.actualBoostBar) > 0.35
                  ? p.danger
                  : p.ok,
            ),
            AppleStatCard(
              label: 'Наддув запрос',
              value: latest != null ? latest.targetBoostBar.toStringAsFixed(2) : '—',
              unit: 'бар',
              valueColor: p.accent,
            ),
            AppleStatCard(
              label: 'Топливная рампа',
              value: latest != null ? '${latest.fuelRailBar}' : '—',
              unit: 'бар',
            ),
            AppleStatCard(
              label: 'Масло / DSG',
              value: latest != null ? '${latest.oilTempC}° / ${latest.dsgTempC}°' : '—',
              valueColor: latest != null && latest.oilTempC > 105 ? p.danger : p.textPrimary,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // --- График наддува ---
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
                        'Наддув: запрос и факт',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, letterSpacing: -0.2),
                      ),
                    ),
                    if (latest != null && (latest.targetBoostBar - latest.actualBoostBar) > 0.30)
                      AppleStatusPill(
                        label: '−${(latest.targetBoostBar - latest.actualBoostBar).toStringAsFixed(2)} бар',
                        color: p.danger,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _LegendItem(color: p.accent, textColor: p.textMuted, label: 'Запрос'),
                    const SizedBox(width: 14),
                    _LegendItem(color: p.ok, textColor: p.textMuted, label: 'Факт'),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 155,
                  width: double.infinity,
                  child: buffer.isEmpty
                      ? Center(
                          child: Text('Ожидание потока…', style: TextStyle(color: p.textFaint, fontSize: 13)),
                        )
                      : CustomPaint(painter: _BoostChartPainter(frames: buffer, palette: p)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // --- Откаты зажигания ---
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
                        'Откаты зажигания',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, letterSpacing: -0.2),
                      ),
                    ),
                    Text('норма до −3°', style: TextStyle(fontSize: 12, color: p.textFaint)),
                  ],
                ),
                const SizedBox(height: 12),
                if (latest == null)
                  Text('Нет данных', style: TextStyle(color: p.textFaint, fontSize: 13))
                else
                  Column(
                    children: List.generate(4, (idx) {
                      final val = latest.ignitionRetardCyl[idx];
                      final absVal = val.abs();
                      final barColor = absVal >= 4.0
                          ? p.danger
                          : absVal >= 2.5
                              ? p.warning
                              : p.ok;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 44,
                              child: Text('Ц${idx + 1}', style: TextStyle(fontSize: 13, color: p.textMuted)),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: (absVal / 8.0).clamp(0.0, 1.0),
                                  minHeight: 7,
                                  backgroundColor: p.gridLine,
                                  color: barColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 46,
                              child: Text(
                                '${val.toStringAsFixed(1)}°',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: barColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.textColor, required this.label});
  final Color color;
  final Color textColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 3,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 12, color: textColor)),
      ],
    );
  }
}

class _BoostChartPainter extends CustomPainter {
  _BoostChartPainter({required this.frames, required this.palette});
  final List<LiveTelemetryFrame> frames;
  final AppPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    if (frames.isEmpty) return;
    const leftPad = 32.0;
    const rightPad = 10.0;
    const topPad = 8.0;
    const bottomPad = 14.0;
    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;

    const minY = -0.2;
    const maxY = 1.6;

    double yFor(double bar) {
      final norm = ((bar - minY) / (maxY - minY)).clamp(0.0, 1.0);
      return topPad + chartH * (1 - norm);
    }

    final gridPaint = Paint()
      ..color = palette.gridLine
      ..strokeWidth = 0.8;
    for (final v in [0.0, 0.5, 1.0, 1.5]) {
      final y = yFor(v);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width - rightPad, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: v.toStringAsFixed(1),
          style: TextStyle(color: palette.textFaint, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(2, y - 6));
    }

    void drawLine(double Function(LiveTelemetryFrame) getter, Color color, double width) {
      final path = Path();
      for (var i = 0; i < frames.length; i++) {
        final x = frames.length == 1
            ? leftPad + chartW / 2
            : leftPad + chartW * (i / (frames.length - 1));
        final y = yFor(getter(frames[i]));
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );
    }

    drawLine((f) => f.targetBoostBar, palette.accent, 1.8);
    drawLine((f) => f.actualBoostBar, palette.ok, 2.5);
  }

  @override
  bool shouldRepaint(covariant _BoostChartPainter oldDelegate) => true;
}
