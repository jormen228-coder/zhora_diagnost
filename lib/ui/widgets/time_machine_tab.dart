import 'package:material_ui/material_ui.dart';

import '../../models/vehicle_snapshot.dart';
import '../../protocol/vag_uds_client.dart';
import '../../services/coding_time_machine.dart';
import '../app_theme.dart';

class TimeMachineTab extends StatefulWidget {
  const TimeMachineTab({
    super.key,
    required this.snapshot,
    required this.history,
    required this.timeMachine,
    required this.isBusy,
    required this.onApplyCoding,
    required this.onTestSecurityAccess,
  });

  final VehicleSnapshot? snapshot;
  final List<VehicleSnapshot> history;
  final CodingTimeMachine timeMachine;
  final bool isBusy;
  final Future<void> Function({
    required String ecuAddress,
    required String newCodingHex,
    required String note,
  }) onApplyCoding;
  final Future<SecurityAccessResult> Function(String ecuAddress, String? pin)
      onTestSecurityAccess;

  @override
  State<TimeMachineTab> createState() => _TimeMachineTabState();
}

class _TimeMachineTabState extends State<TimeMachineTab> {
  static const List<(String, String)> _codingEcus = [
    ('17', '17 Приборка'),
    ('09', '09 BCM Свет'),
    ('08', '08 Климат'),
    ('44', '44 Рейка'),
  ];

  String _selectedEcu = '17';
  int _selectedByte = 1;
  bool _showByteHelper = false;
  SecurityAccessResult? _lastSecurityResult;

  Future<void> _openSecurityDialog() async {
    final defaultPin = VagUdsClient.knownVagLoginPins[_selectedEcu] ?? '20103';
    final pinCtrl = TextEditingController(text: defaultPin);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('UDS Security Access (27) — Блок $_selectedEcu'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Введите 5-значный код доступа (Login PIN) для разблокировки кодирования/адаптаций VAG:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: pinCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'VAG Login PIN (по умолч. $defaultPin)',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Разблокировать (27 03)')),
        ],
      ),
    );
    if (ok == true) {
      final res = await widget.onTestSecurityAccess(_selectedEcu, pinCtrl.text.trim());
      if (!mounted) return;
      setState(() => _lastSecurityResult = res);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final snap = widget.snapshot;
    if (snap == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final currentCoding = snap.codingsByModule[_selectedEcu] ?? '';
    final bytes = CodingTimeMachine.hexToBytes(currentCoding);
    final safeByteIndex = bytes.isEmpty ? 0 : _selectedByte.clamp(0, bytes.length - 1);

    final baselineSnap = widget.history.firstWhere(
      (s) => s.codingsByModule.containsKey(_selectedEcu),
      orElse: () => snap,
    );
    final baselineCoding = baselineSnap.codingsByModule[_selectedEcu] ?? currentCoding;
    final diffsFromBaseline = widget.timeMachine.diff(baselineCoding, currentCoding);
    final features = CodingTimeMachine.featuresForEcu(_selectedEcu);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _codingEcus.map((pair) {
            final selected = _selectedEcu == pair.$1;
            return ChoiceChip(
              label: Text(pair.$2),
              selected: selected,
              onSelected: (_) {
                setState(() {
                  _selectedEcu = pair.$1;
                  _selectedByte = 0;
                  _lastSecurityResult = null;
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 14),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.history_edu, color: p.accent, size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Time Machine — Блок $_selectedEcu',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Заводской бэкап сохранён. Перед записью выполняется UDS Security Access (27).',
                            style: TextStyle(fontSize: 12.5, color: p.textMuted),
                          ),
                        ],
                      ),
                    ),
                    if (diffsFromBaseline.isNotEmpty)
                      FilledButton.icon(
                        onPressed: widget.isBusy
                            ? null
                            : () => widget.onApplyCoding(
                                  ecuAddress: _selectedEcu,
                                  newCodingHex: baselineCoding,
                                  note: 'Откат блока $_selectedEcu к заводской кодировке',
                                ),
                        icon: const Icon(Icons.restore, size: 18),
                        label: const Text('Откатить на завод'),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Long Coding (DID 0x0600):',
                      style: TextStyle(fontSize: 12, color: p.textFaint),
                    ),
                    Wrap(
                      spacing: 6,
                      children: [
                        OutlinedButton.icon(
                          onPressed: widget.isBusy ? null : _openSecurityDialog,
                          icon: Icon(
                            _lastSecurityResult?.granted == true ? Icons.lock_open : Icons.vpn_key_outlined,
                            size: 16,
                            color: _lastSecurityResult?.granted == true ? p.ok : p.accent,
                          ),
                          label: Text(
                            _lastSecurityResult?.granted == true ? 'Доступ 27 открыт' : 'Security Access (27)',
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() => _showByteHelper = !_showByteHelper),
                          icon: Icon(_showByteHelper ? Icons.visibility_off : Icons.developer_board, size: 16),
                          label: Text(_showByteHelper ? 'Скрыть Byte/Bit' : 'Long Coding Helper'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: p.codeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    currentCoding.isEmpty ? 'Нет данных' : CodingTimeMachine.formatHex(currentCoding),
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      color: p.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (_lastSecurityResult != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Security Access 27: ${_lastSecurityResult!.message}'
                    '${_lastSecurityResult!.seedHex != null ? " (Seed: ${_lastSecurityResult!.seedHex} → Key: ${_lastSecurityResult!.keyHex ?? "—"})" : ""}',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      color: _lastSecurityResult!.granted ? p.ok : p.danger,
                    ),
                  ),
                ],
                if (diffsFromBaseline.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: diffsFromBaseline
                        .map(
                          (d) => Chip(
                            backgroundColor: p.warning.withValues(alpha: 0.16),
                            side: BorderSide(color: p.warning.withValues(alpha: 0.5)),
                            label: Text(
                              'Байт ${d.byteIndex}: ${d.oldByteHex} → ${d.newByteHex}',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                color: p.warning,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
        ),

        if (_showByteHelper && bytes.isNotEmpty) ...[
          const SizedBox(height: 14),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: p.accent.withValues(alpha: 0.5)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Long Coding Helper (экспертный редактор байтов и битов)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: List.generate(bytes.length, (idx) {
                      final active = idx == safeByteIndex;
                      final hex = bytes[idx].toRadixString(16).toUpperCase().padLeft(2, '0');
                      return InkWell(
                        onTap: () => setState(() => _selectedByte = idx),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 48,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            color: active ? p.accent.withValues(alpha: 0.22) : p.codeBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: active ? p.accent : p.cardBorder,
                            ),
                          ),
                          child: Column(
                            children: [
                              Text('B$idx', style: TextStyle(fontSize: 9.5, color: p.textFaint)),
                              Text(
                                hex,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Байт $safeByteIndex (0x${bytes[safeByteIndex].toRadixString(16).toUpperCase().padLeft(2, '0')} = '
                    '${bytes[safeByteIndex].toRadixString(2).padLeft(8, '0')})',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      color: p.accent,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...List.generate(8, (bit) {
                    final isOn = widget.timeMachine.isBitEnabled(currentCoding, safeByteIndex, bit);
                    final known = CodingTimeMachine.describeBit(_selectedEcu, safeByteIndex, bit);
                    return CheckboxListTile(
                      dense: true,
                      value: isOn,
                      onChanged: widget.isBusy
                          ? null
                          : (val) {
                              final updated = widget.timeMachine.setBit(
                                currentCoding,
                                safeByteIndex,
                                bit,
                                val ?? false,
                              );
                              widget.onApplyCoding(
                                ecuAddress: _selectedEcu,
                                newCodingHex: updated,
                                note: 'Helper Блок $_selectedEcu: Байт $safeByteIndex Бит $bit = ${val == true ? 1 : 0}',
                              );
                            },
                      title: Text(
                        known != null ? 'Бит $bit — ${known.title}' : 'Бит $bit (заводской флаг)',
                        style: TextStyle(
                          fontSize: 13,
                          color: known != null ? p.textPrimary : p.textMuted,
                          fontWeight: known != null ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ],

        const SizedBox(height: 16),

        Text(
          'Скрытые функции блока $_selectedEcu (${features.length} шт.)',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...features.map((feature) {
          final enabled = widget.timeMachine.isBitEnabled(
            currentCoding,
            feature.byteIndex,
            feature.bitIndex,
          );
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: SwitchListTile(
              value: enabled,
              onChanged: widget.isBusy || currentCoding.isEmpty
                  ? null
                  : (val) {
                      final updated = widget.timeMachine.setBit(
                        currentCoding,
                        feature.byteIndex,
                        feature.bitIndex,
                        val,
                      );
                      widget.onApplyCoding(
                        ecuAddress: _selectedEcu,
                        newCodingHex: updated,
                        note: '${val ? "Включено" : "Выключено"}: ${feature.title}',
                      );
                    },
              title: Text(
                feature.title,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
              ),
              subtitle: Text(
                '${feature.description} (Байт ${feature.byteIndex}, Бит ${feature.bitIndex})',
                style: TextStyle(fontSize: 12.5, color: p.textMuted),
              ),
            ),
          );
        }),
        const SizedBox(height: 16),

        const Text(
          'История точек восстановления (Снимки)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...widget.history.reversed.where((s) => s.codingsByModule.containsKey(_selectedEcu)).map((s) {
          final coding = s.codingsByModule[_selectedEcu]!;
          final isCurrent = coding == currentCoding;
          final diffs = widget.timeMachine.diff(currentCoding, coding);
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(
                isCurrent ? Icons.check_circle : Icons.backup_outlined,
                color: isCurrent ? p.ok : p.textFaint,
              ),
              title: Text(
                s.note ?? 'Снимок кодировки',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${s.timestamp.toLocal().toString().substring(0, 16)} • '
                '${diffs.isEmpty ? "Совпадает с текущей" : "Отличий в байтах: ${diffs.length}"}',
                style: TextStyle(fontSize: 12, color: p.textMuted),
              ),
              trailing: isCurrent
                  ? const Chip(label: Text('Активна', style: TextStyle(fontSize: 11)))
                  : OutlinedButton(
                      onPressed: widget.isBusy
                          ? null
                          : () => widget.onApplyCoding(
                                ecuAddress: _selectedEcu,
                                newCodingHex: coding,
                                note: 'Откат к версии: ${s.note ?? s.id}',
                              ),
                      child: const Text('Откатить'),
                    ),
            ),
          );
        }),
      ],
    );
  }
}
