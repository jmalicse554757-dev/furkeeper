import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/share_pdf_content.dart';

/// Share with vet PDF content rules: BR-25 (owner picks, phone hidden by
/// default), M12 (no guide suggestions), newest first, empty sections out.
void main() {
  final DateTime now = DateTime(2026, 11, 28);
  final Pet pet = Pet(
    id: 'p1',
    name: 'Kaido',
    species: Species.dog,
    breed: 'Aspin',
    sex: Sex.male,
    birthday: DateTime(2023, 3, 14),
    weightKg: 12.5,
    allergies: 'Chicken',
  );

  PetRecord rec(
    String id,
    RecordType type,
    DateTime given, {
    bool suggested = false,
    DateTime? nextDue,
    DateTime? doneAt,
    String petId = 'p1',
    String? notes,
    double? kg,
  }) => PetRecord(
    id: id,
    petId: petId,
    type: type,
    title: 'T $id',
    dateGiven: given,
    nextDue: nextDue,
    doneAt: doneAt,
    suggested: suggested,
    notes: notes,
    weightKg: kg,
  );

  final List<PetRecord> records = [
    rec('v1', RecordType.vaccine, DateTime(2025, 3, 1)),
    rec(
      'v2',
      RecordType.vaccine,
      DateTime(2026, 3, 1),
      nextDue: DateTime(2027, 3, 1),
      notes: 'Mild fever after',
    ),
    rec('s1', RecordType.vaccine, now, suggested: true),
    rec('d1', RecordType.deworming, DateTime(2026, 9, 1)),
    rec('m1', RecordType.medication, DateTime(2026, 10, 1)),
    rec('w1', RecordType.weight, DateTime(2026, 10, 2), kg: 12),
    rec('x1', RecordType.vaccine, DateTime(2026, 1, 1), petId: 'other'),
  ];

  SharePdfContent build({
    SharePdfOptions options = const SharePdfOptions(),
    String? phone = '0917 123 4521',
    List<PetRecord>? list,
  }) => buildSharePdfContent(
    pet: pet,
    records: list ?? records,
    ownerName: 'Ana Cruz',
    ownerPhone: phone,
    options: options,
    now: now,
  );

  test('default: everything but the owner phone (BR-25)', () {
    final SharePdfContent c = build();
    expect(c.ownerLine, 'Owner: Ana Cruz');
    expect(c.title, "Kaido's health records");
    expect(c.generatedOn, 'Made with FurKeeper on Nov 28, 2026');
    expect(c.sections.map((s) => s.title), [
      'Vaccines',
      'Deworming',
      'Other records',
      'Weight',
    ]);
    expect(const SharePdfOptions().includes(SharePdfPart.ownerPhone), isFalse);
  });

  test('the phone only when the owner turns it on, and only if set', () {
    const SharePdfOptions withPhone = SharePdfOptions({});
    expect(
      build(options: withPhone).ownerLine,
      'Owner: Ana Cruz · 0917 123 4521',
    );
    expect(build(options: withPhone, phone: '  ').ownerLine, 'Owner: Ana Cruz');
    expect(build(options: withPhone, phone: null).ownerLine, 'Owner: Ana Cruz');
  });

  test('guide suggestions are never in the PDF (M12, BR-43)', () {
    final SharePdfContent c = build();
    final List<String> titles = [
      for (final s in c.sections) ...s.rows.map((r) => r.title),
    ];
    expect(titles, isNot(contains('T s1')));
    // Only suggestions in a section → the section is left out.
    final SharePdfContent onlySuggested = build(
      list: [rec('s1', RecordType.deworming, now, suggested: true)],
    );
    expect(onlySuggested.sections, isEmpty);
  });

  test("another pet's records never leak in", () {
    final List<String> titles = [
      for (final s in build().sections) ...s.rows.map((r) => r.title),
    ];
    expect(titles, isNot(contains('T x1')));
  });

  test('rows newest first, in words', () {
    final SharePdfSection vaccines = build().sections.first;
    expect(vaccines.rows.map((r) => r.title), ['T v2', 'T v1']);
    final SharePdfRow v2 = vaccines.rows.first;
    expect(v2.given, 'Given Mar 1, 2026');
    expect(v2.nextDue, 'Next due Mar 1, 2027');
    expect(v2.details, contains((label: 'Notes', value: 'Mild fever after')));
    final SharePdfRow w1 = build().sections.last.rows.single;
    expect(w1.given, 'Weighed Oct 2, 2026');
    expect(w1.details, contains((label: 'Weight', value: '12 kg')));
    final SharePdfRow m1 = build().sections[2].rows.single;
    expect(m1.details.first, (label: 'Type', value: 'Medication'));
  });

  test('a done record has no next due (it moved to the new record)', () {
    final SharePdfContent c = build(
      list: [
        rec(
          'v1',
          RecordType.vaccine,
          DateTime(2025, 3, 1),
          nextDue: DateTime(2026, 3, 1),
          doneAt: DateTime(2026, 3, 1),
        ),
      ],
    );
    expect(c.sections.single.rows.single.nextDue, isNull);
  });

  test('pet info facts; off → none', () {
    final List<SharePdfFact> facts = build().petFacts;
    expect(facts, contains((label: 'Species', value: 'Dog')));
    expect(facts, contains((label: 'Breed', value: 'Aspin')));
    expect(facts, contains((label: 'Sex', value: 'Male')));
    expect(facts, contains((label: 'Weight', value: '12.5 kg')));
    expect(
      facts,
      contains((label: 'Allergies and conditions', value: 'Chicken')),
    );
    expect(
      facts.firstWhere((f) => f.label == 'Birthday').value,
      startsWith('Mar 14, 2023'),
    );
    final SharePdfContent off = build(
      options: const SharePdfOptions().withPart(SharePdfPart.petInfo, false),
    );
    expect(off.petFacts, isEmpty);
  });

  test('"Other" species shows the typed kind in the PDF', () {
    final SharePdfContent c = buildSharePdfContent(
      pet: const Pet(
        id: 'p1',
        name: 'Pip',
        species: Species.other,
        otherSpecies: 'Guinea pig',
      ),
      records: const [],
      ownerName: 'Ana Cruz',
      now: now,
    );
    expect(c.petFacts, contains((label: 'Species', value: 'Guinea pig')));
  });

  test('a section turned off is left out; nothing picked → no content', () {
    final SharePdfOptions noVaccines = const SharePdfOptions().withPart(
      SharePdfPart.vaccines,
      false,
    );
    expect(
      build(options: noVaccines).sections.map((s) => s.title),
      isNot(contains('Vaccines')),
    );
    SharePdfOptions none = const SharePdfOptions();
    for (final SharePdfPart p in SharePdfPart.values) {
      if (p != SharePdfPart.ownerPhone) none = none.withPart(p, false);
    }
    expect(none.hasContent, isFalse);
    expect(none.withPart(SharePdfPart.ownerPhone, true).hasContent, isFalse);
    expect(none.withPart(SharePdfPart.weight, true).hasContent, isTrue);
  });

  test('the footer says no copy is kept; file name has no names', () {
    expect(build().footer, sharePdfFooter);
    expect(sharePdfFooter, contains('does not keep a copy'));
    expect(sharePdfFileName(now), 'furkeeper-records-2026-11-28.pdf');
  });
  group("printable text (the PDF font can't print emoji or other scripts)", () {
    Pet named(String name) => Pet(id: 'p1', name: name, species: Species.dog);

    SharePdfContent forName(String name, {List<PetRecord> list = const []}) =>
        buildSharePdfContent(
          pet: named(name),
          records: list,
          ownerName: 'Ana',
          now: now,
        );

    test('pet name: only emoji or another script → "Pet"', () {
      expect(forName('🐶🐶').petName, 'Pet');
      expect(forName('ポチ').petName, 'Pet');
      expect(forName('ポチ').title, "Pet's health records");
    });

    test('pet name: emoji removed, letters kept; ñ unchanged', () {
      expect(forName('Bantay 🐶').petName, 'Bantay');
      expect(forName('ñandu').petName, 'ñandu');
      expect(forName('Mimi 🐱 Jr').petName, 'Mimi Jr');
      expect(forName('Café ❤️').petName, 'Café');
    });

    test('record title: "💉" on a vaccine → "Vaccine"; others by type', () {
      final SharePdfContent c = forName(
        'Kaido',
        list: [
          rec(
            'v1',
            RecordType.vaccine,
            DateTime(2026, 3, 1),
          ).copyWith(title: '💉'),
          rec(
            'd1',
            RecordType.deworming,
            DateTime(2026, 4, 1),
          ).copyWith(title: '💊💊'),
          rec(
            'v2',
            RecordType.vaccine,
            DateTime(2026, 5, 1),
          ).copyWith(title: '5-in-1 💉'),
        ],
      );
      final List<String> titles = [
        for (final s in c.sections) ...s.rows.map((r) => r.title),
      ];
      expect(titles, ['5-in-1', 'Vaccine', 'Deworming']);
    });

    test('printableText keeps punctuation the font has', () {
      expect(printableText('Dr. Reyes – “Vet” … •'), 'Dr. Reyes – “Vet” … •');
      expect(printableText('👨‍👩‍👧'), '');
      expect(printableText('  a  \u{1F436}  b  '), 'a b');
    });
  });
}
