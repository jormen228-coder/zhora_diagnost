import 'package:material_ui/material_ui.dart';

import '../../models/ecu_module.dart';
import '../../models/vehicle_snapshot.dart';

/// Интерактивная 2D-схема автомобиля (вид сверху) с подсветкой 10 блоков VAG по статусу ошибок.
class CarTopologyWidget extends StatelessWidget {
  const CarTopologyWidget({
    super.key,
    required this.modules,
    required this.selectedAddress,
    required this.onSelectModule,
  });

  final List<ModuleScanResult> modules;
  final String? selectedAddress;
  final ValueChanged<String?> onSelectModule;

  @override
  Widget build(BuildContext context) {
    final byAddr = {for (final m in modules) m.address: m};

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.directions_car_filled, color: Color(0xFF38BDF8), size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Интерактивная схема блоков VAG (нажмите на узел)',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                  ),
                ),
                if (selectedAddress != null)
                  TextButton(
                    onPressed: () => onSelectModule(null),
                    child: const Text('Показать все'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: const [
                _LegendDot(color: Color(0xFF4ADE80), label: 'Норма'),
                _LegendDot(color: Color(0xFFFBBF24), label: 'Внимание / следствие'),
                _LegendDot(color: Color(0xFFF87171), label: 'Критическая ошибка'),
              ],
            ),
            const SizedBox(height: 12),
            Center(
              child: SizedBox(
                width: 340,
                height: 360,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final h = constraints.maxHeight;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _CarSilhouettePainter(
                              modules: modules,
                              definitions: VagEcuCatalog.standardModules,
                            ),
                          ),
                        ),
                        for (final def in VagEcuCatalog.standardModules)
                          _buildNode(
                            def: def,
                            result: byAddr[def.address],
                            x: def.mapX * w,
                            y: def.mapY * h,
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNode({
    required VagEcuDefinition def,
    required ModuleScanResult? result,
    required double x,
    required double y,
  }) {
    final isSelected = selectedAddress == def.address;
    final Color statusColor;
    if (result == null || !result.reachable) {
      statusColor = Colors.white38;
    } else if (result.hasCriticalFault) {
      statusColor = const Color(0xFFF87171);
    } else if (result.hasFaults) {
      statusColor = const Color(0xFFFBBF24);
    } else {
      statusColor = const Color(0xFF4ADE80);
    }

    final faultCount = result?.dtcs.length ?? 0;

    return Positioned(
      left: x - 44,
      top: y - 18,
      child: Tooltip(
        message: '${def.address} ${def.name} • ${faultCount == 0 ? "Ошибок нет" : "Ошибок: $faultCount"}',
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => onSelectModule(isSelected ? null : def.address),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 88,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            decoration: BoxDecoration(
              color: isSelected
                  ? statusColor.withValues(alpha: 0.30)
                  : const Color(0xFF0E141F).withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: statusColor,
                width: isSelected ? 2.2 : 1.3,
              ),
              boxShadow: [
                BoxShadow(
                  color: statusColor.withValues(alpha: isSelected ? 0.45 : 0.22),
                  blurRadius: isSelected ? 10 : 5,
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    '${def.address} ${def.shortName}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.white60)),
      ],
    );
  }
}

class _CarSilhouettePainter extends CustomPainter {
  _CarSilhouettePainter({
    required this.modules,
    required this.definitions,
  });

  final List<ModuleScanResult> modules;
  final List<VagEcuDefinition> definitions;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // --- Кузов автомобиля (вид сверху) ---
    final bodyRect = RRect.fromRectAndCorners(
      Rect.fromLTRB(w * 0.22, h * 0.06, w * 0.78, h * 0.94),
      topLeft: const Radius.circular(56),
      topRight: const Radius.circular(56),
      bottomLeft: const Radius.circular(36),
      bottomRight: const Radius.circular(36),
    );

    final bodyFill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF1A2639), Color(0xFF121A28)],
      ).createShader(bodyRect.outerRect);
    canvas.drawRRect(bodyRect, bodyFill);

    final bodyStroke = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(bodyRect, bodyStroke);

    // Колёса (4 шт.)
    final wheelPaint = Paint()..color = const Color(0xFF283548);
    for (final rect in [
      Rect.fromLTWH(w * 0.16, h * 0.17, w * 0.07, h * 0.15),
      Rect.fromLTWH(w * 0.77, h * 0.17, w * 0.07, h * 0.15),
      Rect.fromLTWH(w * 0.16, h * 0.68, w * 0.07, h * 0.15),
      Rect.fromLTWH(w * 0.77, h * 0.68, w * 0.07, h * 0.15),
    ]) {
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(6)), wheelPaint);
    }

    // Лобовое и заднее стекло
    final glassPaint = Paint()..color = const Color(0xFF0B121D).withValues(alpha: 0.72);
    final windshield = Path()
      ..moveTo(w * 0.29, h * 0.36)
      ..quadraticBezierTo(w * 0.50, h * 0.31, w * 0.71, h * 0.36)
      ..lineTo(w * 0.67, h * 0.48)
      ..lineTo(w * 0.33, h * 0.48)
      ..close();
    canvas.drawPath(windshield, glassPaint);

    final rearGlass = Path()
      ..moveTo(w * 0.32, h * 0.71)
      ..lineTo(w * 0.68, h * 0.71)
      ..lineTo(w * 0.70, h * 0.84)
      ..quadraticBezierTo(w * 0.50, h * 0.87, w * 0.30, h * 0.84)
      ..close();
    canvas.drawPath(rearGlass, glassPaint);

    // --- Линии шины CAN (соединяют Gateway 19 со всеми блоками) ---
    final gw = definitions.firstWhere((d) => d.address == '19');
    final gwOffset = Offset(gw.mapX * w, gw.mapY * h);
    final canPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.28)
      ..strokeWidth = 1.4;

    for (final def in definitions) {
      if (def.address == '19') continue;
      canvas.drawLine(gwOffset, Offset(def.mapX * w, def.mapY * h), canPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CarSilhouettePainter oldDelegate) => true;
}
