import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:lending_app/core/pdf/pdf_branding.dart';
import 'package:lending_app/features/collections/data/receipt_pdf.dart';
import 'package:lending_app/features/reports/data/report_pdf.dart';
import 'package:lending_app/shared/models/payment.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('generate verification PDFs with branding', () async {
    final regular = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
    final bold = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');

    // load the test logo if present
    Uint8List? logo;
    final logoFile = File('test_logo.png');
    if (logoFile.existsSync()) {
      logo = logoFile.readAsBytesSync();
    }

    final branding = PdfBranding(
      organizationName: 'Sample Lending Corp.',
      baseFont: pw.Font.ttf(regular),
      boldFont: pw.Font.ttf(bold),
      logoBytes: logo,
    );

    final payment = Payment(
      id: 12,
      loanId: 5,
      loanNo: 'LN-2026-000005',
      borrowerName: 'Maria Santos',
      receiptNo: 'RCPT-2026-000012',
      amount: 2600.50,
      penaltyPaid: 100.0,
      interestPaid: 400.50,
      principalPaid: 2000.0,
      excessAmount: 100,
      remainingBalance: 12345.67,
      method: 'cash',
      collectedBy: 'Juan Collector',
      paidAt: DateTime(2026, 12, 17, 14, 30),
    );

    final receiptBytes = await buildReceiptPdf(payment, branding: branding);
    File('${Directory.systemTemp.path}/verify_receipt.pdf')
        .writeAsBytesSync(receiptBytes);

    final reportBytes = await buildReportPdf(
      branding: branding,
      title: 'Collection report',
      dateRangeLabel: 'From Nov 1, 2026 to Dec 17, 2026',
      summary: [
        {'label': 'total_collected', 'value': 52282.0},
        {'label': 'payments_count', 'value': 11},
      ],
      rows: [
        {
          'receipt_no': 'RCPT-2026-000019',
          'date': 'Dec 13, 2026',
          'borrower': 'Nena Garcia',
          'amount': 5200.0,
          'method': 'cash',
        },
        {
          'receipt_no': 'RCPT-2026-000015',
          'date': 'Dec 11, 2026',
          'borrower': 'Carmen Reyes',
          'amount': 3150.75,
          'method': 'bank_transfer',
        },
      ],
      formatValue: (label, value) {
        if (value == null) return '—';
        if (value is num) {
          return label.contains('amount') || label.contains('total')
              ? '₱${value.toStringAsFixed(2)}'
              : value.toString();
        }
        return value.toString();
      },
    );
    File('${Directory.systemTemp.path}/verify_report.pdf')
        .writeAsBytesSync(reportBytes);

    expect(receiptBytes.length, greaterThan(1000));
    expect(reportBytes.length, greaterThan(1000));
  });
}
