import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:lending_app/core/pdf/pdf_branding.dart';
import 'package:lending_app/core/utils/formatters.dart';

/// Builds a branded, print-ready PDF for a report run: letterhead with
/// logo, summary metrics block, and a zebra-striped data table sized
/// for A4 landscape. All rows are passed in — the caller fetches every
/// page before invoking this.
Future<Uint8List> buildReportPdf({
  required PdfBranding branding,
  required String title,
  required String? dateRangeLabel,
  required List<Map<String, dynamic>> summary,
  required List<Map<String, dynamic>> rows,
  required String Function(String label, dynamic value) formatValue,
}) async {
  final doc = pw.Document();

  final columns = rows.isEmpty ? <String>[] : rows.first.keys.toList();

  bool isNumericColumn(String key) =>
      rows.any((r) => r[key] is num) &&
      rows.every((r) => r[key] == null || r[key] is num || r[key] is! String);

  pw.Widget summaryBlock() {
    if (summary.isEmpty) return pw.SizedBox();
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 14),
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
      ),
      child: pw.Wrap(
        spacing: 28,
        runSpacing: 8,
        children: [
          for (final entry in summary)
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  Formatters.titleCase(entry['label']?.toString() ?? ''),
                  style: branding.style(
                    fontSize: 7,
                    color: PdfColors.grey700,
                    letterSpacing: 0.4,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  formatValue(
                    entry['label']?.toString() ?? '',
                    entry['value'],
                  ),
                  style: branding.style(fontSize: 11, bold: true),
                ),
              ],
            ),
        ],
      ),
    );
  }

  pw.Widget tableCell(
    String text, {
    bool header = false,
    bool numeric = false,
    bool shaded = false,
  }) {
    return pw.Container(
      color: shaded ? PdfColors.grey200 : null,
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: pw.Text(
        text,
        textAlign: numeric ? pw.TextAlign.right : pw.TextAlign.left,
        style: branding.style(
          fontSize: header ? 7.5 : 8,
          bold: header,
          color: header ? PdfColors.grey900 : PdfColors.black,
        ),
      ),
    );
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(28),
      theme: branding.theme,
      header: (context) => pw.Column(
        children: [
          branding.reportHeader(title: title, subtitle: dateRangeLabel),
          pw.SizedBox(height: 6),
          pw.Divider(color: PdfColors.grey400, thickness: 0.6),
          pw.SizedBox(height: 8),
        ],
      ),
      footer: (context) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            title,
            style: branding.style(fontSize: 7, color: PdfColors.grey600),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: branding.style(fontSize: 7, color: PdfColors.grey600),
          ),
        ],
      ),
      build: (context) => [
        summaryBlock(),
        if (rows.isEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.all(24),
            child: pw.Center(
              child: pw.Text(
                'No rows for this report run.',
                style: branding.style(fontSize: 10, color: PdfColors.grey700),
              ),
            ),
          )
        else
          pw.Table(
            border: pw.TableBorder.all(
              color: PdfColors.grey400,
              width: 0.4,
            ),
            columnWidths: {
              for (var i = 0; i < columns.length; i++)
                i: const pw.FlexColumnWidth(),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey300),
                children: [
                  for (final key in columns)
                    tableCell(
                      Formatters.titleCase(key),
                      header: true,
                      numeric: isNumericColumn(key),
                    ),
                ],
              ),
              for (var r = 0; r < rows.length; r++)
                pw.TableRow(
                  decoration: r.isOdd
                      ? const pw.BoxDecoration(color: PdfColors.grey100)
                      : null,
                  children: [
                    for (final key in columns)
                      tableCell(
                        formatValue(key, rows[r][key]),
                        numeric: isNumericColumn(key),
                      ),
                  ],
                ),
            ],
          ),
      ],
    ),
  );

  return doc.save();
}
