import 'package:flutter/services.dart';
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
    final result = await showDialog<({String title, int km, int cost, bool isOil, bool isDsg})>(
      context: context,
      builder: (_) => _AddServiceDialog(initialKm: currentKm),
    );
    if (result == null) return;

    final entry = ServiceLogEntry(
      id: 'to_${DateTime.now().millisecondsSinceEpoch}',
      date: DateTime.now(),
      mileageKm: result.km,
      title: result.title,
      costRub: result.cost,
    );
    await widget.garage.addServiceLog(
      car.vin,
      entry,
      isEngineOil: result.isOil,
      isDsgOil: result.isDsg,
    );
    widget.onGarageChanged();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Запись ТО добавлена')),
    );
  }

  Future<void> _showRenameVehicleDialog(GarageVehicle car) async {
    final nextName = await showDialog<String>(
      context: context,
      builder: (_) => _SingleTextDialog(
        title: 'Название автомобиля',
        initialValue: car.name,
        hintText: 'Например: Мой VW Tiguan',
      ),
    );
    if (nextName != null && nextName.trim().isNotEmpty) {
      await widget.garage.renameVehicle(car.vin, nextName.trim());
      widget.onGarageChanged();
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Название автомобиля обновлено')),
      );
    }
  }

  Future<void> _showEditPlateDialog(GarageVehicle car) async {
    final plate = await showDialog<String>(
      context: context,
      builder: (_) => _SingleTextDialog(
        title: 'Госномер',
        initialValue: car.plateNumber == 'Не указан' ? '' : car.plateNumber,
        hintText: 'А777МР 77',
      ),
    );
    if (plate != null) {
      await widget.garage.updatePlate(car.vin, plate);
      widget.onGarageChanged();
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Госномер обновлён')),
      );
    }
  }

  void _showServiceEntrySheet(GarageVehicle car, ServiceLogEntry log) {
    final p = AppPalette.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    log.title,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AppleGroupedCard(
              children: [
                AppleKeyValueRow(label: 'Дата', value: log.date.toLocal().toString().substring(0, 10)),
                AppleKeyValueRow(label: 'Пробег', value: '${PrePurchaseReport.formatNum(log.mileageKm)} км'),
                AppleKeyValueRow(label: 'Сумма', value: '${PrePurchaseReport.formatNum(log.costRub)} ₽'),
              ],
            ),
            if (log.notes != null && log.notes!.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(log.notes!, style: TextStyle(fontSize: 13.5, color: p.textMuted)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  await widget.garage.removeServiceLog(car.vin, log.id);
                  widget.onGarageChanged();
                  if (!mounted) return;
                  setState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Запись ТО удалена')),
                  );
                },
                icon: Icon(Icons.delete_outline, color: p.danger, size: 18),
                label: Text('Удалить запись', style: TextStyle(color: p.danger)),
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
            AppleKeyValueRow(
              label: 'Автомобиль',
              value: car.name,
              showChevron: true,
              onTap: () => _showRenameVehicleDialog(car),
            ),
            AppleKeyValueRow(
              label: 'VIN',
              value: car.vin,
              monospaceValue: true,
              onTap: () async {
                try {
                  await Clipboard.setData(ClipboardData(text: car.vin));
                } catch (_) {}
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('VIN скопирован')),
                );
              },
            ),
            AppleKeyValueRow(
              label: 'Пробег',
              value: '${PrePurchaseReport.formatNum(currentKm)} км',
              valueColor: p.textPrimary,
            ),
            AppleKeyValueRow(
              label: 'Госномер',
              value: car.plateNumber,
              valueColor: p.accent,
              showChevron: true,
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
        if (car.serviceLogs.isEmpty)
          AppleGroupedCard(
            children: [
              ListTile(
                title: Text('Записей пока нет', style: TextStyle(fontSize: 14, color: p.textMuted)),
                subtitle: Text('Нажмите «+ ТО», чтобы добавить обслуживание', style: TextStyle(fontSize: 12, color: p.textFaint)),
              ),
            ],
          )
        else
          AppleGroupedCard(
            children: car.serviceLogs.map((log) {
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                title: Text(log.title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
                subtitle: Text(
                  '${log.date.toLocal().toString().substring(0, 10)} • ${PrePurchaseReport.formatNum(log.mileageKm)} км',
                  style: TextStyle(fontSize: 12, color: p.textMuted),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${PrePurchaseReport.formatNum(log.costRub)} ₽',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: p.textPrimary),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right, size: 18, color: p.textFaint),
                  ],
                ),
                onTap: () => _showServiceEntrySheet(car, log),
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

class _SingleTextDialog extends StatefulWidget {
  const _SingleTextDialog({
    required this.title,
    required this.initialValue,
    required this.hintText,
  });

  final String title;
  final String initialValue;
  final String hintText;

  @override
  State<_SingleTextDialog> createState() => _SingleTextDialogState();
}

class _SingleTextDialogState extends State<_SingleTextDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        decoration: InputDecoration(hintText: widget.hintText),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Отмена')),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          child: const Text('Сохранить'),
        ),
      ],
    );
  }
}

class _AddServiceDialog extends StatefulWidget {
  const _AddServiceDialog({required this.initialKm});

  final int initialKm;

  @override
  State<_AddServiceDialog> createState() => _AddServiceDialogState();
}

class _AddServiceDialogState extends State<_AddServiceDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _kmCtrl;
  late final TextEditingController _costCtrl;
  bool _isOil = false;
  bool _isDsg = false;
  String? _titleError;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController();
    _kmCtrl = TextEditingController(text: '${widget.initialKm}');
    _costCtrl = TextEditingController(text: '9500');
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _kmCtrl.dispose();
    _costCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Новая запись ТО'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: 'Работы (например: Масло + фильтры)',
                errorText: _titleError,
              ),
              onChanged: (_) {
                if (_titleError != null) setState(() => _titleError = null);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _kmCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Пробег, км'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _costCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Сумма, ₽'),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: _isOil,
              onChanged: (v) => setState(() => _isOil = v ?? false),
              title: const Text('Сбросить интервал масла ДВС'),
            ),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: _isDsg,
              onChanged: (v) => setState(() => _isDsg = v ?? false),
              title: const Text('Сбросить интервал масла DSG'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Отмена')),
        FilledButton(
          onPressed: () {
            final title = _titleCtrl.text.trim();
            if (title.isEmpty) {
              setState(() => _titleError = 'Укажите выполненные работы');
              return;
            }
            Navigator.of(context).pop((
              title: title,
              km: int.tryParse(_kmCtrl.text.trim()) ?? widget.initialKm,
              cost: int.tryParse(_costCtrl.text.trim()) ?? 0,
              isOil: _isOil,
              isDsg: _isDsg,
            ));
          },
          child: const Text('Сохранить'),
        ),
      ],
    );
  }
}
