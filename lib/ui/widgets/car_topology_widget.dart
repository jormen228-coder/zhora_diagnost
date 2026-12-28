import 'package:material_ui/material_ui.dart';

import '../../models/ecu_module.dart';
import '../../models/vehicle_snapshot.dart';
import '../app_theme.dart';

/// Минималистичная 2D-схема автомобиля в стиле Apple (спокойный силуэт + чистые маркеры узлов).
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
    final p = AppPalette.of(context);
    final byAddr = {for (final m in modules) m.address: m};

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Схема блоков',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.2),
                  ),
                ),
                if (selectedAddress != null)
                  TextButton(
                    onPressed: () => onSelectModule(null),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Все блоки', style: TextStyle(fontSize: 13)),
                  )
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _Dot(color: p.ok),
                      const SizedBox(width: 6),
                      _Dot(color: p.warning),
                      const SizedBox(width: 6),
                      _Dot(color: p.danger),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, outer) {
                final canvasW = outer.maxWidth.clamp(260.0, 332.0);
                final pillW = (canvasW * 0.285).clamp(80.0, 92.0);
                return Center(
                  child: SizedBox(
                    width: canvasW,
                    height: 320,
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
                                  palette: p,
                                  definitions: VagEcuCatalog.standardModules,
                                ),
                              ),
                            ),
                            for (final def in VagEcuCatalog.standardModules)
                              _buildNode(
                                p: p,
                                def: def,
                                result: byAddr[def.address],
                                x: def.mapX * w,
                                y: def.mapY * h,
                                pillWidth: pillW,
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNode({
    required AppPalette p,
    required VagEcuDefinition def,
    required ModuleScanResult? result,
    required double x,
    required double y,
    required double pillWidth,
  }) {
    final isSelected = selectedAddress == def.address;
    final Color statusColor;
    if (result == null || !result.reachable) {
      statusColor = p.textFaint;
    } else if (result.hasCriticalFault) {
      statusColor = p.danger;
    } else if (result.hasFaults) {
      statusColor = p.warning;
    } else {
      statusColor = p.ok;
    }

    final faultCount = result?.dtcs.length ?? 0;

    final effectiveWidth = def.address == '01' ? pillWidth + 8 : pillWidth;

    return Positioned(
      left: x - (effectiveWidth / 2),
      top: y - 15,
      child: Tooltip(
        message: '${def.address} ${def.shortName} • ${faultCount == 0 ? "OK" : "Ошибок: $faultCount"}',
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onSelectModule(isSelected ? null : def.address),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: effectiveWidth,
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
            decoration: BoxDecoration(
              color: isSelected ? p.accent : p.nodeBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected ? p.accent : p.cardBorder,
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: p.isDark ? 0.25 : 0.06),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.white : statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    def.shortName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: isSelected ? Colors.white : p.textPrimary,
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

class _Dot extends StatelessWidget {
  const _Dot({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _CarSilhouettePainter extends CustomPainter {
  _CarSilhouettePainter({
    required this.palette,
    required this.definitions,
  });

  final AppPalette palette;
  final List<VagEcuDefinition> definitions;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bodyRect = RRect.fromRectAndCorners(
      Rect.fromLTRB(w * 0.23, h * 0.06, w * 0.77, h * 0.94),
      topLeft: const Radius.circular(52),
      topRight: const Radius.circular(52),
      bottomLeft: const Radius.circular(34),
      bottomRight: const Radius.circular(34),
    );

    final bodyFill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [palette.carBodyTop, palette.carBodyBottom],
      ).createShader(bodyRect.outerRect);
    canvas.drawRRect(bodyRect, bodyFill);

    final bodyStroke = Paint()
      ..color = palette.cardBorder
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(bodyRect, bodyStroke);

    final wheelPaint = Paint()..color = palette.carWheel.withValues(alpha: 0.45);
    for (final rect in [
      Rect.fromLTWH(w * 0.17, h * 0.17, w * 0.06, h * 0.14),
      Rect.fromLTWH(w * 0.77, h * 0.17, w * 0.06, h * 0.14),
      Rect.fromLTWH(w * 0.17, h * 0.69, w * 0.06, h * 0.14),
      Rect.fromLTWH(w * 0.77, h * 0.69, w * 0.06, h * 0.14),
    ]) {
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(5)), wheelPaint);
    }

    final glassPaint = Paint()..color = palette.carGlass;
    final windshield = Path()
      ..moveTo(w * 0.30, h * 0.36)
      ..quadraticBezierTo(w * 0.50, h * 0.31, w * 0.70, h * 0.36)
      ..lineTo(w * 0.66, h * 0.48)
      ..lineTo(w * 0.34, h * 0.48)
      ..close();
    canvas.drawPath(windshield, glassPaint);

    final rearGlass = Path()
      ..moveTo(w * 0.33, h * 0.71)
      ..lineTo(w * 0.67, h * 0.71)
      ..lineTo(w * 0.69, h * 0.83)
      ..quadraticBezierTo(w * 0.50, h * 0.86, w * 0.31, h * 0.83)
      ..close();
    canvas.drawPath(rearGlass, glassPaint);

    // Деликатные линии шины CAN
    final gw = definitions.firstWhere((d) => d.address == '19');
    final gwOffset = Offset(gw.mapX * w, gw.mapY * h);
    final canPaint = Paint()
      ..color = palette.textFaint.withValues(alpha: 0.22)
      ..strokeWidth = 1.0;

    for (final def in definitions) {
      if (def.address == '19') continue;
      canvas.drawLine(gwOffset, Offset(def.mapX * w, def.mapY * h), canPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CarSilhouettePainter oldDelegate) => true;
}
