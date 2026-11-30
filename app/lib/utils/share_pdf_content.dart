import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/utils/age_text.dart';
import 'package:furkeeper/utils/date_text.dart';

/// What the owner can put in the Share with vet PDF (BR-25: the owner
/// picks). Order = the order of the switches on screen 24.
enum SharePdfPart {
  petInfo('Pet info'),
  vaccines('Vaccines'),
  deworming('Deworming'),
  otherRecords('Other records'),
  weight('Weight'),

  /// BR-25: hidden by default.
  ownerPhone('My phone number');

  const SharePdfPart(this.label);

  /// The switch label.
  final String label;
}

/// The owner's choices. Everything on by default except [SharePdfPart.ownerPhone]
/// (BR-25).
class SharePdfOptions {
  const SharePdfOptions([this.off = const {SharePdfPart.ownerPhone}]);

  /// The parts turned off.
  final Set<SharePdfPart> off;

  bool includes(SharePdfPart part) => !off.contains(part);

  SharePdfOptions withPart(SharePdfPart part, bool on) =>
      SharePdfOptions(on ? ({...off}..remove(part)) : {...off, part});

  /// At least one record section or the pet info is on (else nothing to
  /// share; the phone alone doesn't count).
  bool get hasContent => SharePdfPart.values.any(
    (p) => p != SharePdfPart.ownerPhone && includes(p),
  );
}

/// One label/value line, e.g. ("Breed", "Aspin").
typedef SharePdfFact = ({String label, String value});

/// One record row, already in words. Empty lines are left out.
class SharePdfRow {
  const SharePdfRow({
    required this.title,
    required this.given,
    this.nextDue,
    this.details = const [],
  });

  /// "Anti-rabies".
  final String title;

  /// "Given Mar 1, 2026" (or "Weighed Mar 1, 2026" for weight).
  final String given;

  /// "Next due Mar 1, 2027", or null.
  final String? nextDue;

  /// Product, lot, clinic, vet, weight, notes, as facts.
  final List<SharePdfFact> details;
}

class SharePdfSection {
  const SharePdfSection({required this.title, required this.rows});

  final String title;

  /// Newest first. Never empty (empty sections are left out).
  final List<SharePdfRow> rows;
}

/// Everything the PDF shows, already as text. The layout (Codex C11) only
/// places these strings; it never reads the pet, records or profile.
class SharePdfContent {
  const SharePdfContent({
    required this.title,
    required this.petName,
    required this.generatedOn,
    required this.ownerLine,
    required this.petFacts,
    required this.sections,
    required this.footer,
  });

  /// "Kaido's health records".
  final String title;
  final String petName;

  /// "Made with FurKeeper on Nov 28, 2026".
  final String generatedOn;

  /// "Owner: Ana Cruz" or "Owner: Ana Cruz · 0917 123 4521" (BR-25: the
  /// phone only when the owner turned it on).
  final String ownerLine;

  /// Species, breed, sex, birthday/age, allergies; empty when Pet info is
  /// off.
  final List<SharePdfFact> petFacts;
  final List<SharePdfSection> sections;

  /// The note at the bottom of every page.
  final String footer;
}

const String sharePdfFooter =
    'Records typed in by the owner in the FurKeeper app. Please check with '
    "the pet's vet booklet. FurKeeper does not keep a copy of this file.";

/// Keeps only what the PDF font (Plus Jakarta Sans) can print: basic
/// Latin, Latin-1 and Latin Extended-A (ñ, é…) and common punctuation
/// (curly quotes, dashes, bullet, ellipsis). Emoji, joiners, variation
/// selectors and other scripts are removed; spaces are tidied.
/// "Bantay 🐶" → "Bantay", "ñandu" → "ñandu", "ポチ" → "".
String printableText(String text) {
  bool printable(int c) =>
      (c >= 0x20 && c <= 0x7E) ||
      (c >= 0xA0 && c <= 0x17F) ||
      (c >= 0x2013 && c <= 0x2014) ||
      (c >= 0x2018 && c <= 0x201D) ||
      c == 0x2022 ||
      c == 0x2026;
  // A line break or a tab separates words; without this they are dropped
  // and the words on either side join ("Kaido\nCruz" -> "KaidoCruz").
  final String spaced = text.replaceAll(RegExp(r'[\n\r\t]'), ' ');
  final String kept = String.fromCharCodes(spaced.runes.where(printable));
  return kept.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// The pet name as printed: [printableText], or "Pet" when nothing is left.
String printablePetName(String name) {
  final String kept = printableText(name);
  return kept.isEmpty ? 'Pet' : kept;
}

/// A record title as printed: [printableText], or the record type label
/// ("Vaccine") when nothing is left.
String printableRecordTitle(String title, RecordType type) {
  final String kept = printableText(title);
  return kept.isEmpty ? type.label : kept;
}

/// Which section a record type goes in.
SharePdfPart sectionOf(RecordType type) => switch (type) {
  RecordType.vaccine => SharePdfPart.vaccines,
  RecordType.deworming => SharePdfPart.deworming,
  RecordType.weight => SharePdfPart.weight,
  _ => SharePdfPart.otherRecords,
};

/// 12.5 → "12.5 kg", 12.0 → "12 kg", 0.05 → "0.05 kg".
String _kg(double kg) =>
    '${kg.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')} kg';

SharePdfRow _row(PetRecord r) {
  final bool weight = r.type == RecordType.weight;
  final List<SharePdfFact> details = [
    if (!weight &&
        r.type != RecordType.vaccine &&
        r.type != RecordType.deworming)
      (label: 'Type', value: r.type.label),
    if (r.weightKg != null) (label: 'Weight', value: _kg(r.weightKg!)),
    if ((r.product ?? '').isNotEmpty) (label: 'Product', value: r.product!),
    if ((r.lotNo ?? '').isNotEmpty) (label: 'Lot no.', value: r.lotNo!),
    if ((r.clinicName ?? '').isNotEmpty)
      (label: 'Clinic', value: r.clinicName!),
    if ((r.vetName ?? '').isNotEmpty) (label: 'Vet', value: r.vetName!),
    if ((r.notes ?? '').isNotEmpty) (label: 'Notes', value: r.notes!),
  ];
  return SharePdfRow(
    title: printableRecordTitle(r.title, r.type),
    given: '${weight ? 'Weighed' : 'Given'} ${shortDate(r.dateGiven)}',
    // A done record's next date was replaced by the new record (BR-14).
    nextDue: r.nextDue == null || r.isDone
        ? null
        : 'Next due ${shortDate(r.nextDue!)}',
    details: details,
  );
}

/// The PDF content for [pet] (BR-25, BR-26, M12):
/// - only the parts [options] has on; the owner phone only when on;
/// - guide suggestions (`suggested: true`) are never included: they were
///   never given;
/// - records newest first per section; empty sections left out.
SharePdfContent buildSharePdfContent({
  required Pet pet,
  required List<PetRecord> records,
  required String ownerName,
  String? ownerPhone,
  SharePdfOptions options = const SharePdfOptions(),
  required DateTime now,
}) {
  final List<SharePdfFact> facts = [];
  if (options.includes(SharePdfPart.petInfo)) {
    final String? age = ageText(pet.birthday, now);
    facts.addAll([
      (label: 'Species', value: pet.species.label),
      if ((pet.breed ?? '').isNotEmpty) (label: 'Breed', value: pet.breed!),
      if (pet.sex != null) (label: 'Sex', value: pet.sex!.label),
      if (pet.birthday != null)
        (
          label: 'Birthday',
          value: age == null
              ? shortDate(pet.birthday!)
              : '${shortDate(pet.birthday!)} ($age)',
        ),
      if (pet.weightKg != null) (label: 'Weight', value: _kg(pet.weightKg!)),
      if ((pet.allergies ?? '').isNotEmpty)
        (label: 'Allergies and conditions', value: pet.allergies!),
    ]);
  }

  final List<PetRecord> given = [
    for (final PetRecord r in records)
      if (!r.suggested && r.petId == pet.id) r,
  ]..sort((a, b) => b.dateGiven.compareTo(a.dateGiven));

  final List<SharePdfSection> sections = [
    for (final SharePdfPart part in [
      SharePdfPart.vaccines,
      SharePdfPart.deworming,
      SharePdfPart.otherRecords,
      SharePdfPart.weight,
    ])
      if (options.includes(part))
        SharePdfSection(
          title: part.label,
          rows: [
            for (final PetRecord r in given)
              if (sectionOf(r.type) == part) _row(r),
          ],
        ),
  ]..removeWhere((SharePdfSection s) => s.rows.isEmpty);

  final String phone = (ownerPhone ?? '').trim();
  final bool showPhone =
      options.includes(SharePdfPart.ownerPhone) && phone.isNotEmpty;
  final String name = printablePetName(pet.name);
  return SharePdfContent(
    title: "$name's health records",
    petName: name,
    generatedOn: 'Made with FurKeeper on ${shortDate(now)}',
    ownerLine: showPhone ? 'Owner: $ownerName · $phone' : 'Owner: $ownerName',
    petFacts: facts,
    sections: sections,
    footer: sharePdfFooter,
  );
}

/// "furkeeper-records-2026-11-28.pdf" (no pet or owner name in the file
/// name).
String sharePdfFileName(DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'furkeeper-records-${now.year}-${two(now.month)}-${two(now.day)}.pdf';
}
