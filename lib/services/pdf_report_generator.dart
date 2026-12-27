import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/vehicle_snapshot.dart';
import 'pre_purchase_inspector.dart';

/// Генератор полноценного PDF-отчёта «Автоподборщик VAG» с поддержкой кириллицы (Roboto TTF).
class PdfReportGenerator {
  Future<Uint8List> buildBuyerReportPdf({
    required VehicleSnapshot snapshot,
    required PrePurchaseReport report,
    List<BargainExtraItem> selectedExtras = const [],
  }) async {
    final regularData = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
    final regularFont = pw.Font.ttf(regularData);
    final boldFont = pw.Font.ttf(boldData);

    final doc = pw.Document(
      title: 'Отчёт Жора Диагност — ${snapshot.vin}',
      author: 'Жора Диагност (VAG UDS)',
      theme: pw.ThemeData.withFont(
        base: regularFont,
        bold: boldFont,
      ),
    );

    final verdictPdfColor = switch (report.verdict) {
      BuyerVerdictLevel.green => PdfColor.fromHex('#16A34A'),
      BuyerVerdictLevel.yellow => PdfColor.fromHex('#D97706'),
      BuyerVerdictLevel.red => PdfColor.fromHex('#DC2626'),
    };

    final extraSum = selectedExtras.fold<int>(0, (s, e) => s + e.costRub);
    final grandTotal = report.estimatedInvestmentRub + extraSum;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          // --- Шапка документа ---
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#0F172A'),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'ЖОРА ДИАГНОСТ — ОТЧЁТ АВТОПОДБОРЩИКА VAG',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      snapshot.vehicleLabel,
                      style: pw.TextStyle(color: PdfColor.fromHex('#94A3B8'), fontSize: 10),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'VIN: ${snapshot.vin}',
                      style: pw.TextStyle(
                        color: PdfColor.fromHex('#38BDF8'),
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      snapshot.timestamp.toLocal().toString().substring(0, 16),
                      style: pw.TextStyle(color: PdfColor.fromHex('#94A3B8'), fontSize: 9),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),

          // --- Блок вердикта ---
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: verdictPdfColor, width: 1.5),
              borderRadius: pw.BorderRadius.circular(8),
              color: PdfColor.fromHex('#F8FAFC'),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'ВЕРДИКТ: ${report.headline.toUpperCase()}',
                  style: pw.TextStyle(
                    color: verdictPdfColor,
                    fontSize: 13,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Text(report.recommendation, style: const pw.TextStyle(fontSize: 10)),
                pw.SizedBox(height: 8),
                pw.Text(
                  'Итого обоснованный торг / ближайшие вложения: ~${PrePurchaseReport.formatNum(grandTotal)} руб.',
                  style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // --- Таблица сверки пробега ---
          pw.Text(
            '1. Сверка пробега по электронным блокам',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
            cellStyle: const pw.TextStyle(fontSize: 10),
            headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#E2E8F0')),
            headers: ['Электронный блок VAG', 'Считанный пробег'],
            data: report.mileageTable.entries
                .map((e) => [e.key, '${PrePurchaseReport.formatNum(e.value)} км'])
                .toList(),
          ),
          if (report.mileageDiscrepancyKm > 2000) ...[
            pw.SizedBox(height: 4),
            pw.Text(
              'ВНИМАНИЕ: расхождение пробегов составляет ${PrePurchaseReport.formatNum(report.mileageDiscrepancyKm)} км — вероятна скрутка одометра!',
              style: pw.TextStyle(
                color: PdfColor.fromHex('#DC2626'),
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ],
          pw.SizedBox(height: 16),

          // --- Детальные проверки ---
          pw.Text(
            '2. Результаты проверок VAG',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#E2E8F0')),
            columnWidths: {
              0: const pw.FlexColumnWidth(2.2),
              1: const pw.FlexColumnWidth(1.5),
              2: const pw.FlexColumnWidth(3.3),
            },
            headers: ['Параметр', 'Значение', 'Комментарий'],
            data: report.checks
                .map((c) => [c.title, c.valueText, c.details])
                .toList(),
          ),
          pw.SizedBox(height: 16),

          // --- Считанные ошибки ---
          pw.Text(
            '3. Ошибки ЭБУ (${snapshot.allDtcs.length} шт.)',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          if (snapshot.allDtcs.isEmpty)
            pw.Text('Ошибок в памяти блоков не обнаружено.', style: const pw.TextStyle(fontSize: 10))
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#E2E8F0')),
              columnWidths: {
                0: const pw.FlexColumnWidth(1.4),
                1: const pw.FlexColumnWidth(1.0),
                2: const pw.FlexColumnWidth(3.6),
                3: const pw.FlexColumnWidth(1.4),
              },
              headers: ['Блок', 'Код', 'Расшифровка', 'Ремонт'],
              data: snapshot.allDtcs
                  .map((d) => [
                        '${d.ecuAddress} ${d.ecuName}',
                        d.code,
                        d.title,
                        d.estimatedRepairRub ?? '—',
                      ])
                  .toList(),
            ),

          if (selectedExtras.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text(
              '4. Калькулятор торга (визуальный осмотр)',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5),
              cellStyle: const pw.TextStyle(fontSize: 9.5),
              headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#E2E8F0')),
              headers: ['Выявленный дефект / расходник', 'Оценка торга'],
              data: selectedExtras
                  .map((e) => [e.title, '${PrePurchaseReport.formatNum(e.costRub)} руб.'])
                  .toList(),
            ),
          ],

          pw.SizedBox(height: 18),
          pw.Divider(color: PdfColor.fromHex('#CBD5E1')),
          pw.Text(
            'Сформировано автоматически в приложении «Жора Диагност» (протокол VAG UDS). '
            'Адаптер: ${snapshot.adapterName}.',
            style: pw.TextStyle(color: PdfColor.fromHex('#64748B'), fontSize: 8.5),
          ),
        ],
      ),
    );

    return doc.save();
  }
}
