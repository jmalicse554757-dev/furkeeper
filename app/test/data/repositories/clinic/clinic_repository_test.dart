import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/clinic_firestore_service.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/utils/geohash.dart';
import 'package:furkeeper/utils/result.dart';

const String _dog = '🐶';

Map<String, Object?> _clinicData(
  String name,
  double lat,
  double lng, {
  Map<String, Object?> extra = const {},
}) => {
  'name': name,
  'kind': 'vet',
  'source': 'osm',
  'geo': {
    'geohash': Geohash.encode(lat, lng),
    'point': {'lat': lat, 'lng': lng},
  },
  ...extra,
};

/// Answers prefix queries from an in-memory list, like Firestore would.
class _FakeService implements ClinicFirestoreService {
  _FakeService(this.docs);

  final List<PetDoc> docs;
  final List<String> prefixes = [];
  final List<Map<String, Object?>> flags = [];
  String? failWith;
  Completer<void>? hold;

  @override
  Future<List<PetDoc>> byGeohashPrefix(String prefix) async {
    prefixes.add(prefix);
    if (failWith != null) {
      throw ServiceException(ServiceSource.firestore, failWith!);
    }
    return [
      for (final PetDoc d in docs)
        if (((d.data['geo'] as Map?)?['geohash'] as String? ?? '').startsWith(
          prefix,
        ))
          d,
    ];
  }

  @override
  Future<PetDoc?> get(String clinicId) async =>
      docs.where((d) => d.id == clinicId).firstOrNull;

  @override
  Future<void> addFlag({
    required String clinicId,
    required String uid,
    required String reason,
    String? note,
  }) async {
    if (failWith != null) {
      throw ServiceException(ServiceSource.firestore, failWith!);
    }
    flags.add({
      'clinicId': clinicId,
      'uid': uid,
      'reason': reason,
      'note': note,
    });
    if (hold != null) await hold!.future;
  }
}

PetDoc _doc(String id, Map<String, Object?> data) =>
    PetDoc(id: id, data: data, hasPendingWrites: false);

void main() {
  const double lat = 7.0731, lng = 125.6128;
  late _FakeService service;
  late ClinicRepositoryFirestore repo;
  late List<String> logs;

  setUp(() {
    logs = [];
    service = _FakeService([
      _doc('near', _clinicData('Near Vet', 7.0800, 125.6150)),
      _doc('mid', _clinicData('Mid Vet', 7.0731, 125.6450)),
      _doc('edge', _clinicData('Edge Vet', 7.1100, 125.6128)),
      _doc('far', _clinicData('Far Vet', 7.0170, 125.4980)),
      _doc('bad', {'name': 'No geo', 'kind': 'vet'}),
    ]);
    repo = ClinicRepositoryFirestore(
      service: service,
      auth: AuthRepositoryFake(
        users: UserRepositoryFake(),
        signedIn: const AppUser(uid: 'alice'),
      ),
      log: logs.add,
    );
  });

  test('nearby: within 5 km, nearest first, 9 cells of precision 5', () async {
    final List<ClinicHit> hits =
        (await repo.nearby(lat, lng) as Ok<List<ClinicHit>>).value;
    expect(hits.map((h) => h.clinic.id), ['near', 'mid', 'edge']);
    expect(hits.first.distanceKm, lessThan(1));
    expect(service.prefixes, hasLength(9));
    expect(service.prefixes.every((p) => p.length == 5), isTrue);
  });

  test('fewer than 3 within 5 km → 10 km with precision 4', () async {
    service.docs.removeWhere((d) => d.id == 'mid' || d.id == 'edge');
    final List<ClinicHit> hits =
        (await repo.nearby(lat, lng) as Ok<List<ClinicHit>>).value;
    expect(service.prefixes.where((p) => p.length == 4), hasLength(9));
    expect(hits.map((h) => h.clinic.id), ['near']); // far is ~14 km
  });

  test('errors map to messages; the location is never logged', () async {
    service.failWith = 'unavailable';
    final Result<List<ClinicHit>> r = await repo.nearby(lat, lng);
    expect(((r as Error).error as ClinicException).error, ClinicError.offline);
    expect(logs.join(), isNot(contains('7.07')));
  });

  test('clinicFromMap: all fields; missing ones null; bad docs null', () {
    final Clinic c = clinicFromMap(
      'c',
      _clinicData(
        'Sample Animal Hospital',
        lat,
        lng,
        extra: {
          'source': 'admin',
          'address': ' Street, Davao City ',
          'phone': '(082) 000 0000',
          'open247': true,
          'species': ['dog', 'cat', 'rabbit'],
          'verified': true,
          'lastChecked': DateTime(2026, 11, 1),
          'hours': '',
          'osmId': 'n123',
        },
      ),
    )!;
    expect(c.source, ClinicSource.admin);
    expect(c.osmId, 'n123');
    expect(c.address, 'Street, Davao City');
    expect(c.hours, isNull);
    expect(c.treatsExotics, isTrue);
    expect(c.mayBeOutdated(DateTime(2026, 12, 1)), isFalse);
    expect(c.mayBeOutdated(DateTime(2027, 6, 1)), isTrue);
    expect(clinicFromMap('x', {'name': 'x', 'kind': 'zoo'}), isNull);
  });

  test('osmUrl: node, way, relation; bad or missing ids → null', () {
    Clinic withId(String? id) => Clinic(
      id: 'c',
      name: 'x',
      kind: ClinicKind.vet,
      source: ClinicSource.osm,
      lat: 0,
      lng: 0,
      osmId: id,
    );
    expect(
      withId('n123').osmUrl.toString(),
      'https://www.openstreetmap.org/node/123',
    );
    expect(
      withId('w45').osmUrl.toString(),
      'https://www.openstreetmap.org/way/45',
    );
    expect(
      withId('r6').osmUrl.toString(),
      'https://www.openstreetmap.org/relation/6',
    );
    for (final String? bad in [
      null,
      '',
      'x1',
      'n',
      'n0',
      'n12a',
      'n/1',
      'N1',
    ]) {
      expect(withId(bad).osmUrl, isNull, reason: '$bad');
    }
  });

  test(
    'report wrong info: own uid, reason wire, note trimmed and cut',
    () async {
      await repo.reportWrongInfo(
        'near',
        FlagReason.wrongPhone,
        note: '  ${_dog * 101}  ',
      );
      final Map<String, Object?> f = service.flags.single;
      expect(f['uid'], 'alice');
      expect(f['reason'], 'wrong_phone');
      expect(f['note'], _dog * 100); // 200 UTF-16 units, whole emoji
      await repo.reportWrongInfo('near', FlagReason.closed, note: '   ');
      expect(service.flags.last['note'], isNull);
    },
  );

  test('report offline: the write is queued, the app says sent', () async {
    service.hold = Completer<void>();
    final Result<void> r = await repo.reportWrongInfo('near', FlagReason.other);
    expect(r, isA<Ok<void>>());
  });

  test('a second report is refused by the Rules', () async {
    service.failWith = 'permission-denied';
    final Result<void> r = await repo.reportWrongInfo('near', FlagReason.other);
    expect(
      ((r as Error).error as ClinicException).error,
      ClinicError.notAllowed,
    );
  });
}
