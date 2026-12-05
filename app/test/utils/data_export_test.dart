import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/services/export_firestore_service.dart';
import 'package:furkeeper/utils/data_export.dart';

Map<String, Object?> _decode(String json) =>
    jsonDecode(json) as Map<String, Object?>;

void main() {
  final DateTime at = DateTime.utc(2026, 11, 28, 2, 30);

  ExportSnapshot snapshot() => ExportSnapshot(
    user: {
      'name': 'Ana',
      'email': 'ana@example.com',
      'phone': '0917 123 4521',
      'lastPetId': 'p2',
      'petCount': 2,
      'createdAt': DateTime.utc(2026, 11, 10, 1),
      'settings': {'remindAt': '08:00', 'tips': false},
    },
    consents: [
      ExportDoc('v2', {
        'terms': true,
        'acceptedAt': DateTime.utc(2026, 11, 20),
      }),
      ExportDoc('v1', {
        'terms': true,
        'acceptedAt': DateTime.utc(2026, 11, 10),
      }),
    ],
    consentChanges: [
      ExportDoc('c2', {
        'key': 'tips',
        'value': true,
        'at': DateTime.utc(2026, 11, 22),
      }),
      ExportDoc('c1', {
        'key': 'crash',
        'value': true,
        'at': DateTime.utc(2026, 11, 21),
      }),
    ],
    devices: [
      ExportDoc('DEVICEIDxxxxxxxxxxxx', {
        'model': 'Pixel 8',
        'signedInAt': DateTime.utc(2026, 11, 10),
      }),
    ],
    pets: [
      ExportPet(
        ExportDoc('p2', {
          'name': 'Muning',
          'createdAt': DateTime.utc(2026, 11, 12),
        }),
        const [],
      ),
      ExportPet(
        ExportDoc('p1', {
          'name': 'Kaido',
          'createdAt': DateTime.utc(2026, 11, 11),
        }),
        [
          ExportDoc('r2', {
            'title': 'Booster',
            'dateGiven': DateTime.utc(2026, 4, 1),
          }),
          ExportDoc('r1', {
            'title': 'First shot',
            'dateGiven': DateTime.utc(2026, 3, 1),
          }),
        ],
      ),
    ],
    notifications: [
      ExportDoc('n2', {
        'kind': 'update',
        'title': 'Report FK-0001 fixed',
        'read': false,
        'createdAt': DateTime.utc(2026, 11, 26),
      }),
      ExportDoc('n1', {
        'kind': 'update',
        'title': 'Report FK-0001 in review',
        'read': true,
        'createdAt': DateTime.utc(2026, 11, 25),
      }),
    ],
    reports: [
      ExportDoc('rep1', {
        'uid': 'ana-uid',
        'category': 'reminders',
        'text': 'The 8:00 reminder did not ring.',
        'device': {
          'model': 'Pixel 8',
          'appVersion': '1.0.0',
          'androidVersion': '14',
        },
        'status': 'fixed',
        'ref': 'FK-0001',
        'createdAt': DateTime.utc(2026, 11, 24),
        'history': [
          {
            'status': 'in_review',
            'at': DateTime.utc(2026, 11, 25),
            'by': 'admin-uid',
          },
          {
            'status': 'fixed',
            'at': DateTime.utc(2026, 11, 26),
            'by': 'admin-uid',
          },
        ],
        'adminNote': 'internal',
      }),
    ],
  );

  test('top-level shape, format version and the photo note', () {
    final Map<String, Object?> file = _decode(
      buildDataExport(exportedAt: at, data: snapshot()),
    );
    expect(file.keys, [
      'app',
      'format',
      'exportedAt',
      'note',
      'account',
      'consents',
      'consentChanges',
      'devices',
      'pets',
      'notifications',
      'reports',
    ]);
    expect(file['format'], exportFormatVersion);
    expect(file['exportedAt'], '2026-11-28T02:30:00.000Z');
    expect(file['note'], exportPhotoNote);
  });

  test('account: the user fields, dates as ISO, no app bookkeeping', () {
    final Map account =
        _decode(buildDataExport(exportedAt: at, data: snapshot()))['account']
            as Map;
    expect(account['name'], 'Ana');
    expect(account['phone'], '0917 123 4521');
    expect(account['createdAt'], '2026-11-10T01:00:00.000Z');
    expect(account['settings'], {'remindAt': '08:00', 'tips': false});
    expect(account.containsKey('lastPetId'), isFalse);
  });

  test('lists are oldest first; consents carry their policy version', () {
    final Map<String, Object?> file = _decode(
      buildDataExport(exportedAt: at, data: snapshot()),
    );
    expect(
      [for (final c in file['consents'] as List) (c as Map)['policyVersion']],
      ['v1', 'v2'],
    );
    expect(
      [for (final c in file['consentChanges'] as List) (c as Map)['key']],
      ['crash', 'tips'],
    );
    final List pets = file['pets'] as List;
    expect([for (final p in pets) (p as Map)['name']], ['Kaido', 'Muning']);
    expect(
      [
        for (final r in (pets.first as Map)['records'] as List)
          (r as Map)['id'],
      ],
      ['r1', 'r2'],
    );
  });

  test('device ids are left out; device data kept', () {
    final String json = buildDataExport(exportedAt: at, data: snapshot());
    expect(json, isNot(contains('DEVICEIDxxxxxxxxxxxx')));
    expect(
      ((_decode(json)['devices'] as List).single as Map)['model'],
      'Pixel 8',
    );
  });

  test('photo names are added only where a photo exists', () {
    final List pets =
        _decode(
              buildDataExport(
                exportedAt: at,
                data: snapshot(),
                photos: const ExportPhotos(
                  pets: {'p1': 'p1.jpg'},
                  records: {
                    'p1/r2': ['r2_1.jpg', 'r2_2.jpg'],
                  },
                ),
              ),
            )['pets']
            as List;
    final Map kaido = pets.first as Map;
    final Map muning = pets.last as Map;
    expect(kaido['photo'], 'p1.jpg');
    expect(muning.containsKey('photo'), isFalse);
    final List records = kaido['records'] as List;
    expect((records.first as Map).containsKey('photos'), isFalse);
    expect((records.last as Map)['photos'], ['r2_1.jpg', 'r2_2.jpg']);
  });

  test('notifications (X8): fields as stored, dates ISO, oldest first', () {
    final Map<String, Object?> file = _decode(
      buildDataExport(exportedAt: at, data: snapshot()),
    );
    expect(file['notifications'], [
      {
        'kind': 'update',
        'title': 'Report FK-0001 in review',
        'read': true,
        'createdAt': '2026-11-25T00:00:00.000Z',
      },
      {
        'kind': 'update',
        'title': 'Report FK-0001 fixed',
        'read': false,
        'createdAt': '2026-11-26T00:00:00.000Z',
      },
    ]);
  });

  test(
    'reports (X8): only what My reports shows; no device, uid or admin fields',
    () {
      final Map<String, Object?> file = _decode(
        buildDataExport(exportedAt: at, data: snapshot()),
      );
      expect(file['reports'], [
        {
          'ref': 'FK-0001',
          'text': 'The 8:00 reminder did not ring.',
          'status': 'fixed',
          'createdAt': '2026-11-24T00:00:00.000Z',
          'history': [
            {'status': 'in_review', 'at': '2026-11-25T00:00:00.000Z'},
            {'status': 'fixed', 'at': '2026-11-26T00:00:00.000Z'},
          ],
        },
      ]);
    },
  );

  test('an empty account still makes a valid file', () {
    final Map<String, Object?> file = _decode(
      buildDataExport(
        exportedAt: at,
        data: const ExportSnapshot(
          user: {},
          consents: [],
          consentChanges: [],
          devices: [],
          pets: [],
          notifications: [],
          reports: [],
        ),
      ),
    );
    expect(file['pets'], isEmpty);
  });

  test('file name has the date only (no name or email)', () {
    expect(
      exportFileName(DateTime(2026, 1, 5)),
      'furkeeper-data-2026-01-05.json',
    );
  });
}
