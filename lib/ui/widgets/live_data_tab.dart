import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/vehicle_snapshot.dart';
import '../../protocol/vag_uds_client.dart';
import '../../services/live_data_service.dart';

/// Вкладка «Датчики онлайн» (Live Data Dashboard + запись логов заезда в CSV).
class LiveDataTab extends StatelessWidget {
  const LiveDataTab({
    super.key,
    required this.snapshot,
    required this.liveService,
    required this.onToggleStream,
    required this.onToggleRecord,
  });

  final VehicleSnapshot? snapshot;
  final LiveDataService liveService;
  final VoidCallback onToggleStream;
  final VoidCallback onToggleRecord;

  @override
  Widget build(BuildContext context) {
    final latest = liveService.latest;
    final buffer = liveService.buffer;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // --- Панель управления потоком и записью лога ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Живые датчики VAG (Live Data)',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      liveService.isStreaming
                          ? (liveService.isRecording
                              ? 'Идёт запись лога заезда (${liveService.recordedSession.length} кадров)...'
                              : 'Поток активен • Обновление каждые 0.45 сек')
                          : 'Нажмите «Старт», чтобы смотреть буст, откаты и температуры онлайн',
                      style: const TextStyle(fontSize: 12.5, color: Colors.white60),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: onToggleStream,
                      icon: Icon(liveService.isStreaming ? Icons.stop : Icons.play_arrow, size: 18),
                      label: Text(liveService.isStreaming ? 'Стоп' : 'Старт'),
                    ),
                    OutlinedButton.icon(
                      onPressed: liveService.isStreaming ? onToggleRecord : null,
                      icon: Icon(
                        liveService.isRecording ? Icons.stop_circle : Icons.fiber_manual_record,
                        size: 18,
                        color: liveService.isRecording ? const Color(0xFFF87171) : null,
                      ),
                      label: Text(liveService.isRecording ? 'Остановить лог' : 'Записать лог'),
                    ),
                    OutlinedButton.icon(
                      onPressed: buffer.isEmpty
                          ? null
                          : () async {
                              final csv = liveService.exportCsv(
                                vehicleLabel: snapshot?.vehicleLabel,
                                vin: snapshot?.vin,
                              );
                              await Clipboard.setData(ClipboardData(text: csv));
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'CSV-лог скопирован (${(liveService.recordedSession.isNotEmpty ? liveService.recordedSession : buffer).length} строк) — можно вставить в Excel/Google Sheets',
                                  ),
                                ),
                              );
                            },
                      icon: const Icon(Icons.table_chart_outlined, size: 18),
                      label: const Text('Экспорт CSV'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // --- Цифровые приборы ---
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _GaugeTile(
              label: 'Обороты ДВС',
              value: latest != null ? '${latest.rpm}' : '—',
              unit: 'об/мин',
              color: const Color(0xFF38BDF8),
            ),
            _GaugeTile(
              label: 'Скорость',
              value: latest != null ? '${latest.speedKmh}' : '—',
              unit: 'км/ч',
              color: Colors.white,
            ),
            _GaugeTile(
              label: 'Наддув (Факт)',
              value: latest != null ? latest.actualBoostBar.toStringAsFixed(2) : '—',
              unit: 'бар',
              color: latest != null && (latest.targetBoostBar - latest.actualBoostBar) > 0.35
                  ? const Color(0xFFF87171)
                  : const Color(0xFF4ADE80),
            ),
            _GaugeTile(
              label: 'Наддув (Запрос)',
              value: latest != null ? latest.targetBoostBar.toStringAsFixed(2) : '—',
              unit: 'бар',
              color: const Color(0xFF38BDF8),
            ),
            _GaugeTile(
              label: 'Давление в рампе',
              value: latest != null ? '${latest.fuelRailBar}' : '—',
              unit: 'бар',
              color: const Color(0xFFFBBF24),
            ),
            _GaugeTile(
              label: 'Масло ДВС / DSG',
              value: latest != null ? '${latest.oilTempC}° / ${latest.dsgTempC}°' : '—',
              unit: '°C',
              color: latest != null && latest.oilTempC > 105
                  ? const Color(0xFFF87171)
                  : const Color(0xFF4ADE80),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // --- Двухлинейный график наддува: Запрос ЭБУ vs Фактический буст ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.speed, color: Color(0xFF38BDF8)),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'График наддува турбины: Запрос vs Факт (бар)',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ),
                    if (latest != null && (latest.targetBoostBar - latest.actualBoostBar) > 0.30)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF87171).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'Недодув −${(latest.targetBoostBar - latest.actualBoostBar).toStringAsFixed(2)} бар!',
                          style: const TextStyle(
                            color: Color(0xFFF87171),
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                const Row(
                  children: [
                    _SeriesLegend(color: Color(0xFF38BDF8), label: 'Запрос ЭБУ'),
                    SizedBox(width: 16),
                    _SeriesLegend(color: Color(0xFF4ADE80), label: 'Фактический наддув'),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 170,
                  width: double.infinity,
                  child: buffer.isEmpty
                      ? const Center(
                          child: Text(
                            'Нажмите «Старт» выше для запуска живого графика',
                            style: TextStyle(color: Colors.white54),
                          ),
                        )
                      : CustomPaint(
                          painter: _BoostChartPainter(frames: buffer),
                        ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // --- Откаты зажигания (детонация) по 4 цилиндрам ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.bolt, color: Color(0xFFFBBF24)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Откаты угла зажигания по цилиндрам (норма до −3.0°)',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (latest == null)
                  const Text(
                    'Нет данных (запустите поток Live Data).',
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  )
                else
                  Column(
                    children: List.generate(4, (idx) {
                      final val = latest.ignitionRetardCyl[idx];
                      final absVal = val.abs();
                      final barColor = absVal >= 4.0
                          ? const Color(0xFFF87171)
                          : absVal >= 2.5
                              ? const Color(0xFFFBBF24)
                              : const Color(0xFF4ADE80);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 86,
                              child: Text(
                                'Цилиндр ${idx + 1}',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: (absVal / 8.0).clamp(0.0, 1.0),
                                  minHeight: 10,
                                  backgroundColor: Colors.white12,
                                  color: barColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 54,
                              child: Text(
                                '${val.toStringAsFixed(1)}°',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.bold,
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

class _GaugeTile extends StatelessWidget {
  const _GaugeTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
  });

  final String label;
  final String value;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 152,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF161D29),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF263244)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.white54)),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                  color: color,
                ),
              ),
              const SizedBox(width: 4),
              Text(unit, style: const TextStyle(fontSize: 11, color: Colors.white54)),
            ],
          ),
        ],
      ),
    );
  }
}

class _SeriesLegend extends StatelessWidget {
  const _SeriesLegend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 12, height: 3, color: color),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
      ],
    );
  }
}

class _BoostChartPainter extends CustomPainter {
  _BoostChartPainter({required this.frames});
  final List<LiveTelemetryFrame> frames;

  @override
  void paint(Canvas canvas, Size size) {
    if (frames.isEmpty) return;
    const leftPad = 34.0;
    const rightPad = 12.0;
    const topPad = 10.0;
    const bottomPad = 18.0;
    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;

    const minY = -0.2;
    const maxY = 1.6;

    double yFor(double bar) {
      final norm = ((bar - minY) / (maxY - minY)).clamp(0.0, 1.0);
      return topPad + chartH * (1 - norm);
    }

    final gridPaint = Paint()
      ..color = Colors.white12
      ..strokeWidth = 1;
    for (final v in [0.0, 0.5, 1.0, 1.5]) {
      final y = yFor(v);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width - rightPad, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: v.toStringAsFixed(1),
          style: const TextStyle(color: Colors.white54, fontSize: 10),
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

    drawLine((f) => f.targetBoostBar, const Color(0xFF38BDF8), 2.0);
    drawLine((f) => f.actualBoostBar, const Color(0xFF4ADE80), 2.8);
  }

  @override
  bool shouldRepaint(covariant _BoostChartPainter oldDelegate) => true;
}
