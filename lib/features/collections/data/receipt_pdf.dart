import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:lending_app/core/pdf/pdf_branding.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/shared/models/payment.dart';

/// Builds a professional official-receipt PDF for a posted payment.
/// Layout: organization header, receipt meta, amount box, allocation
/// table, and a signature block — sized for half-letter thermal-style
/// printing as well as full-page output.
Future<Uint8List> buildReceiptPdf(
  Payment payment, {
  required PdfBranding branding,
}) async {
  final doc = pw.Document();

  final peso = Formatters.peso;
  final divider = pw.Divider(color: PdfColors.grey400, thickness: 0.5);

  pw.Widget row(String label, String value, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 110,
            child: pw.Text(
              label,
              style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
          ),
          pw.Expanded(
            child: pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight:
                    bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget allocationRow(String label, double amount, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 10,
              color: bold ? PdfColors.black : PdfColors.grey800,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
          pw.Text(
            peso(amount),
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  final reversed = payment.isReversed;

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(32),
      theme: branding.theme,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          // ── Header ─────────────────────────────────────────────
          branding.letterhead(),
          pw.SizedBox(height: 2),
          pw.Text(
            'OFFICIAL RECEIPT',
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              fontSize: 11,
              letterSpacing: 2,
              color: PdfColors.grey800,
            ),
          ),
          pw.SizedBox(height: 14),
          divider,
          pw.SizedBox(height: 10),

          // ── Meta ───────────────────────────────────────────────
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                payment.receiptNo.isEmpty
                    ? 'Receipt #${payment.id}'
                    : payment.receiptNo,
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                Formatters.dateTime(payment.paidAt),
                style: const pw.TextStyle(fontSize: 9),
              ),
            ],
          ),
          pw.SizedBox(height: 12),

          // ── Amount box ─────────────────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 14),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey500, width: 0.8),
              borderRadius: pw.BorderRadius.circular(6),
              color: reversed ? PdfColors.red50 : PdfColors.grey100,
            ),
            child: pw.Column(
              children: [
                pw.Text(
                  reversed ? 'AMOUNT REVERSED' : 'AMOUNT RECEIVED',
                  style: pw.TextStyle(
                    fontSize: 8,
                    letterSpacing: 1.5,
                    color: reversed ? PdfColors.red800 : PdfColors.grey700,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  peso(payment.amount),
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                    color: reversed ? PdfColors.red800 : PdfColors.black,
                    decoration:
                        reversed ? pw.TextDecoration.lineThrough : null,
                  ),
                ),
                if (reversed) ...[
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'REVERSED',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.red800,
                      letterSpacing: 1.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // ── Parties ────────────────────────────────────────────
          row(
            'Received from',
            payment.borrowerName.isEmpty ? '\u2014' : payment.borrowerName,
            bold: true,
          ),
          row(
            'Loan no.',
            payment.loanNo.isEmpty ? '#${payment.loanId}' : payment.loanNo,
          ),
          row('Payment method', Formatters.titleCase(payment.method)),
          row(
            'Collected by',
            payment.collectedBy.isEmpty ? '\u2014' : payment.collectedBy,
          ),
          if (payment.notes != null && payment.notes!.isNotEmpty)
            row('Notes', payment.notes!),
          pw.SizedBox(height: 8),
          divider,
          pw.SizedBox(height: 8),

          // ── Allocation ─────────────────────────────────────────
          pw.Text(
            'APPLIED TO',
            style: pw.TextStyle(
              fontSize: 8,
              letterSpacing: 1.5,
              color: PdfColors.grey700,
            ),
          ),
          pw.SizedBox(height: 4),
          allocationRow('Penalty charges', payment.penaltyPaid),
          allocationRow('Interest', payment.interestPaid),
          allocationRow('Principal', payment.principalPaid),
          allocationRow('Excess / overpayment', payment.excessAmount),
          pw.SizedBox(height: 2),
          divider,
          allocationRow('Total received', payment.amount, bold: true),
          pw.SizedBox(height: 4),
          row(
            'Remaining balance',
            payment.remainingBalance == null
                ? 'Not recorded for this payment'
                : peso(payment.remainingBalance!),
            bold: true,
          ),

          pw.Spacer(),

          // ── Signature block ────────────────────────────────────
          pw.SizedBox(height: 24),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                children: [
                  pw.Container(
                    width: 140,
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(
                        top: pw.BorderSide(color: PdfColors.grey600),
                      ),
                    ),
                    padding: const pw.EdgeInsets.only(top: 4),
                    child: pw.Text(
                      'Received by (signature over printed name)',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: 7,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ),
                ],
              ),
              pw.Column(
                children: [
                  pw.Container(
                    width: 110,
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(
                        top: pw.BorderSide(color: PdfColors.grey600),
                      ),
                    ),
                    padding: const pw.EdgeInsets.only(top: 4),
                    child: pw.Text(
                      'Date',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: 7,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'This is a system-generated receipt.',
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 7, color: PdfColors.grey600),
          ),
        ],
      ),
    ),
  );

  return doc.save();
}
