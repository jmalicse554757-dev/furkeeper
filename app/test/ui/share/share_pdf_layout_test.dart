import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/ui/share/share_pdf_layout.dart';
import 'package:furkeeper/utils/share_pdf_content.dart';

SharePdfContent _content({
  List<SharePdfFact> facts = const [],
  List<SharePdfSection> sections = const [],
}) => SharePdfContent(
  title: "Bantay's health records",
  petName: 'Bantay',
  generatedOn: 'Made with FurKeeper on Nov 28, 2026',
  ownerLine: 'Owner: Joshua Malicse',
  petFacts: facts,
  sections: sections,
  footer: sharePdfFooter,
);

SharePdfSection _section(String title, int rows) => SharePdfSection(
  title: title,
  rows: [
    for (int i = 0; i < rows; i++)
      SharePdfRow(
        title: 'Anti-rabies $i',
        given: 'Given Mar 1, 2026',
        nextDue: 'Next due Mar 1, 2027',
        details: const [
          (label: 'Clinic', value: 'Happy Paws'),
          (label: 'Vet', value: 'Dr. Cruz'),
        ],
      ),
  ],
);

bool _isPdf(Uint8List bytes) =>
    bytes.length > 4 &&
    bytes[0] == 0x25 && // %
    bytes[1] == 0x50 && // P
    bytes[2] == 0x44 && // D
    bytes[3] == 0x46; // F

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const SharePdfLayoutRenderer renderer = SharePdfLayoutRenderer();

  test('renders a PDF with the title, facts and sections', () async {
    final Uint8List bytes = await renderer.render(
      _content(
        facts: const [
          (label: 'Species', value: 'Dog'),
          (label: 'Breed', value: 'Aspin'),
        ],
        sections: [_section('Vaccines', 2), _section('Deworming', 1)],
      ),
    );

    expect(_isPdf(bytes), isTrue);
    expect(bytes.length, greaterThan(2000)); // the font is embedded
  });

  test('a pet with no facts and no records still renders', () async {
    final Uint8List bytes = await renderer.render(_content());
    expect(_isPdf(bytes), isTrue);
  });

  test('long content spans pages without failing', () async {
    final Uint8List bytes = await renderer.render(
      _content(
        facts: const [(label: 'Allergies and conditions', value: 'Chicken')],
        sections: [
          _section('Vaccines', 60),
          _section('Other records', 40),
        ],
      ),
    );
    expect(_isPdf(bytes), isTrue);
  });

  test('emoji and non-Latin text do not crash the renderer', () async {
    final Uint8List bytes = await renderer.render(
      _content(
        facts: const [(label: 'Breed', value: 'Aspin 🐶 ポチ')],
        sections: [
          SharePdfSection(
            title: 'Vaccines',
            rows: [
              SharePdfRow(
                title: 'Anti-rabies 🐶',
                given: 'Given Mar 1, 2026',
                details: const [(label: 'Notes', value: 'ñandú ✓')],
              ),
            ],
          ),
        ],
      ),
    );
    expect(_isPdf(bytes), isTrue);
  });
}
