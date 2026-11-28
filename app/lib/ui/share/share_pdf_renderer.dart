import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:furkeeper/utils/share_pdf_content.dart';

/// Turns ready-made [SharePdfContent] into PDF bytes, on the phone (BR-26).
/// The layout only places the given strings: it never reads data or decides
/// what goes in (that's buildSharePdfContent). Codex C11 replaces
/// [BasicSharePdfRenderer] with the designed layout.
abstract interface class SharePdfRenderer {
  Future<Uint8List> render(SharePdfContent content);
}

/// A plain A4 layout: title, owner line, pet facts, one table per section,
/// footer on every page. Built-in Helvetica (Latin text; Phase 1 is English).
class BasicSharePdfRenderer implements SharePdfRenderer {
  const BasicSharePdfRenderer();

  @override
  Future<Uint8List> render(SharePdfContent c) {
    final pw.Document doc = pw.Document(
      title: c.title,
      creator: 'FurKeeper',
      producer: 'FurKeeper',
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (pw.Context ctx) => pw.Text(
          '${c.footer}   Page ${ctx.pageNumber} of ${ctx.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
        ),
        build: (pw.Context ctx) => [
          pw.Text(
            c.title,
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Text(c.generatedOn, style: const pw.TextStyle(fontSize: 9)),
          pw.Text(c.ownerLine, style: const pw.TextStyle(fontSize: 10)),
          if (c.petFacts.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            for (final SharePdfFact f in c.petFacts)
              pw.Text('${f.label}: ${f.value}'),
          ],
          for (final SharePdfSection s in c.sections) ...[
            pw.SizedBox(height: 16),
            pw.Text(
              s.title,
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            for (final SharePdfRow r in s.rows)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 6),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      r.title,
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                    ),
                    pw.Text(
                      [r.given, ?r.nextDue].join('  ·  '),
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                    for (final SharePdfFact d in r.details)
                      pw.Text(
                        '${d.label}: ${d.value}',
                        style: const pw.TextStyle(fontSize: 9),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
    return doc.save();
  }
}
