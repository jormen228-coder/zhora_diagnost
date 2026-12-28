import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/vehicle_snapshot.dart';
import '../../protocol/vag_uds_client.dart';
import '../../services/coding_time_machine.dart';
import '../app_theme.dart';
import 'apple_components.dart';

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
    ('17', 'Приборка'),
    ('09', 'Свет / BCM'),
    ('08', 'Климат'),
    ('44', 'Руль'),
  ];

  String _selectedEcu = '17';
  int _selectedByte = 1;
  SecurityAccessResult? _lastSecurityResult;

  Future<void> _openSecurityDialog() async {
    final defaultPin = VagUdsClient.knownVagLoginPins[_selectedEcu] ?? '20103';
    final enteredPin = await showDialog<String>(
      context: context,
      builder: (_) => _SecurityPinDialog(
        ecuAddress: _selectedEcu,
        defaultPin: defaultPin,
      ),
    );
    if (enteredPin != null) {
      final res = await widget.onTestSecurityAccess(_selectedEcu, enteredPin);
      if (!mounted) return;
      setState(() => _lastSecurityResult = res);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message)));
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Кодировки',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.6),
              ),
            ),
            if (diffsFromBaseline.isNotEmpty)
              FilledButton.icon(
                onPressed: widget.isBusy
                    ? null
                    : () => widget.onApplyCoding(
                          ecuAddress: _selectedEcu,
                          newCodingHex: baselineCoding,
                          note: 'Откат блока $_selectedEcu',
                        ),
                icon: const Icon(Icons.restore, size: 17),
                label: const Text('Откатить'),
              ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          diffsFromBaseline.isEmpty
              ? 'Заводской бэкап Time Machine активен'
              : 'Изменено байтов: ${diffsFromBaseline.length} • Можно откатить в 1 клик',
          style: TextStyle(fontSize: 13, color: diffsFromBaseline.isEmpty ? p.textMuted : p.warning),
        ),
        const SizedBox(height: 14),

        // --- Спокойный сегментированный переключатель блоков ---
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
        const SizedBox(height: 16),

        // --- Чистый iOS-список переключателей скрытых функций ---
        AppleGroupedCard(
          children: features.map((feature) {
            final enabled = widget.timeMachine.isBitEnabled(
              currentCoding,
              feature.byteIndex,
              feature.bitIndex,
            );
            return SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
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
                        note: '${val ? "Вкл" : "Выкл"}: ${feature.title}',
                      );
                    },
              title: Text(
                feature.title,
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500),
              ),
              subtitle: Text(
                feature.description,
                style: TextStyle(fontSize: 12.5, height: 1.35, color: p.textMuted),
              ),
            );
          }).toList(),
        ),

        // --- Экспертный блок (свёрнут по умолчанию, чтобы не перегружать экран!) ---
        const AppleSectionHeader(title: 'Экспертные инструменты'),
        Card(
          child: ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            title: const Text('Long Coding Helper и Security Access (27)', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
            subtitle: Text(
              currentCoding.isEmpty ? 'Нет данных' : 'Блок $_selectedEcu • ${bytes.length} байт',
              style: TextStyle(fontSize: 12, color: p.textMuted),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: widget.isBusy ? null : _openSecurityDialog,
                          icon: Icon(
                            _lastSecurityResult?.granted == true ? Icons.lock_open : Icons.vpn_key_outlined,
                            size: 16,
                          ),
                          label: const Text('Security Access (27)'),
                        ),
                        const SizedBox(width: 10),
                        if (_lastSecurityResult != null)
                          Expanded(
                            child: Text(
                              _lastSecurityResult!.granted ? 'Доступ открыт' : 'Отклонён',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: _lastSecurityResult!.granted ? p.ok : p.danger,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                      decoration: BoxDecoration(
                        color: p.codeBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              CodingTimeMachine.formatHex(currentCoding),
                              style: TextStyle(fontFamily: 'monospace', fontSize: 12.5, color: p.textPrimary),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Копировать HEX',
                            icon: const Icon(Icons.copy_outlined, size: 17),
                            visualDensity: VisualDensity.compact,
                            onPressed: currentCoding.isEmpty
                                ? null
                                : () async {
                                    try {
                                      await Clipboard.setData(ClipboardData(text: currentCoding));
                                    } catch (_) {}
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('HEX блока $_selectedEcu скопирован')),
                                    );
                                  },
                          ),
                        ],
                      ),
                    ),
                    if (diffsFromBaseline.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: diffsFromBaseline
                            .map((d) => AppleStatusPill(label: 'B${d.byteIndex}: ${d.oldByteHex}→${d.newByteHex}', color: p.warning))
                            .toList(),
                      ),
                    ],
                    if (bytes.isNotEmpty) ...[
                      const SizedBox(height: 12),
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
                              width: 44,
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              decoration: BoxDecoration(
                                color: active ? p.accent.withValues(alpha: 0.16) : p.bg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: active ? p.accent : p.cardBorder),
                              ),
                              child: Column(
                                children: [
                                  Text('B$idx', style: TextStyle(fontSize: 9.5, color: p.textFaint)),
                                  Text(hex, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600, fontSize: 12.5)),
                                ],
                              ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 8),
                      ...List.generate(8, (bit) {
                        final isOn = widget.timeMachine.isBitEnabled(currentCoding, safeByteIndex, bit);
                        final known = CodingTimeMachine.describeBit(_selectedEcu, safeByteIndex, bit);
                        return CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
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
                                    note: 'Блок $_selectedEcu B$safeByteIndex.$bit',
                                  );
                                },
                          title: Text(
                            known != null ? 'Бит $bit — ${known.title}' : 'Бит $bit',
                            style: TextStyle(
                              fontSize: 13,
                              color: known != null ? p.textPrimary : p.textMuted,
                            ),
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),

        // --- История Time Machine ---
        const AppleSectionHeader(title: 'Точки восстановления Time Machine'),
        AppleGroupedCard(
          children: widget.history.reversed.where((s) => s.codingsByModule.containsKey(_selectedEcu)).map((s) {
            final coding = s.codingsByModule[_selectedEcu]!;
            final isCurrent = coding == currentCoding;
            return ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              title: Text(s.note ?? 'Снимок', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
              subtitle: Text(
                s.timestamp.toLocal().toString().substring(0, 16),
                style: TextStyle(fontSize: 12, color: p.textFaint),
              ),
              trailing: isCurrent
                  ? AppleStatusPill(label: 'Активна', color: p.ok)
                  : TextButton(
                      onPressed: widget.isBusy
                          ? null
                          : () => widget.onApplyCoding(
                                ecuAddress: _selectedEcu,
                                newCodingHex: coding,
                                note: 'Откат: ${s.note ?? s.id}',
                              ),
                      child: const Text('Вернуть'),
                    ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _SecurityPinDialog extends StatefulWidget {
  const _SecurityPinDialog({
    required this.ecuAddress,
    required this.defaultPin,
  });

  final String ecuAddress;
  final String defaultPin;

  @override
  State<_SecurityPinDialog> createState() => _SecurityPinDialogState();
}

class _SecurityPinDialogState extends State<_SecurityPinDialog> {
  late final TextEditingController _pinCtrl;

  @override
  void initState() {
    super.initState();
    _pinCtrl = TextEditingController(text: widget.defaultPin);
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Доступ (27) • Блок ${widget.ecuAddress}'),
      content: TextField(
        controller: _pinCtrl,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'Login PIN (по умолч. ${widget.defaultPin})',
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Отмена')),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_pinCtrl.text.trim()),
          child: const Text('Открыть'),
        ),
      ],
    );
  }
}
