import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:furkeeper/ui/share/share_pdf_renderer.dart';
import 'package:furkeeper/utils/share_pdf_content.dart';

/// The designed Share with vet PDF (screen 24, BR-25/26): A4, brand
/// colours, Plus Jakarta Sans embedded, one page or more. It only places the
/// strings [SharePdfContent] already holds; it never reads data or decides
/// what goes in. Emoji and non-Latin text have no glyph in the font and are
/// left out, which is why the app says "Emoji aren't printed in the PDF."
class SharePdfLayoutRenderer implements SharePdfRenderer {
  const SharePdfLayoutRenderer();

  static const String regularAsset =
      'assets/fonts/plus_jakarta_sans/PlusJakartaSans-Regular.ttf';
  static const String boldAsset =
      'assets/fonts/plus_jakarta_sans/PlusJakartaSans-Bold.ttf';

  static const PdfColor teal = PdfColor.fromInt(0xFF0D9488);
  static const PdfColor teal700 = PdfColor.fromInt(0xFF0F766E);
  static const PdfColor ink = PdfColor.fromInt(0xFF111827);
  static const PdfColor gray = PdfColor.fromInt(0xFF4B5563);
  static const PdfColor divider = PdfColor.fromInt(0xFFE5E7EB);
  static const PdfColor veryLightTeal = PdfColor.fromInt(0xFFF0FDFA);

  static Future<(pw.Font, pw.Font)>? _fonts;

  static Future<(pw.Font, pw.Font)> _loadFonts() {
    return _fonts ??= () async {
      final ByteData regular = await rootBundle.load(regularAsset);
      final ByteData bold = await rootBundle.load(boldAsset);
      return (pw.Font.ttf(regular), pw.Font.ttf(bold));
    }();
  }

  @override
  Future<Uint8List> render(SharePdfContent c) async {
    final (pw.Font regular, pw.Font bold) = await _loadFonts();
    final pw.Document doc = pw.Document(
      title: c.title,
      author: 'FurKeeper',
      creator: 'FurKeeper',
      producer: 'FurKeeper',
    );

    pw.Widget fact(SharePdfFact f) => pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: pw.BoxDecoration(
        color: veryLightTeal,
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            f.label.toUpperCase(),
            style: pw.TextStyle(
              fontSize: 6.5,
              color: gray,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 0.6,
            ),
          ),
          pw.SizedBox(height: 1),
          pw.Text(f.value, style: pw.TextStyle(fontSize: 9.5, color: ink)),
        ],
      ),
    );

    pw.Widget row(SharePdfRow r) => pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 7),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: divider, width: 0.6)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Text(
                  r.title,
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: ink,
                  ),
                ),
              ),
              pw.SizedBox(width: 10),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    r.given,
                    style: pw.TextStyle(fontSize: 9, color: gray),
                  ),
                  if (r.nextDue != null)
                    pw.Text(
                      r.nextDue!,
                      style: pw.TextStyle(
                        fontSize: 9,
                        color: teal700,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (r.details.isNotEmpty) ...[
            pw.SizedBox(height: 3),
            pw.Wrap(
              spacing: 14,
              runSpacing: 2,
              children: [
                for (final SharePdfFact d in r.details)
                  pw.Text(
                    '${d.label}: ${d.value}',
                    style: pw.TextStyle(fontSize: 8.5, color: gray),
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 34),
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        footer: (pw.Context ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(height: 0.8, color: divider),
            pw.SizedBox(height: 6),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Text(
                    c.footer,
                    style: pw.TextStyle(fontSize: 7.5, color: gray),
                  ),
                ),
                pw.SizedBox(width: 12),
                pw.Text(
                  'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                  style: pw.TextStyle(fontSize: 7.5, color: gray),
                ),
              ],
            ),
          ],
        ),
        build: (pw.Context ctx) => [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'FurKeeper',
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                  color: teal,
                ),
              ),
              pw.Spacer(),
              pw.Text(
                c.generatedOn,
                style: pw.TextStyle(fontSize: 8.5, color: gray),
              ),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            c.title,
            style: pw.TextStyle(
              fontSize: 22,
              fontWeight: pw.FontWeight.bold,
              color: ink,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            c.ownerLine,
            style: pw.TextStyle(fontSize: 9.5, color: gray),
          ),
          if (c.petFacts.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Wrap(spacing: 6, runSpacing: 6, children: [
              for (final SharePdfFact f in c.petFacts) fact(f),
            ]),
          ],
          for (final SharePdfSection s in c.sections) ...[
            pw.SizedBox(height: 18),
            pw.Text(
              s.title.toUpperCase(),
              style: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: teal700,
                letterSpacing: 1,
              ),
            ),
            pw.SizedBox(height: 2),
            for (final SharePdfRow r in s.rows) row(r),
          ],
        ],
      ),
    );
    return doc.save();
  }
}
