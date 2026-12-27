import 'package:material_ui/material_ui.dart';

import '../../models/dtc_entry.dart';
import '../../models/vehicle_snapshot.dart';
import '../../protocol/vag_dtc_dictionary.dart';
import '../../services/root_cause_analyzer.dart';
import '../app_theme.dart';
import 'car_topology_widget.dart';

class ScanTab extends StatefulWidget {
  const ScanTab({
    super.key,
    required this.snapshot,
    required this.clusters,
    required this.isBusy,
    required this.onRescan,
    required this.onClearDtcs,
  });

  final VehicleSnapshot? snapshot;
  final List<RootCauseCluster> clusters;
  final bool isBusy;
  final VoidCallback onRescan;
  final VoidCallback onClearDtcs;

  @override
  State<ScanTab> createState() => _ScanTabState();
}

class _ScanTabState extends State<ScanTab> {
  String? _selectedEcuAddress;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final snap = widget.snapshot;
    if (snap == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final totalDtcs = snap.allDtcs.length;
    final filteredModules = _selectedEcuAddress == null
        ? snap.modules
        : snap.modules.where((m) => m.address == _selectedEcuAddress).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _MetricChip(
              palette: p,
              icon: Icons.memory,
              label: 'Блоки VAG',
              value: '${snap.modules.where((m) => m.reachable).length}/${snap.modules.length}',
              color: p.accent,
            ),
            _MetricChip(
              palette: p,
              icon: Icons.warning_amber_rounded,
              label: 'Ошибки DTC',
              value: '$totalDtcs',
              color: totalDtcs == 0 ? p.ok : p.danger,
            ),
            _MetricChip(
              palette: p,
              icon: Icons.battery_charging_full,
              label: 'АКБ',
              value: '${snap.metrics.batteryVoltageV.toStringAsFixed(1)} V',
              color: snap.metrics.batteryVoltageV < 12.0 ? p.warning : p.ok,
            ),
            _MetricChip(
              palette: p,
              icon: Icons.speed,
              label: 'Сброс ошибок',
              value: '${snap.metrics.distanceSinceClearKm} км назад',
              color: snap.metrics.distanceSinceClearKm < 150 ? p.danger : p.textMuted,
            ),
            _MetricChip(
              palette: p,
              icon: Icons.menu_book_outlined,
              label: 'База кодов VAG',
              value: '${VagDtcDictionary.totalEntries} кодов',
              color: p.accent,
            ),
          ],
        ),
        const SizedBox(height: 16),

        CarTopologyWidget(
          modules: snap.modules,
          selectedAddress: _selectedEcuAddress,
          onSelectModule: (addr) => setState(() => _selectedEcuAddress = addr),
        ),
        const SizedBox(height: 16),

        Row(
          children: [
            Icon(Icons.auto_awesome, color: p.accent, size: 20),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Детектор первопричины 2.0',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            if (totalDtcs > 0)
              OutlinedButton.icon(
                onPressed: widget.isBusy ? null : widget.onClearDtcs,
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('Сбросить ошибки'),
              ),
          ],
        ),
        const SizedBox(height: 8),

        if (widget.clusters.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Icon(Icons.check_circle, color: p.ok, size: 32),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Ошибок по блокам не обнаружено',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Все 10 опрошенных ЭБУ VAG чистые. Перейдите в «Датчики» или «Подборщик».',
                          style: TextStyle(color: p.textMuted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ...widget.clusters.map((cluster) => _RootCauseCard(cluster: cluster, palette: p)),

        const SizedBox(height: 20),

        Row(
          children: [
            Expanded(
              child: Text(
                _selectedEcuAddress == null
                    ? 'Опрошенные блоки управления (${snap.modules.length})'
                    : 'Выбранный блок на схеме: $_selectedEcuAddress',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
            if (_selectedEcuAddress != null)
              TextButton(
                onPressed: () => setState(() => _selectedEcuAddress = null),
                child: const Text('Сбросить фильтр'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        ...filteredModules.map((m) {
          final hasFaults = m.dtcs.isNotEmpty;
          final badgeColor = m.hasCriticalFault
              ? p.danger
              : hasFaults
                  ? p.warning
                  : p.ok;
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ExpansionTile(
              initiallyExpanded: _selectedEcuAddress == m.address,
              leading: CircleAvatar(
                backgroundColor: badgeColor.withValues(alpha: 0.16),
                child: Text(
                  m.address,
                  style: TextStyle(fontWeight: FontWeight.bold, color: badgeColor),
                ),
              ),
              title: Text(
                '${m.address} — ${m.shortName}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'ПО: ${m.partNumber ?? "—"} (v${m.softwareVersion ?? "—"})'
                '${m.mileageKm != null ? " • Пробег: ${m.mileageKm} км" : ""}',
                style: TextStyle(fontSize: 12, color: p.textMuted),
              ),
              trailing: Chip(
                label: Text(
                  hasFaults ? '${m.dtcs.length} ош.' : 'OK',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: badgeColor),
                ),
                backgroundColor: badgeColor.withValues(alpha: 0.12),
                side: BorderSide.none,
              ),
              children: [
                if (m.dtcs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Неисправностей не найдено.',
                        style: TextStyle(color: p.textMuted, fontSize: 13),
                      ),
                    ),
                  )
                else
                  ...m.dtcs.map(
                    (d) => ListTile(
                      dense: true,
                      title: Text(
                        '${d.code} — ${d.title}',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Статус: ${d.statusLabel} • UDS: 0x${d.rawUdsHex}'
                            '${d.estimatedRepairRub != null ? " • Ремонт: ${d.estimatedRepairRub}" : ""}',
                            style: TextStyle(fontSize: 12, color: p.textMuted),
                          ),
                          if (d.freezeFrame != null)
                            Text(
                              'Стоп-кадр: ${d.freezeFrame!.mileageKm} км • '
                              '${d.freezeFrame!.voltageV.toStringAsFixed(1)}V • '
                              '${d.freezeFrame!.engineRpm} об/мин • '
                              '${d.freezeFrame!.coolantTempC}°C',
                              style: TextStyle(fontSize: 12, color: p.accent),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        }),
      ],
    );
  }
}

class _RootCauseCard extends StatelessWidget {
  const _RootCauseCard({required this.cluster, required this.palette});

  final RootCauseCluster cluster;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final accent = switch (cluster.severity) {
      DtcSeverity.critical => palette.danger,
      DtcSeverity.warning => palette.warning,
      DtcSeverity.info => palette.accent,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: accent.withValues(alpha: 0.55), width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.hub, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    cluster.title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: accent,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Ошибок: ${cluster.totalAffectedCount}',
                    style: TextStyle(fontSize: 12, color: accent, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              cluster.summary,
              style: TextStyle(fontSize: 13.5, height: 1.4, color: palette.textPrimary),
            ),
            if (cluster.consequenceDtcs.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: cluster.consequenceDtcs
                    .map(
                      (c) => Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          'Следствие: ${c.ecuAddress} ${c.ecuName} (${c.code})',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'План действий (от простого к сложному):',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: palette.textMuted,
              ),
            ),
            const SizedBox(height: 6),
            ...cluster.actionChecklist.map(
              (step) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  step,
                  style: TextStyle(fontSize: 13, color: palette.textMuted, height: 1.35),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.ok.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.ok.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.savings_outlined, size: 18, color: palette.ok),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      cluster.moneySavedHint,
                      style: TextStyle(fontSize: 12.5, color: palette.moneySavedText),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.palette,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final AppPalette palette;
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 11, color: palette.textFaint)),
              Text(
                value,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
