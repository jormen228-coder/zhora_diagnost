import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../models/vehicle_snapshot.dart';
import '../../services/pre_purchase_inspector.dart';

class BuyerCheckTab extends StatelessWidget {
  const BuyerCheckTab({
    super.key,
    required this.snapshot,
    required this.report,
  });

  final VehicleSnapshot? snapshot;
  final PrePurchaseReport? report;

  @override
  Widget build(BuildContext context) {
    final snap = snapshot;
    final rep = report;
    if (snap == null || rep == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final (verdictColor, verdictIcon) = switch (rep.verdict) {
      BuyerVerdictLevel.green => (const Color(0xFF4ADE80), Icons.verified),
      BuyerVerdictLevel.yellow => (const Color(0xFFFBBF24), Icons.warning_amber_rounded),
      BuyerVerdictLevel.red => (const Color(0xFFF87171), Icons.gpp_bad),
    };

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // --- Карточка итогового вердикта ---
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              colors: [
                verdictColor.withValues(alpha: 0.22),
                const Color(0xFF161D29),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: verdictColor.withValues(alpha: 0.6), width: 1.4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(verdictIcon, color: verdictColor, size: 34),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ВЕРДИКТ АВТОПОДБОРЩИКА VAG',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 1.1,
                            color: Colors.white60,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          rep.headline,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: verdictColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                rep.recommendation,
                style: const TextStyle(fontSize: 14, height: 1.4),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Оценка ближайших вложений / торг',
                            style: TextStyle(fontSize: 11, color: Colors.white60),
                          ),
                          Text(
                            rep.estimatedInvestmentRub == 0
                                ? '0 ₽ (вложений не требуется)'
                                : '~${_fmtNum(rep.estimatedInvestmentRub)} ₽',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: () async {
                      final text = rep.buildShareableText(snap);
                      await Clipboard.setData(ClipboardData(text: text));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Отчёт скопирован в буфер обмена (можно отправить в Telegram/WhatsApp)'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_all, size: 18),
                    label: const Text('Скопировать отчёт'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // --- Таблица сверки пробегов по блокам ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.compare_arrows, color: Color(0xFF38BDF8)),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Сверка пробега по блокам ЭБУ',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                    if (rep.mileageDiscrepancyKm > 2000)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF87171).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Скрутка: −${_fmtNum(rep.mileageDiscrepancyKm)} км',
                          style: const TextStyle(
                            color: Color(0xFFF87171),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                ...rep.mileageTable.entries.map((entry) {
                  final maxKm = rep.mileageTable.values.reduce((a, b) => a > b ? a : b);
                  final suspicious = (maxKm - entry.value) > 2000;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.key,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                        Text(
                          '${_fmtNum(entry.value)} км',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: suspicious
                                ? const Color(0xFFF87171)
                                : const Color(0xFF4ADE80),
                          ),
                        ),
                        if (suspicious) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.error, size: 16, color: Color(0xFFF87171)),
                        ],
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // --- Детальный чек-лист проверок ---
        const Text(
          'Детальный чек-лист VAG',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...rep.checks.map((c) {
          final (color, icon) = switch (c.status) {
            CheckStatus.ok => (const Color(0xFF4ADE80), Icons.check_circle_outline),
            CheckStatus.warning => (const Color(0xFFFBBF24), Icons.warning_amber_rounded),
            CheckStatus.critical => (const Color(0xFFF87171), Icons.cancel_outlined),
          };
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: Icon(icon, color: color, size: 28),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      c.title,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                    ),
                  ),
                  Text(
                    c.valueText,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  c.details,
                  style: const TextStyle(fontSize: 13, color: Colors.white70),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  static String _fmtNum(int n) {
    final s = n.toString();
    final out = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) out.write(' ');
      out.write(s[i]);
    }
    return out.toString();
  }
}
