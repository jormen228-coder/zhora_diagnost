import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../models/vehicle_snapshot.dart';
import '../../services/pdf_report_generator.dart';
import '../../services/pre_purchase_inspector.dart';
import '../app_theme.dart';

class BuyerCheckTab extends StatefulWidget {
  const BuyerCheckTab({
    super.key,
    required this.snapshot,
    required this.report,
  });

  final VehicleSnapshot? snapshot;
  final PrePurchaseReport? report;

  @override
  State<BuyerCheckTab> createState() => _BuyerCheckTabState();
}

class _BuyerCheckTabState extends State<BuyerCheckTab> {
  final Set<String> _selectedExtraIds = {};
  bool _generatingPdf = false;
  final PdfReportGenerator _pdfGenerator = PdfReportGenerator();

  List<BargainExtraItem> get _selectedExtras => PrePurchaseReport.standardExtras
      .where((e) => _selectedExtraIds.contains(e.id))
      .toList(growable: false);

  Future<void> _downloadPdf(VehicleSnapshot snap, PrePurchaseReport rep) async {
    if (_generatingPdf) return;
    setState(() => _generatingPdf = true);
    try {
      final bytes = await _pdfGenerator.buildBuyerReportPdf(
        snapshot: snap,
        report: rep,
        selectedExtras: _selectedExtras,
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'zhora_diagnost_${snap.vin}.pdf',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось сформировать PDF: $e')),
      );
    } finally {
      if (mounted) setState(() => _generatingPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final snap = widget.snapshot;
    final rep = widget.report;
    if (snap == null || rep == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final (verdictColor, verdictIcon) = switch (rep.verdict) {
      BuyerVerdictLevel.green => (p.ok, Icons.verified),
      BuyerVerdictLevel.yellow => (p.warning, Icons.warning_amber_rounded),
      BuyerVerdictLevel.red => (p.danger, Icons.gpp_bad),
    };

    final extraSum = _selectedExtras.fold<int>(0, (sum, e) => sum + e.costRub);
    final grandTotal = rep.estimatedInvestmentRub + extraSum;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              colors: [
                verdictColor.withValues(alpha: p.isDark ? 0.22 : 0.14),
                p.card,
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
                        Text(
                          'ВЕРДИКТ АВТОПОДБОРЩИКА VAG',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 1.1,
                            color: p.textMuted,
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
              Text(rep.recommendation, style: const TextStyle(fontSize: 14, height: 1.4)),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: p.codeBg.withValues(alpha: p.isDark ? 0.7 : 0.8),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Итого обоснованный торг / вложения',
                          style: TextStyle(fontSize: 11.5, color: p.textMuted),
                        ),
                        Text(
                          grandTotal == 0
                              ? '0 ₽ (вложений не требуется)'
                              : '~${PrePurchaseReport.formatNum(grandTotal)} ₽'
                                  '${extraSum > 0 ? " (ЭБУ: ${PrePurchaseReport.formatNum(rep.estimatedInvestmentRub)} + осмотр: ${PrePurchaseReport.formatNum(extraSum)})" : ""}',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _generatingPdf ? null : () => _downloadPdf(snap, rep),
                          icon: _generatingPdf
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.picture_as_pdf, size: 18),
                          label: const Text('Скачать PDF'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final text = rep.buildShareableText(
                              snap,
                              selectedExtras: _selectedExtras,
                            );
                            await Clipboard.setData(ClipboardData(text: text));
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Текстовый отчёт скопирован (для Telegram/WhatsApp)'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_all, size: 18),
                          label: const Text('Копировать текст'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.compare_arrows, color: p.accent),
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
                          color: p.danger.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Скрутка: −${PrePurchaseReport.formatNum(rep.mileageDiscrepancyKm)} км',
                          style: TextStyle(
                            color: p.danger,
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
                          child: Text(entry.key, style: const TextStyle(fontSize: 14)),
                        ),
                        Text(
                          '${PrePurchaseReport.formatNum(entry.value)} км',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: suspicious ? p.danger : p.ok,
                          ),
                        ),
                        if (suspicious) ...[
                          const SizedBox(width: 6),
                          Icon(Icons.error, size: 16, color: p.danger),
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

        Card(
          child: ExpansionTile(
            leading: Icon(Icons.calculate_outlined, color: p.warning),
            title: const Text(
              'Калькулятор торга (отметьте дефекты при осмотре)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            subtitle: Text(
              extraSum == 0
                  ? 'Добавьте замечания по кузову/резине — они попадут в PDF-отчёт'
                  : 'Добавлено к торгу: +${PrePurchaseReport.formatNum(extraSum)} ₽ (${_selectedExtras.length} п.)',
              style: TextStyle(fontSize: 12.5, color: p.textMuted),
            ),
            children: PrePurchaseReport.standardExtras.map((extra) {
              final checked = _selectedExtraIds.contains(extra.id);
              return CheckboxListTile(
                value: checked,
                onChanged: (val) {
                  setState(() {
                    if (val == true) {
                      _selectedExtraIds.add(extra.id);
                    } else {
                      _selectedExtraIds.remove(extra.id);
                    }
                  });
                },
                title: Text(extra.title, style: const TextStyle(fontSize: 13.5)),
                secondary: Text(
                  '+${PrePurchaseReport.formatNum(extra.costRub)} ₽',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    color: p.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 16),

        const Text(
          'Детальный чек-лист VAG',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...rep.checks.map((c) {
          final (color, icon) = switch (c.status) {
            CheckStatus.ok => (p.ok, Icons.check_circle_outline),
            CheckStatus.warning => (p.warning, Icons.warning_amber_rounded),
            CheckStatus.critical => (p.danger, Icons.cancel_outlined),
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
                    style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ],
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  c.details,
                  style: TextStyle(fontSize: 13, color: p.textMuted),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}
