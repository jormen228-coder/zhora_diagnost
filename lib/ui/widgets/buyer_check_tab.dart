import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../models/vehicle_snapshot.dart';
import '../../services/pdf_report_generator.dart';
import '../../services/pre_purchase_inspector.dart';
import '../app_theme.dart';
import 'apple_components.dart';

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

  @override
  void didUpdateWidget(covariant BuyerCheckTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshot?.vin != widget.snapshot?.vin) {
      _selectedExtraIds.clear();
    }
  }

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
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PDF-отчёт сформирован')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка PDF: $e')),
      );
    } finally {
      if (mounted) setState(() => _generatingPdf = false);
    }
  }

  void _showTextReportPreview(String text) {
    final p = AppPalette.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.68,
        maxChildSize: 0.92,
        builder: (_, controller) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Текстовый отчёт',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        await Clipboard.setData(ClipboardData(text: text));
                      } catch (_) {}
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Отчёт скопирован')),
                      );
                    },
                    icon: const Icon(Icons.copy_outlined, size: 16),
                    label: const Text('Копировать'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                controller: controller,
                padding: const EdgeInsets.all(16),
                child: SelectableText(
                  text,
                  style: TextStyle(fontSize: 13, height: 1.45, color: p.textPrimary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCheckDetails(BuyerCheckItem item) {
    final p = AppPalette.of(context);
    final color = switch (item.status) {
      CheckStatus.ok => p.ok,
      CheckStatus.warning => p.warning,
      CheckStatus.critical => p.danger,
    };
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
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: AppleStatusPill(label: item.valueText, color: color)),
                const SizedBox(width: 8),
                IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.of(ctx).pop()),
              ],
            ),
            const SizedBox(height: 6),
            Text(item.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(item.details, style: TextStyle(fontSize: 14, height: 1.45, color: p.textMuted)),
            if (item.estimatedCostRub > 0) ...[
              const SizedBox(height: 12),
              Text(
                'Вложения: ~${PrePurchaseReport.formatNum(item.estimatedCostRub)} ₽',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final snap = widget.snapshot;
    final rep = widget.report;
    if (snap == null || rep == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final (verdictColor, shortVerdict) = switch (rep.verdict) {
      BuyerVerdictLevel.green => (p.ok, 'Можно брать'),
      BuyerVerdictLevel.yellow => (p.warning, 'С торгом'),
      BuyerVerdictLevel.red => (p.danger, 'Высокий риск'),
    };

    final extraSum = _selectedExtras.fold<int>(0, (sum, e) => sum + e.costRub);
    final grandTotal = rep.estimatedInvestmentRub + extraSum;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        // --- Лаконичная карточка вердикта ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AppleStatusPill(label: shortVerdict, color: verdictColor),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        grandTotal == 0
                            ? '0 ₽'
                            : '~${PrePurchaseReport.formatNum(grandTotal)} ₽',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  rep.headline,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3),
                ),
                const SizedBox(height: 6),
                Text(
                  rep.recommendation,
                  style: TextStyle(fontSize: 13.5, height: 1.4, color: p.textMuted),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _generatingPdf ? null : () => _downloadPdf(snap, rep),
                        icon: _generatingPdf
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.picture_as_pdf_outlined, size: 18),
                        label: const Text('PDF'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final text = rep.buildShareableText(
                            snap,
                            selectedExtras: _selectedExtras,
                          );
                          try {
                            await Clipboard.setData(ClipboardData(text: text));
                          } catch (_) {}
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text('Отчёт скопирован'),
                              action: SnackBarAction(
                                label: 'Открыть',
                                onPressed: () => _showTextReportPreview(text),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.ios_share, size: 18),
                        label: const Text('Текст'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // --- Сверка пробега ---
        AppleSectionHeader(
          title: 'Пробег по блокам',
          trailing: rep.mileageTable.isEmpty
              ? AppleStatusPill(label: 'Нет данных', color: p.textFaint)
              : rep.mileageDiscrepancyKm > 2000
                  ? AppleStatusPill(
                      label: '−${PrePurchaseReport.formatNum(rep.mileageDiscrepancyKm)} км',
                      color: p.danger,
                    )
                  : AppleStatusPill(label: 'Совпадает', color: p.ok),
        ),
        AppleGroupedCard(
          children: rep.mileageTable.isEmpty
              ? [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Блоки не вернули пробег по UDS DID 22 03 (на некоторых авто VAG пробег читается только из приборной панели).',
                      style: TextStyle(fontSize: 13, color: p.textMuted),
                    ),
                  ),
                ]
              : rep.mileageTable.entries.map((entry) {
                  final maxKm = rep.mileageTable.values.reduce((a, b) => a > b ? a : b);
                  final suspicious = (maxKm - entry.value) > 2000;
                  return AppleKeyValueRow(
                    label: entry.key,
                    value: '${PrePurchaseReport.formatNum(entry.value)} км',
                    monospaceValue: true,
                    valueColor: suspicious ? p.danger : p.textPrimary,
                  );
                }).toList(),
        ),

        // --- Ключевые проверки (заголовок на всю ширину + статус снизу — без сплющивания!) ---
        const AppleSectionHeader(title: 'Проверки'),
        AppleGroupedCard(
          children: rep.checks.map((c) {
            final color = switch (c.status) {
              CheckStatus.ok => p.ok,
              CheckStatus.warning => p.warning,
              CheckStatus.critical => p.danger,
            };
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              title: Text(
                c.title,
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  c.valueText,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color),
                ),
              ),
              trailing: Icon(Icons.chevron_right, size: 18, color: p.textFaint),
              onTap: () => _showCheckDetails(c),
            );
          }).toList(),
        ),

        // --- Калькулятор торга ---
        AppleSectionHeader(
          title: 'Калькулятор торга',
          trailing: extraSum > 0
              ? AppleStatusPill(label: '+${PrePurchaseReport.formatNum(extraSum)} ₽', color: p.warning)
              : null,
        ),
        Card(
          child: ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            title: const Text('Добавить дефекты осмотра', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
            subtitle: Text(
              extraSum == 0 ? 'Резина, тормоза, кузов, ТО' : 'Выбрано пунктов: ${_selectedExtras.length}',
              style: TextStyle(fontSize: 12.5, color: p.textMuted),
            ),
            children: PrePurchaseReport.standardExtras.map((extra) {
              final checked = _selectedExtraIds.contains(extra.id);
              return CheckboxListTile(
                dense: true,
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
                  style: TextStyle(fontFamily: 'monospace', fontSize: 12.5, color: p.textMuted),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}
