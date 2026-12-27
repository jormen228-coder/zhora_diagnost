import 'package:material_ui/material_ui.dart';

import '../../models/vehicle_snapshot.dart';
import '../../services/garage_repository.dart';
import '../../services/pre_purchase_inspector.dart';
import '../app_theme.dart';
import 'apple_components.dart';

class GarageTab extends StatefulWidget {
  const GarageTab({
    super.key,
    required this.snapshot,
    required this.garage,
    required this.onGarageChanged,
  });

  final VehicleSnapshot? snapshot;
  final GarageRepository garage;
  final VoidCallback onGarageChanged;

  @override
  State<GarageTab> createState() => _GarageTabState();
}

class _GarageTabState extends State<GarageTab> {
  Future<void> _showAddServiceDialog(GarageVehicle car, int currentKm) async {
    final titleCtrl = TextEditingController();
    final kmCtrl = TextEditingController(text: '$currentKm');
    final costCtrl = TextEditingController(text: '9500');
    var isOil = false;
    var isDsg = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Новая запись ТО'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Работы (например: Масло + фильтры)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: kmCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Пробег, км'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: costCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Сумма, ₽'),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: isOil,
                  onChanged: (v) => setDlgState(() => isOil = v ?? false),
                  title: const Text('Сбросить интервал масла ДВС'),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: isDsg,
                  onChanged: (v) => setDlgState(() => isDsg = v ?? false),
                  title: const Text('Сбросить интервал масла DSG'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Отмена')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Сохранить')),
          ],
        ),
      ),
    );

    if (saved == true && titleCtrl.text.trim().isNotEmpty) {
      final entry = ServiceLogEntry(
        id: 'to_${DateTime.now().millisecondsSinceEpoch}',
        date: DateTime.now(),
        mileageKm: int.tryParse(kmCtrl.text.trim()) ?? currentKm,
        title: titleCtrl.text.trim(),
        costRub: int.tryParse(costCtrl.text.trim()) ?? 0,
      );
      await widget.garage.addServiceLog(car.vin, entry, isEngineOil: isOil, isDsgOil: isDsg);
      widget.onGarageChanged();
      if (mounted) setState(() {});
    }
  }

  Future<void> _showEditPlateDialog(GarageVehicle car) async {
    final ctrl = TextEditingController(text: car.plateNumber == 'Не указан' ? '' : car.plateNumber);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Госномер'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'А777МР 77'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Сохранить')),
        ],
      ),
    );
    if (ok == true) {
      await widget.garage.updatePlate(car.vin, ctrl.text);
      widget.onGarageChanged();
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final snap = widget.snapshot;
    if (snap == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final currentKm = snap.maxMileageKm;
    final car = widget.garage.ensureVehicle(
      vin: snap.vin,
      defaultName: snap.vehicleLabel,
      currentMileageKm: currentKm,
    );

    const oilInterval = 7500;
    const dsgInterval = 60000;
    final oilSince = (currentKm - car.lastOilChangeKm).clamp(0, 999999);
    final dsgSince = (currentKm - car.lastDsgOilChangeKm).clamp(0, 999999);
    final oilRemain = oilInterval - oilSince;
    final dsgRemain = dsgInterval - dsgSince;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Гараж',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.6),
                  ),
                  Text(
                    '${car.engineCode} • ${car.gearboxCode}',
                    style: TextStyle(fontSize: 13, color: p.textMuted),
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed: () => _showAddServiceDialog(car, currentKm),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('ТО'),
            ),
          ],
        ),
        const SizedBox(height: 14),

        AppleGroupedCard(
          children: [
            ListTile(
              dense: true,
              title: const Text('Автомобиль', style: TextStyle(fontSize: 14)),
              trailing: Text(car.name, style: TextStyle(fontSize: 13.5, color: p.textMuted)),
            ),
            ListTile(
              dense: true,
              title: const Text('VIN', style: TextStyle(fontSize: 14)),
              trailing: Text(car.vin, style: TextStyle(fontFamily: 'monospace', fontSize: 12.5, color: p.textMuted)),
            ),
            ListTile(
              dense: true,
              title: const Text('Пробег', style: TextStyle(fontSize: 14)),
              trailing: Text(
                '${PrePurchaseReport.formatNum(currentKm)} км',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
            ),
            ListTile(
              dense: true,
              title: const Text('Госномер', style: TextStyle(fontSize: 14)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(car.plateNumber, style: TextStyle(fontSize: 14, color: p.accent)),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, size: 18, color: p.textFaint),
                ],
              ),
              onTap: () => _showEditPlateDialog(car),
            ),
          ],
        ),

        const AppleSectionHeader(title: 'Напоминания ТО'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                _MaintenanceBar(
                  palette: p,
                  title: 'Масло ДВС',
                  progress: (oilSince / oilInterval).clamp(0.0, 1.0),
                  statusText: oilRemain > 0
                      ? '${PrePurchaseReport.formatNum(oilRemain)} км'
                      : 'Просрочено',
                  urgent: oilRemain <= 1000,
                ),
                const SizedBox(height: 14),
                _MaintenanceBar(
                  palette: p,
                  title: 'Масло DSG',
                  progress: (dsgSince / dsgInterval).clamp(0.0, 1.0),
                  statusText: dsgRemain > 0
                      ? '${PrePurchaseReport.formatNum(dsgRemain)} км'
                      : 'Просрочено',
                  urgent: dsgRemain <= 5000,
                ),
              ],
            ),
          ),
        ),

        const AppleSectionHeader(title: 'Сервисная книжка'),
        AppleGroupedCard(
          children: car.serviceLogs.map((log) {
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              title: Text(log.title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
              subtitle: Text(
                '${log.date.toLocal().toString().substring(0, 10)} • ${PrePurchaseReport.formatNum(log.mileageKm)} км',
                style: TextStyle(fontSize: 12, color: p.textMuted),
              ),
              trailing: Text(
                '${PrePurchaseReport.formatNum(log.costRub)} ₽',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: p.textPrimary),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _MaintenanceBar extends StatelessWidget {
  const _MaintenanceBar({
    required this.palette,
    required this.title,
    required this.progress,
    required this.statusText,
    required this.urgent,
  });

  final AppPalette palette;
  final String title;
  final double progress;
  final String statusText;
  final bool urgent;

  @override
  Widget build(BuildContext context) {
    final color = urgent ? palette.danger : palette.ok;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
            Text(statusText, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            backgroundColor: palette.gridLine,
            color: color,
          ),
        ),
      ],
    );
  }
}
