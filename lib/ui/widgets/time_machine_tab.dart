import 'package:material_ui/material_ui.dart';

import '../../models/vehicle_snapshot.dart';
import '../../services/coding_time_machine.dart';

class TimeMachineTab extends StatelessWidget {
  const TimeMachineTab({
    super.key,
    required this.snapshot,
    required this.history,
    required this.timeMachine,
    required this.isBusy,
    required this.onApplyCoding,
  });

  final VehicleSnapshot? snapshot;
  final List<VehicleSnapshot> history;
  final CodingTimeMachine timeMachine;
  final bool isBusy;
  final Future<void> Function({required String newCodingHex, required String note})
      onApplyCoding;

  @override
  Widget build(BuildContext context) {
    final snap = snapshot;
    if (snap == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final currentCoding = snap.codingsByModule['17'] ?? '';
    // Базовая (первая сохранённая) заводская кодировка блока 17
    final baselineSnap = history.firstWhere(
      (s) => s.codingsByModule.containsKey('17'),
      orElse: () => snap,
    );
    final baselineCoding = baselineSnap.codingsByModule['17'] ?? currentCoding;
    final diffsFromBaseline = timeMachine.diff(baselineCoding, currentCoding);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // --- Заголовок и статус бэкапа ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.history_edu, color: Color(0xFF38BDF8), size: 26),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Time Machine — Блок 17 (Приборка)',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Заводской бэкап сохранён автоматически. Любое изменение можно откатить за 1 клик.',
                            style: TextStyle(fontSize: 12.5, color: Colors.white60),
                          ),
                        ],
                      ),
                    ),
                    if (diffsFromBaseline.isNotEmpty)
                      FilledButton.icon(
                        onPressed: isBusy
                            ? null
                            : () => onApplyCoding(
                                  newCodingHex: baselineCoding,
                                  note: 'Откат Time Machine к заводской кодировке',
                                ),
                        icon: const Icon(Icons.restore, size: 18),
                        label: const Text('Откатить на завод'),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Текущая строка Long Coding (DID 0x0600):',
                  style: TextStyle(fontSize: 12, color: Colors.white54),
                ),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    CodingTimeMachine.formatHex(currentCoding),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      color: Color(0xFF38BDF8),
                    ),
                  ),
                ),
                if (diffsFromBaseline.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: diffsFromBaseline
                        .map(
                          (d) => Chip(
                            backgroundColor:
                                const Color(0xFFFBBF24).withValues(alpha: 0.16),
                            side: BorderSide(
                              color: const Color(0xFFFBBF24).withValues(alpha: 0.5),
                            ),
                            label: Text(
                              'Байт ${d.byteIndex}: ${d.oldByteHex} → ${d.newByteHex}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                color: Color(0xFFFBBF24),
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
        const SizedBox(height: 16),

        // --- Безопасная активация скрытых функций VAG ---
        const Text(
          'Безопасное кодирование (1 клик, с автобэкапом)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...CodingTimeMachine.popularClusterFeatures.map((feature) {
          final enabled = timeMachine.isBitEnabled(
            currentCoding,
            feature.byteIndex,
            feature.bitIndex,
          );
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: SwitchListTile(
              value: enabled,
              onChanged: isBusy || currentCoding.isEmpty
                  ? null
                  : (val) {
                      final updated = timeMachine.setBit(
                        currentCoding,
                        feature.byteIndex,
                        feature.bitIndex,
                        val,
                      );
                      onApplyCoding(
                        newCodingHex: updated,
                        note: '${val ? "Включено" : "Выключено"}: ${feature.title}',
                      );
                    },
              title: Text(
                feature.title,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
              ),
              subtitle: Text(
                feature.description,
                style: const TextStyle(fontSize: 12.5, color: Colors.white60),
              ),
            ),
          );
        }),
        const SizedBox(height: 16),

        // --- Лента версий Time Machine ---
        const Text(
          'История точек восстановления (Снимки)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...history.reversed.where((s) => s.codingsByModule.containsKey('17')).map((s) {
          final coding = s.codingsByModule['17']!;
          final isCurrent = coding == currentCoding;
          final diffs = timeMachine.diff(currentCoding, coding);
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(
                isCurrent ? Icons.check_circle : Icons.backup_outlined,
                color: isCurrent ? const Color(0xFF4ADE80) : Colors.white54,
              ),
              title: Text(
                s.note ?? 'Снимок кодировки',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${s.timestamp.toLocal().toString().substring(0, 16)} • '
                '${diffs.isEmpty ? "Совпадает с текущей" : "Отличий в байтах: ${diffs.length}"}',
                style: const TextStyle(fontSize: 12, color: Colors.white60),
              ),
              trailing: isCurrent
                  ? const Chip(label: Text('Активна', style: TextStyle(fontSize: 11)))
                  : OutlinedButton(
                      onPressed: isBusy
                          ? null
                          : () => onApplyCoding(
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
