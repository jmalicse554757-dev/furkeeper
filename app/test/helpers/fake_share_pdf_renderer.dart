import 'dart:convert';
import 'dart:typed_data';

import 'package:furkeeper/ui/share/share_pdf_renderer.dart';
import 'package:furkeeper/utils/share_pdf_content.dart';

/// Renders the content as plain text bytes so tests can check what went
/// in without parsing a PDF.
class FakeSharePdfRenderer implements SharePdfRenderer {
  final List<SharePdfContent> rendered = [];

  /// Makes the next render throw.
  bool failNext = false;

  @override
  Future<Uint8List> render(SharePdfContent c) async {
    if (failNext) {
      failNext = false;
      throw StateError('render failed');
    }
    rendered.add(c);
    return Uint8List.fromList(
      utf8.encode(
        [
          c.title,
          c.ownerLine,
          for (final f in c.petFacts) '${f.label}: ${f.value}',
          for (final s in c.sections) ...[
            s.title,
            for (final r in s.rows) r.title,
          ],
        ].join('\n'),
      ),
    );
  }
}
