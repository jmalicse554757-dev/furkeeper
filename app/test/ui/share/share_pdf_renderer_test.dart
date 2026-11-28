import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/ui/share/share_pdf_renderer.dart';
import 'package:furkeeper/utils/share_pdf_content.dart';

void main() {
  test('basic layout survives emoji and ñ typed by the owner', () async {
    const SharePdfContent c = SharePdfContent(
      title: "Niño 🐶's health records",
      petName: 'Niño 🐶',
      generatedOn: 'Made with FurKeeper on Nov 28, 2026',
      ownerLine: 'Owner: Ana Peña',
      petFacts: [(label: 'Breed', value: 'Aspin ❤️')],
      sections: [
        SharePdfSection(
          title: 'Vaccines',
          rows: [
            SharePdfRow(
              title: 'Anti-rabies',
              given: 'Given Mar 1, 2026',
              details: [(label: 'Notes', value: 'こんにちは')],
            ),
          ],
        ),
      ],
      footer: sharePdfFooter,
    );
    final List<int> bytes = await const BasicSharePdfRenderer().render(c);
    expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
  });
}
