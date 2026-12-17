import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:lending_app/features/settings/data/settings_repository.dart';

/// Shared branding for all generated PDFs — organization name, logo
/// image, and the embedded Roboto typeface. The pdf package's built-in
/// Helvetica has no peso-sign glyph (U+20B1), so every document must
/// use these embedded fonts or amounts render as blank boxes.
class PdfBranding {
  PdfBranding({
    required this.organizationName,
    required this.baseFont,
    required this.boldFont,
    this.logoBytes,
  });

  final String organizationName;
  final pw.Font baseFont;
  final pw.Font boldFont;
  final Uint8List? logoBytes;

  pw.MemoryImage? get logoImage =>
      logoBytes == null ? null : pw.MemoryImage(logoBytes!);

  /// Default text theme for a document — Roboto regular/bold.
  pw.ThemeData get theme => pw.ThemeData.withFont(
        base: baseFont,
        bold: boldFont,
      );

  pw.TextStyle style({
    double fontSize = 10,
    bool bold = false,
    PdfColor color = PdfColors.black,
    double? letterSpacing,
  }) {
    return pw.TextStyle(
      font: bold ? boldFont : baseFont,
      fontSize: fontSize,
      color: color,
      letterSpacing: letterSpacing,
    );
  }

  /// Loads fonts from the bundled assets and fetches the org profile
  /// (name + logo) through the API. Falls back gracefully when the
  /// org lookup fails — PDFs must still generate offline-ish.
  static Future<PdfBranding> load(SettingsRepository repo) async {
    final regular = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
    final bold = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');

    String orgName = '';
    Uint8List? logo;
    try {
      final org = await repo.organization();
      orgName = org.name;
      if (org.logoUrl != null) {
        logo = Uint8List.fromList(await repo.logoBytes() ?? const []);
        if (logo.isEmpty) logo = null;
      }
    } catch (_) {
      // Offline or permissionless — generate with neutral header.
    }

    return PdfBranding(
      organizationName: orgName,
      baseFont: pw.Font.ttf(regular),
      boldFont: pw.Font.ttf(bold),
      logoBytes: logo,
    );
  }

  /// Centered letterhead: logo (when present) above the organization
  /// name, used on receipts and small-format documents.
  pw.Widget letterhead({double logoHeight = 44}) {
    final image = logoImage;
    return pw.Column(
      children: [
        if (image != null) ...[
          pw.Image(image, height: logoHeight),
          pw.SizedBox(height: 6),
        ],
        pw.Text(
          organizationName.isEmpty ? 'Lending Office' : organizationName,
          textAlign: pw.TextAlign.center,
          style: style(fontSize: 15, bold: true),
        ),
      ],
    );
  }

  /// Left-aligned report header row: logo + org name + report title,
  /// with the generation timestamp on the right.
  pw.Widget reportHeader({
    required String title,
    String? subtitle,
  }) {
    final image = logoImage;
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        if (image != null) ...[
          pw.Image(image, height: 34),
          pw.SizedBox(width: 10),
        ],
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                organizationName.isEmpty ? 'Lending Office' : organizationName,
                style: style(fontSize: 12, bold: true),
              ),
              pw.Text(
                title,
                style: style(fontSize: 10, color: PdfColors.grey800),
              ),
              if (subtitle != null)
                pw.Text(
                  subtitle,
                  style: style(fontSize: 8, color: PdfColors.grey700),
                ),
            ],
          ),
        ),
        pw.Text(
          'Generated ${_timestamp()}',
          style: style(fontSize: 7, color: PdfColors.grey600),
        ),
      ],
    );
  }

  static String _timestamp() {
    final now = DateTime.now();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final hour = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final ampm = now.hour < 12 ? 'AM' : 'PM';
    final minute = now.minute.toString().padLeft(2, '0');
    return '${months[now.month - 1]} ${now.day}, ${now.year} $hour:$minute $ampm';
  }
}
