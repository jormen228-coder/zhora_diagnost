import 'package:material_ui/material_ui.dart';

import '../../models/vehicle_snapshot.dart';
import '../../services/garage_repository.dart';
import '../../services/pre_purchase_inspector.dart';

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
          title: const Text('Новая запись о ТО'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Что сделали (например: Замена масла + фильтры)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: kmCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Пробег (км)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: costCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Стоимость (₽)'),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: isOil,
                  onChanged: (v) => setDlgState(() => isOil = v ?? false),
                  title: const Text('Сбросить интервал масла ДВС (7 500 км)'),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: isDsg,
                  onChanged: (v) => setDlgState(() => isDsg = v ?? false),
                  title: const Text('Сбросить интервал масла DSG (60 000 км)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Сохранить'),
            ),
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
      await widget.garage.addServiceLog(
        car.vin,
        entry,
        isEngineOil: isOil,
        isDsgOil: isDsg,
      );
      widget.onGarageChanged();
      if (mounted) setState(() {});
    }
  }

  Future<void> _showEditPlateDialog(GarageVehicle car) async {
    final ctrl = TextEditingController(text: car.plateNumber == 'Не указан' ? '' : car.plateNumber);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Госномер автомобиля'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'Например: А777МР 77'),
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
      padding: const EdgeInsets.all(16),
      children: [
        // --- Карточка текущего авто в гараже ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF38BDF8).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.garage, color: Color(0xFF38BDF8), size: 28),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            car.name,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'VIN: ${car.vin} • ${car.engineCode} • ${car.gearboxCode}',
                            style: const TextStyle(fontSize: 12, color: Colors.white60),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.edit, size: 16),
                      label: Text('Госномер: ${car.plateNumber}'),
                      onPressed: () => _showEditPlateDialog(car),
                    ),
                    Chip(
                      label: Text('Реальный пробег: ${PrePurchaseReport.formatNum(currentKm)} км'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // --- Напоминания ТО по пробегу ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Напоминания о регламентном ТО (VAG)',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _MaintenanceBar(
                  title: 'Масло двигателя (рекомендация TSI/TDI: раз в 7 500 км)',
                  progress: (oilSince / oilInterval).clamp(0.0, 1.0),
                  statusText: oilRemain > 0
                      ? 'Осталось ${PrePurchaseReport.formatNum(oilRemain)} км'
                      : 'Просрочено на ${PrePurchaseReport.formatNum(oilRemain.abs())} км!',
                  urgent: oilRemain <= 1000,
                ),
                const SizedBox(height: 12),
                _MaintenanceBar(
                  title: 'Масло в КПП / DSG (раз в 60 000 км)',
                  progress: (dsgSince / dsgInterval).clamp(0.0, 1.0),
                  statusText: dsgRemain > 0
                      ? 'Осталось ${PrePurchaseReport.formatNum(dsgRemain)} км'
                      : 'Просрочено на ${PrePurchaseReport.formatNum(dsgRemain.abs())} км!',
                  urgent: dsgRemain <= 5000,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // --- Сервисная книжка (сохраняется в SharedPreferences) ---
        Row(
          children: [
            const Expanded(
              child: Text(
                'Сервисная книжка (сохраняется локально)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            FilledButton.icon(
              onPressed: () => _showAddServiceDialog(car, currentKm),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Добавить ТО'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...car.serviceLogs.map(
          (log) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const Icon(Icons.build_circle_outlined, color: Color(0xFF4ADE80)),
              title: Text(log.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              subtitle: Text(
                '${log.date.toLocal().toString().substring(0, 10)} • '
                '${PrePurchaseReport.formatNum(log.mileageKm)} км'
                '${log.notes != null ? " • ${log.notes}" : ""}',
                style: const TextStyle(fontSize: 12, color: Colors.white60),
              ),
              trailing: Text(
                '${PrePurchaseReport.formatNum(log.costRub)} ₽',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF38BDF8),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // --- Все авто в гараже ---
        if (widget.garage.vehicles.length > 1) ...[
          Text(
            'Все сохранённые автомобили в гараже (${widget.garage.vehicles.length})',
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ...widget.garage.vehicles.map(
            (v) => Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.directions_car_outlined),
                title: Text(v.name, style: const TextStyle(fontSize: 13.5)),
                subtitle: Text('VIN: ${v.vin} • Записей ТО: ${v.serviceLogs.length}', style: const TextStyle(fontSize: 12)),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _MaintenanceBar extends StatelessWidget {
  const _MaintenanceBar({
    required this.title,
    required this.progress,
    required this.statusText,
    required this.urgent,
  });

  final String title;
  final double progress;
  final String statusText;
  final bool urgent;

  @override
  Widget build(BuildContext context) {
    final color = urgent ? const Color(0xFFF87171) : const Color(0xFF4ADE80);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: const TextStyle(fontSize: 13))),
            Text(
              statusText,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: color),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: Colors.white12,
            color: color,
          ),
        ),
      ],
    );
  }
}
