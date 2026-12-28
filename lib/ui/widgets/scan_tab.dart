import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/dtc_entry.dart';
import '../../models/vehicle_snapshot.dart';
import '../../services/root_cause_analyzer.dart';
import '../app_theme.dart';
import 'apple_components.dart';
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

  void _openClusterSheet(RootCauseCluster cluster) {
    final p = AppPalette.of(context);
    final accent = switch (cluster.severity) {
      DtcSeverity.critical => p.danger,
      DtcSeverity.warning => p.warning,
      DtcSeverity.info => p.accent,
    };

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
                  AppleStatusPill(label: '${cluster.totalAffectedCount} ош.', color: accent),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                cluster.title,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                cluster.summary,
                style: TextStyle(fontSize: 14, height: 1.45, color: p.textMuted),
              ),
              if (cluster.consequenceDtcs.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: cluster.consequenceDtcs.map((c) {
                    return ActionChip(
                      label: Text('${c.ecuName} ${c.code}', style: const TextStyle(fontSize: 11.5)),
                      onPressed: () {
                        final targetModule = widget.snapshot?.modules
                            .where((m) => m.address == c.ecuAddress)
                            .firstOrNull;
                        Navigator.of(ctx).pop();
                        if (targetModule != null) {
                          _openModuleSheet(targetModule);
                        }
                      },
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'Что проверить',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.textPrimary),
              ),
              const SizedBox(height: 8),
              AppleGroupedCard(
                children: cluster.actionChecklist
                    .map(
                      (step) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        child: Text(
                          step,
                          style: TextStyle(fontSize: 13.5, height: 1.4, color: p.textPrimary),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.ok.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  cluster.moneySavedHint,
                  style: TextStyle(fontSize: 13, color: p.moneySavedText),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openModuleSheet(ModuleScanResult m) {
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
                      '${m.address} ${m.shortName}',
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.3),
                    ),
                  ),
                  if (m.dtcs.isNotEmpty)
                    IconButton(
                      tooltip: 'Копировать коды блока',
                      icon: const Icon(Icons.copy_outlined, size: 19),
                      onPressed: () async {
                        final text = StringBuffer()
                          ..writeln('${m.address} ${m.name} (ПО ${m.partNumber ?? "—"})');
                        for (final d in m.dtcs) {
                          text.writeln('• ${d.code} [${d.statusLabel}]: ${d.title}');
                        }
                        try {
                          await Clipboard.setData(ClipboardData(text: text.toString().trim()));
                        } catch (_) {}
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Коды блока ${m.address} скопированы')),
                        );
                      },
                    ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              Text(
                m.reachable
                    ? 'ПО ${m.partNumber ?? "—"} (v${m.softwareVersion ?? "—"})'
                        '${m.mileageKm != null ? " • ${m.mileageKm} км" : ""}'
                    : 'Нет ответа по шине CAN',
                style: TextStyle(fontSize: 13, color: p.textMuted),
              ),
              const SizedBox(height: 16),
              if (!m.reachable)
                AppleGroupedCard(
                  children: [
                    ListTile(
                      leading: Icon(Icons.link_off, color: p.textFaint),
                      title: const Text('Блок не ответил'),
                      subtitle: Text(
                        'Возможно, этот узел отсутствует в комплектации автомобиля (например, нет полного привода Haldex).',
                        style: TextStyle(fontSize: 12.5, color: p.textMuted),
                      ),
                    ),
                  ],
                )
              else if (m.dtcs.isEmpty)
                AppleGroupedCard(
                  children: [
                    ListTile(
                      leading: Icon(Icons.check_circle, color: p.ok),
                      title: const Text('Ошибок нет'),
                    ),
                  ],
                )
              else
                AppleGroupedCard(
                  children: m.dtcs.map((d) {
                    final sevColor = switch (d.severity) {
                      DtcSeverity.critical => p.danger,
                      DtcSeverity.warning => p.warning,
                      DtcSeverity.info => p.accent,
                    };
                    return Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              AppleStatusPill(label: d.code, color: sevColor),
                              Text(d.statusLabel, style: TextStyle(fontSize: 12, color: p.textFaint)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(d.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          Text(d.description, style: TextStyle(fontSize: 13, color: p.textMuted)),
                          if (d.estimatedRepairRub != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Оценка: ${d.estimatedRepairRub!}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: p.textMuted,
                              ),
                            ),
                          ],
                          if (d.freezeFrame != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Стоп-кадр: ${d.freezeFrame!.mileageKm} км • '
                              '${d.freezeFrame!.voltageV.toStringAsFixed(1)} V • '
                              '${d.freezeFrame!.engineRpm} об/мин • ${d.freezeFrame!.coolantTempC}°C',
                              style: TextStyle(fontSize: 12, color: p.accent),
                            ),
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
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

    final totalDtcs = snap.allDtcs.length;
    final filteredModules = _selectedEcuAddress == null
        ? snap.modules
        : snap.modules.where((m) => m.address == _selectedEcuAddress).toList();

    final statusColor = totalDtcs == 0
        ? p.ok
        : snap.allDtcs.any((d) => d.severity == DtcSeverity.critical)
            ? p.danger
            : p.warning;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        // --- Лаконичная верхняя сводка (минимум текста) ---
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    totalDtcs == 0 ? 'Всё в порядке' : 'Ошибок: $totalDtcs',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.6,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    totalDtcs == 0
                        ? 'Все ${snap.modules.length} блоков чистые'
                        : 'Причин: ${widget.clusters.length} • VIN ${snap.vin}',
                    style: TextStyle(fontSize: 13, color: p.textMuted),
                  ),
                ],
              ),
            ),
            if (totalDtcs > 0)
              OutlinedButton(
                onPressed: widget.isBusy ? null : widget.onClearDtcs,
                child: const Text('Сбросить'),
              ),
          ],
        ),
        const SizedBox(height: 14),

        // --- 3 чистые цифры (Apple Health style) ---
        Row(
          children: [
            Expanded(
              child: AppleStatCard(
                label: 'Блоки',
                value: '${snap.modules.where((m) => m.reachable).length}/${snap.modules.length}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppleStatCard(
                label: 'АКБ',
                value: snap.metrics.batteryVoltageV.toStringAsFixed(1),
                unit: 'V',
                valueColor: snap.metrics.batteryVoltageV < 12.0 ? p.warning : p.textPrimary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppleStatCard(
                label: 'Сброс',
                value: '${snap.metrics.distanceSinceClearKm}',
                unit: 'км',
                valueColor: snap.metrics.distanceSinceClearKm < 150 ? p.danger : p.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // --- 2D-схема авто ---
        CarTopologyWidget(
          modules: snap.modules,
          selectedAddress: _selectedEcuAddress,
          onSelectModule: (addr) => setState(() => _selectedEcuAddress = addr),
        ),
        if (_selectedEcuAddress != null) ...[
          const SizedBox(height: 10),
          Builder(
            builder: (context) {
              final sel = snap.modules
                  .where((m) => m.address == _selectedEcuAddress)
                  .firstOrNull;
              if (sel == null) return const SizedBox.shrink();
              final statusColor = !sel.reachable
                  ? p.textFaint
                  : sel.hasCriticalFault
                      ? p.danger
                      : sel.hasFaults
                          ? p.warning
                          : p.ok;
              final statusLabel = !sel.reachable
                  ? 'Нет связи'
                  : sel.hasFaults
                      ? 'Ошибок: ${sel.dtcs.length}'
                      : 'OK';
              return AppleGroupedCard(
                children: [
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                    leading: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                    ),
                    title: Text(
                      '${sel.address} ${sel.shortName}',
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '$statusLabel • Нажмите, чтобы открыть подробности',
                      style: TextStyle(fontSize: 12, color: p.textMuted),
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: () => _openModuleSheet(sel),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        minimumSize: const Size(0, 32),
                      ),
                      child: const Text('Открыть', style: TextStyle(fontSize: 12.5)),
                    ),
                    onTap: () => _openModuleSheet(sel),
                  ),
                ],
              );
            },
          ),
        ],

        // --- Главные причины (компактно, подробности по клику!) ---
        if (widget.clusters.isNotEmpty) ...[
          const AppleSectionHeader(title: 'Главные причины'),
          AppleGroupedCard(
            children: widget.clusters.map((cluster) {
              final accent = switch (cluster.severity) {
                DtcSeverity.critical => p.danger,
                DtcSeverity.warning => p.warning,
                DtcSeverity.info => p.accent,
              };
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                ),
                title: Text(
                  cluster.title,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  cluster.consequenceDtcs.isEmpty
                      ? 'Нажмите для плана проверки'
                      : 'Включает ${cluster.consequenceDtcs.length} следствий • Нажмите подробнее',
                  style: TextStyle(fontSize: 12.5, color: p.textMuted),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppleStatusPill(label: '${cluster.totalAffectedCount}', color: accent),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right, size: 18, color: p.textFaint),
                  ],
                ),
                onTap: () => _openClusterSheet(cluster),
              );
            }).toList(),
          ),
        ],

        // --- Блоки управления (единый iOS-список) ---
        AppleSectionHeader(
          title: _selectedEcuAddress == null
              ? 'Блоки управления'
              : 'Блок $_selectedEcuAddress',
          trailing: _selectedEcuAddress == null
              ? null
              : TextButton(
                  onPressed: () => setState(() => _selectedEcuAddress = null),
                  child: const Text('Показать все'),
                ),
        ),
        AppleGroupedCard(
          children: filteredModules.map((m) {
            final hasFaults = m.dtcs.isNotEmpty;
            final badgeColor = !m.reachable
                ? p.textFaint
                : m.hasCriticalFault
                    ? p.danger
                    : hasFaults
                        ? p.warning
                        : p.ok;
            final badgeText = !m.reachable
                ? 'Нет связи'
                : hasFaults
                    ? '${m.dtcs.length}'
                    : 'OK';
            return ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              leading: SizedBox(
                width: 28,
                child: Text(
                  m.address,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: p.textFaint,
                  ),
                ),
              ),
              title: Text(
                m.shortName,
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppleStatusPill(
                    label: badgeText,
                    color: badgeColor,
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, size: 18, color: p.textFaint),
                ],
              ),
              onTap: () => _openModuleSheet(m),
            );
          }).toList(),
        ),
      ],
    );
  }
}
