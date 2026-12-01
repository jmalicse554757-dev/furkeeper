import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/share_pdf_content.dart';

/// Edge cases of the Share with vet PDF text (BR-25, BR-26): what the
/// owner's choices include, what never leaks, and what the PDF font can
/// print.
void main() {
  final DateTime now = DateTime(2026, 11, 28, 9);

  const Pet kaido = Pet(
    id: 'p1',
    name: 'Kaido',
    species: Species.dog,
    breed: 'Aspin',
    sex: Sex.male,
    birthday: null,
    weightKg: 12,
  );

  PetRecord rec(
    String id, {
    RecordType type = RecordType.vaccine,
    String title = 'Anti-rabies',
    String petId = 'p1',
    DateTime? dateGiven,
    DateTime? nextDue,
    double? weightKg,
    String? note,
    bool suggested = false,
    DateTime? doneAt,
  }) => PetRecord(
    id: id,
    petId: petId,
    type: type,
    title: title,
    dateGiven: dateGiven ?? DateTime(2026, 3, 1),
    nextDue: nextDue,
    weightKg: weightKg,
    notes: note,
    suggested: suggested,
    doneAt: doneAt,
  );

  SharePdfContent build({
    Pet pet = kaido,
    List<PetRecord> records = const [],
    String ownerName = 'Ana Cruz',
    String? ownerPhone,
    SharePdfOptions options = const SharePdfOptions(),
  }) => buildSharePdfContent(
    pet: pet,
    records: records,
    ownerName: ownerName,
    ownerPhone: ownerPhone,
    options: options,
    now: now,
  );

  /// Every string the PDF will show.
  List<String> allText(SharePdfContent c) => [
    c.title,
    c.petName,
    c.generatedOn,
    c.ownerLine,
    for (final SharePdfFact f in c.petFacts) '${f.label} ${f.value}',
    for (final SharePdfSection s in c.sections) ...[
      s.title,
      for (final SharePdfRow r in s.rows) ...[
        r.title,
        r.given,
        if (r.nextDue != null) r.nextDue!,
        for (final SharePdfFact f in r.details) '${f.label} ${f.value}',
      ],
    ],
    c.footer,
  ];

  group('the owner phone (BR-25)', () {
    test('off by default, even when the profile has one', () {
      const SharePdfOptions defaults = SharePdfOptions();
      expect(defaults.includes(SharePdfPart.ownerPhone), isFalse);
      expect(build(ownerPhone: '0917 123 4521').ownerLine, 'Owner: Ana Cruz');
    });

    test('on only when turned on and a phone exists', () {
      setPhone(String? phone) => build(
        ownerPhone: phone,
        options: const SharePdfOptions().withPart(SharePdfPart.ownerPhone, true),
      );
      expect(setPhone('0917 123 4521').ownerLine, 'Owner: Ana Cruz · 0917 123 4521');
      expect(setPhone(null).ownerLine, 'Owner: Ana Cruz');
      expect(setPhone('').ownerLine, 'Owner: Ana Cruz');
      expect(setPhone('   ').ownerLine, 'Owner: Ana Cruz');
    });

    test('the phone alone is not content worth sharing', () {
      const SharePdfOptions phoneOnly = SharePdfOptions({
          SharePdfPart.petInfo,
          SharePdfPart.vaccines,
          SharePdfPart.deworming,
          SharePdfPart.otherRecords,
          SharePdfPart.weight,
        },
      );
      expect(phoneOnly.hasContent, isFalse);
      expect(SharePdfOptions().withPart(SharePdfPart.petInfo, false).hasContent, isTrue);
    });
  });

  test('the owner email never reaches the PDF', () {
    // The API takes a name and a phone only: nothing can carry the email.
    final SharePdfContent c = build(
      records: [rec('r1', nextDue: DateTime(2027, 3, 1))],
      ownerPhone: '0917 123 4521',
      options: const SharePdfOptions().withPart(SharePdfPart.ownerPhone, true),
    );
    expect(allText(c).any((String s) => s.contains('@')), isFalse);
  });

  group('which records go in', () {
    test('guide suggestions are never included', () {
      final SharePdfContent c = build(
        records: [
          rec('r1', title: 'Real shot'),
          rec('r2', title: 'Suggested shot', suggested: true),
        ],
      );
      final List<String> titles = [
        for (final SharePdfSection s in c.sections)
          for (final SharePdfRow r in s.rows) r.title,
      ];
      expect(titles, ['Real shot']);
    });

    test("another pet's records are never included", () {
      final SharePdfContent c = build(
        records: [
          rec('r1', title: 'Kaido shot'),
          rec('r2', title: 'Other pet shot', petId: 'p2'),
        ],
      );
      final List<String> titles = [
        for (final SharePdfSection s in c.sections)
          for (final SharePdfRow r in s.rows) r.title,
      ];
      expect(titles, ['Kaido shot']);
    });

    test('each section is newest first', () {
      final SharePdfContent c = build(
        records: [
          rec('r1', title: 'Old', dateGiven: DateTime(2024, 1, 1)),
          rec('r2', title: 'New', dateGiven: DateTime(2026, 6, 1)),
          rec('r3', title: 'Middle', dateGiven: DateTime(2025, 9, 1)),
        ],
      );
      final SharePdfSection vaccines = c.sections.first;
      expect(vaccines.title, 'Vaccines');
      expect([for (final SharePdfRow r in vaccines.rows) r.title], [
        'New',
        'Middle',
        'Old',
      ]);
    });

    test('empty sections are dropped, the section order stays', () {
      final SharePdfContent c = build(
        records: [
          rec('r1', type: RecordType.fleaTick, title: 'Frontline'),
          rec('r2', type: RecordType.weight, weightKg: 12.5),
        ],
      );
      expect([for (final SharePdfSection s in c.sections) s.title], [
        'Other records',
        'Weight',
      ]);
    });

    test('all sections off: just the title and owner line', () {
      const SharePdfOptions none = SharePdfOptions({
          SharePdfPart.petInfo,
          SharePdfPart.vaccines,
          SharePdfPart.deworming,
          SharePdfPart.otherRecords,
          SharePdfPart.weight,
          SharePdfPart.ownerPhone,
        },
      );
      final SharePdfContent c = build(
        records: [rec('r1', nextDue: DateTime(2027, 3, 1))],
        options: none,
      );
      expect(c.petFacts, isEmpty);
      expect(c.sections, isEmpty);
      expect(none.hasContent, isFalse);
      expect(c.title, "Kaido's health records");
    });

    test('pet info off removes the facts only', () {
      final SharePdfContent c = build(
        options: SharePdfOptions().withPart(SharePdfPart.petInfo, false),
      );
      expect(c.petFacts, isEmpty);
    });
  });

  group('record rows', () {
    test('a weight record is "Weighed" with a short kg value', () {
      final SharePdfContent c = build(
        records: [
          rec('r1', type: RecordType.weight, weightKg: 12.0),
          rec('r2', type: RecordType.weight, weightKg: 0.05),
        ],
      );
      final List<SharePdfRow> rows = c.sections.single.rows;
      expect(rows.first.given, 'Weighed Mar 1, 2026');
      expect(
        rows.first.details,
        contains((label: 'Weight', value: '12 kg')),
      );
      expect(rows.last.details, contains((label: 'Weight', value: '0.05 kg')));
    });

    test('a done record does not show a next due date', () {
      final SharePdfContent c = build(
        records: [
          rec(
            'r1',
            nextDue: DateTime(2027, 3, 1),
            doneAt: DateTime(2026, 4, 1),
          ),
        ],
      );
      expect(c.sections.single.rows.single.nextDue, isNull);
    });

    test('details keep order and drop the empty ones', () {
      final SharePdfContent c = build(
        records: [
          rec(
            'r1',
            type: RecordType.vetVisit,
            title: 'Check-up',
            note: 'Healthy',
          ),
        ],
      );
      final SharePdfRow row = c.sections.single.rows.single;
      expect(row.details.map((SharePdfFact f) => f.label), [
        'Type',
        'Notes',
      ]);
      expect(row.details.first.value, 'Vet visit');
    });

    test('the birthday fact adds the age', () {
      final SharePdfContent c = build(
        pet: kaido.copyWith(birthday: DateTime(2024, 1, 5)),
      );
      expect(
        c.petFacts,
        contains((label: 'Birthday', value: 'Jan 5, 2024 (2 yrs 10 mos)')),
      );
    });

    test('generated line and footer', () {
      final SharePdfContent c = build();
      expect(c.generatedOn, 'Made with FurKeeper on Nov 28, 2026');
      expect(c.footer, sharePdfFooter);
    });
  });

  group('what the font can print', () {
    test('emoji, joiners, flags, skin tones and variation selectors go', () {
      expect(printableText('Bantay 🐶'), 'Bantay');
      expect(printableText('👨‍👩‍👧'), '');
      expect(printableText('🇵🇭 Manila'), 'Manila');
      expect(printableText('👍🏽 ok'), 'ok');
      expect(printableText('❤️ love'), 'love');
      expect(printableText('🐶'), '');
    });

    test('other scripts are removed, not turned into boxes', () {
      expect(printableText('ポチ'), '');
      expect(printableText('Пёс'), '');
      expect(printableText('狗'), '');
      expect(printableText('Ming ポチ 2'), 'Ming 2');
    });

    test('ñ, é, ü and common punctuation are kept', () {
      expect(printableText('ñandú'), 'ñandú');
      expect(printableText('Ana é ü'), 'Ana é ü');
      expect(printableText('“Hi” — ok… •'), '“Hi” — ok… •');
    });

    test('spaces are tidied', () {
      expect(printableText('  Kaido   the   dog  '), 'Kaido the dog');
    });

    test('a line break or a tab keeps the words apart', () {
      expect(printableText('a\n\tb'), 'a b');
    });

    test('a Windows line break keeps the words apart', () {
      expect(printableText('a\r\nb'), 'a b');
    });

    test('two tabs do not leave a double space', () {
      expect(printableText('a\t\tb'), 'a b');
    });

    test('a trailing line break is trimmed', () {
      expect(printableText('Kaido\n'), 'Kaido');
      expect(printableText('\nKaido\r\n'), 'Kaido');
    });

    test('empty names and titles fall back', () {
      expect(printablePetName(''), 'Pet');
      expect(printablePetName('🐶'), 'Pet');
      expect(printableRecordTitle('', RecordType.vaccine), 'Vaccine');
      expect(printableRecordTitle('ポチ', RecordType.weight), 'Weight');
      expect(printableRecordTitle('Booster', RecordType.vaccine), 'Booster');
    });

    test('a very long name and title are kept whole', () {
      final String longName = 'K' * 300;
      final String longTitle = 'V' * 300;
      final SharePdfContent c = build(
        pet: kaido.copyWith(name: longName),
        records: [rec('r1', title: longTitle)],
      );
      expect(c.title, "$longName's health records");
      expect(c.sections.single.rows.single.title, longTitle);
    });

    test('the pet name in the title is cleaned the same way', () {
      final SharePdfContent c = build(pet: kaido.copyWith(name: 'Bantay 🐶'));
      expect(c.petName, 'Bantay');
      expect(c.title, "Bantay's health records");
    });
  });
}
