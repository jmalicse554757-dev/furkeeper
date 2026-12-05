import 'dart:convert';

import 'package:furkeeper/data/services/export_firestore_service.dart';

/// Photo file names on this phone (names only, never paths: BR-35, photos
/// stay on the phone).
class ExportPhotos {
  const ExportPhotos({this.pets = const {}, this.records = const {}});

  /// petId → the pet photo's file name.
  final Map<String, String> pets;

  /// "petId/recordId" → the record photos' file names.
  final Map<String, List<String>> records;
}

/// Version of the file layout, for anyone reading old exports.
const int exportFormatVersion = 1;

const String exportPhotoNote =
    'Photos stay on your phone and are not in this file. They are listed '
    'by file name only.';

/// X8: a report in the file has only what My reports shows the user. Not
/// the device info, uid or anything the admin script adds.
Map<String, Object?> _reportFields(
  ExportDoc r,
  Object? Function(Object?) plain,
) {
  final Object? history = r.data['history'];
  return {
    'ref': r.data['ref'],
    'text': r.data['text'],
    'status': r.data['status'],
    'createdAt': plain(r.data['createdAt']),
    'history': [
      if (history is List)
        for (final Object? h in history)
          if (h is Map) {'status': h['status'], 'at': plain(h['at'])},
    ],
  };
}

/// Fields that are app bookkeeping, not the user's data.
const Set<String> _internalUserFields = {'lastPetId'};

/// The file name: furkeeper-data-2026-11-28.json (no name or email).
String exportFileName(DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'furkeeper-data-${now.year}-${two(now.month)}-${two(now.day)}.json';
}

/// Download my data (BR-35) as one JSON document, built on the phone.
/// Dates are ISO 8601 (UTC). Only the user's own data; device ids are left
/// out (random, not useful to the user).
String buildDataExport({
  required DateTime exportedAt,
  required ExportSnapshot data,
  ExportPhotos photos = const ExportPhotos(),
}) {
  Object? plain(Object? v) => switch (v) {
    DateTime() => v.toUtc().toIso8601String(),
    Map() => {
      for (final MapEntry<Object?, Object?> e in v.entries)
        e.key.toString(): plain(e.value),
    },
    List() => [for (final Object? x in v) plain(x)],
    _ => v,
  };

  int byDate(ExportDoc a, ExportDoc b, String key) {
    final Object? x = a.data[key];
    final Object? y = b.data[key];
    if (x is DateTime && y is DateTime) return x.compareTo(y);
    return a.id.compareTo(b.id);
  }

  final Map<String, Object?> account = {
    for (final MapEntry<String, Object?> e in data.user.entries)
      if (!_internalUserFields.contains(e.key)) e.key: plain(e.value),
  };

  final Map<String, Object?> file = {
    'app': 'FurKeeper',
    'format': exportFormatVersion,
    'exportedAt': plain(exportedAt),
    'note': exportPhotoNote,
    'account': account,
    'consents': [
      for (final ExportDoc c in [
        ...data.consents,
      ]..sort((a, b) => byDate(a, b, 'acceptedAt')))
        {'policyVersion': c.id, ...plain(c.data) as Map<String, Object?>},
    ],
    'consentChanges': [
      for (final ExportDoc c in [
        ...data.consentChanges,
      ]..sort((a, b) => byDate(a, b, 'at')))
        plain(c.data),
    ],
    'devices': [
      for (final ExportDoc d in [
        ...data.devices,
      ]..sort((a, b) => byDate(a, b, 'signedInAt')))
        plain(d.data),
    ],
    'pets': [
      for (final ExportPet p in [
        ...data.pets,
      ]..sort((a, b) => byDate(a.pet, b.pet, 'createdAt')))
        {
          'id': p.pet.id,
          ...plain(p.pet.data) as Map<String, Object?>,
          'photo': ?photos.pets[p.pet.id],
          'records': [
            for (final ExportDoc r in [
              ...p.records,
            ]..sort((a, b) => byDate(a, b, 'dateGiven')))
              {
                'id': r.id,
                ...plain(r.data) as Map<String, Object?>,
                if ((photos.records['${p.pet.id}/${r.id}'] ?? const [])
                    .isNotEmpty)
                  'photos': photos.records['${p.pet.id}/${r.id}'],
              },
          ],
        },
    ],
    // X8 (Codex C15): the in-app Updates, fields as stored.
    'notifications': [
      for (final ExportDoc n in [
        ...data.notifications,
      ]..sort((a, b) => byDate(a, b, 'createdAt')))
        plain(n.data),
    ],
    // X8: the user's own problem reports, My reports fields only.
    'reports': [
      for (final ExportDoc r in [
        ...data.reports,
      ]..sort((a, b) => byDate(a, b, 'createdAt')))
        _reportFields(r, plain),
    ],
  };
  return const JsonEncoder.withIndent('  ').convert(file);
}
