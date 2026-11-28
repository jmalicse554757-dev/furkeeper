import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/clinic_firestore_service.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/utils/geohash.dart';
import 'package:furkeeper/utils/result.dart';

// M6 edge cases for the nearby search (≤ 4.8 km, then 10 km when fewer
// than 3; F8 fix Nov 28).
//
// `Geohash` itself already has an edge test (test/utils/geohash_edge_test.dart:
// bounds round-trip, the 8 neighbours at Davao and the limits), so it is not
// repeated here.
//
// Already covered by clinic_repository_test.dart, not repeated here: the
// 9 precision-5 cells and nearest-first order, one fewer-than-3 fallback,
// error mapping, clinicFromMap and the wrong-info report.

const double _lat = 7.0731, _lng = 125.6128;

/// A latitude that is [km] north of [_lat] (haversine with the same radius).
double _north(double km) => _lat + km * 180 / (math.pi * 6371.0088);

Map<String, Object?> _data(String name, double lat, double lng) => {
  'name': name,
  'kind': 'vet',
  'source': 'osm',
  'geo': {
    'geohash': Geohash.encode(lat, lng),
    'point': {'lat': lat, 'lng': lng},
  },
};

class _Service implements ClinicFirestoreService {
  _Service(this.docs);

  final List<PetDoc> docs;
  final List<String> prefixes = [];

  /// Returns every doc for every prefix (to check de-duplication).
  bool allForEveryPrefix = false;

  @override
  Future<List<PetDoc>> byGeohashPrefix(String prefix) async {
    prefixes.add(prefix);
    if (allForEveryPrefix) return docs;
    return [
      for (final PetDoc d in docs)
        if (((d.data['geo'] as Map?)?['geohash'] as String? ?? '').startsWith(
          prefix,
        ))
          d,
    ];
  }

  @override
  Future<PetDoc?> get(String id) async => null;

  @override
  Future<void> addFlag({
    required String clinicId,
    required String uid,
    required String reason,
    String? note,
  }) async {}
}

PetDoc _doc(String id, String name, double lat, double lng) =>
    PetDoc(id: id, data: _data(name, lat, lng), hasPendingWrites: false);

ClinicRepositoryFirestore _repo(_Service service) => ClinicRepositoryFirestore(
  service: service,
  auth: AuthRepositoryFake(
    users: UserRepositoryFake(),
    signedIn: const AppUser(uid: 'alice'),
  ),
);

Future<List<ClinicHit>> _hits(_Service service) async =>
    ((await _repo(service).nearby(_lat, _lng)) as Ok<List<ClinicHit>>).value;

void main() {
  test('exactly 3 within 5 km: no second search', () async {
    final _Service service = _Service([
      _doc('a', 'A', _north(1), _lng),
      _doc('b', 'B', _north(2), _lng),
      _doc('c', 'C', _north(3), _lng),
    ]);
    final List<ClinicHit> hits = await _hits(service);
    expect(hits.map((h) => h.clinic.id), ['a', 'b', 'c']);
    expect(hits.map((h) => h.distanceKm.toStringAsFixed(1)), [
      '1.0',
      '2.0',
      '3.0',
    ]);
    expect(service.prefixes, hasLength(9));
    expect(service.prefixes.every((p) => p.length == 5), isTrue);
  });

  test('2 within 5 km: a precision-4 search brings in the 7 km one', () async {
    final _Service service = _Service([
      _doc('a', 'A', _north(1), _lng),
      _doc('b', 'B', _north(2), _lng),
      _doc('far', 'Far', _north(7), _lng),
    ]);
    final List<ClinicHit> hits = await _hits(service);
    expect(hits.map((h) => h.clinic.id), ['a', 'b', 'far']);
    expect(service.prefixes.where((p) => p.length == 5), hasLength(9));
    expect(service.prefixes.where((p) => p.length == 4), hasLength(9));
  });

  test(
    '2 within 5 km but nothing else within 10: the wider one is used',
    () async {
      final _Service service = _Service([
        _doc('a', 'A', _north(1), _lng),
        _doc('b', 'B', _north(2), _lng),
        _doc('out', 'Out', _north(14), _lng),
      ]);
      final List<ClinicHit> hits = await _hits(service);
      expect(hits.map((h) => h.clinic.id), ['a', 'b']);
      expect(service.prefixes.where((p) => p.length == 4), isNotEmpty);
    },
  );

  test('first pass at Davao: 4.79 km is in; 4.81 km is out', () async {
    // Every prefix returns every doc, so only the radius decides.
    Future<List<String>> ids(double edge) async {
      final _Service service = _Service([
        _doc('a', 'A', _north(1), _lng),
        _doc('b', 'B', _north(2), _lng),
        _doc('c', 'C', _north(3), _lng),
        _doc('edge', 'Edge', _north(edge), _lng),
      ])..allForEveryPrefix = true;
      return [for (final ClinicHit h in await _hits(service)) h.clinic.id];
    }

    expect(await ids(4.79), contains('edge'));
    expect(await ids(4.81), isNot(contains('edge')));
    expect(await ids(4.81), hasLength(3));
  });

  test('first pass is at most 4.8 km: a 4.99 km clinic waits for the '
      'wider search (F8 fix)', () async {
    final _Service service = _Service([
      _doc('a', 'A', _north(1), _lng),
      _doc('b', 'B', _north(2), _lng),
      _doc('c', 'C', _north(3), _lng),
      _doc('edge', 'Edge', _north(4.99), _lng),
    ]);
    // 3 are within 4.8 km, so no second search and 4.99 km isn't listed,
    // wherever the centre sits in its cell (no more "sometimes").
    expect((await _hits(service)).map((h) => h.clinic.id), ['a', 'b', 'c']);
    // With fewer than 3 nearer, the ≤ 10 km search brings it in.
    final _Service two = _Service([
      _doc('a', 'A', _north(1), _lng),
      _doc('edge', 'Edge', _north(4.99), _lng),
    ]);
    expect((await _hits(two)).map((h) => h.clinic.id), ['a', 'edge']);
  });

  test('nothing inside the first-pass radius is ever missed, from any '
      'point of a cell, in all 8 directions', () async {
    final double r = ClinicRepositoryFirestore.nearKmAt(_lat) - 0.01;
    final (double s, double w, double n, double e) = Geohash.bounds(
      Geohash.encode(_lat, _lng, precision: 5),
    );
    for (final double fy in [0.01, 0.5, 0.99]) {
      for (final double fx in [0.01, 0.5, 0.99]) {
        final double lat = s + (n - s) * fy;
        final double lng = w + (e - w) * fx;
        final double dLat = r * 180 / (math.pi * 6371.0088);
        final double dLng = dLat / math.cos(lat * math.pi / 180);
        final List<PetDoc> docs = [
          for (final (int i, (double, double) d) in [
            (1.0, 0.0),
            (-1.0, 0.0),
            (0.0, 1.0),
            (0.0, -1.0),
            (0.7, 0.7),
            (0.7, -0.7),
            (-0.7, 0.7),
            (-0.7, -0.7),
          ].indexed)
            _doc('d$i', 'D$i', lat + dLat * d.$1, lng + dLng * d.$2),
        ];
        final List<ClinicHit> hits = ((await _repo(
          _Service(docs),
        ).nearby(lat, lng)) as Ok<List<ClinicHit>>).value;
        expect(hits, hasLength(8), reason: 'centre at ($fy, $fx) of the cell');
      }
    }
  });

  test(
    'the radius shrinks north where cells are narrower, never past 4.8 km',
    () {
      expect(ClinicRepositoryFirestore.nearKmAt(7.07), closeTo(4.8, 0.001));
      expect(ClinicRepositoryFirestore.nearKmAt(14.6), lessThan(4.8));
      expect(ClinicRepositoryFirestore.nearKmAt(14.6), greaterThan(4.6));
      expect(ClinicRepositoryFirestore.nearKmAt(20.4), greaterThan(4.5));
      expect(Geohash.reachKm(0, 5), closeTo(4.89, 0.01));
      expect(Geohash.reachKm(14.6, 5), closeTo(4.73, 0.01));
    },
  );

  test('the same clinic from several cells appears only once', () async {
    final _Service service = _Service([
      _doc('one', 'One', _north(1), _lng),
      _doc('two', 'Two', _north(2), _lng),
      _doc('three', 'Three', _north(3), _lng),
    ])..allForEveryPrefix = true;
    final List<ClinicHit> hits = await _hits(service);
    expect(hits.map((h) => h.clinic.id), ['one', 'two', 'three']);
    expect(hits, hasLength(3));
  });

  test(
    'a clinic just across a precision-5 cell border is still found',
    () async {
      final String hash = Geohash.encode(_lat, _lng, precision: 5);
      final (double south, double west, double north, double east) =
          Geohash.bounds(hash);
      final double midLat = (south + north) / 2;
      final _Service service = _Service([
        _doc('in', 'In', midLat, east - 0.000001),
        _doc('out', 'Out', midLat, east + 0.000001),
      ]);
      final List<ClinicHit> hits = await _hits(service);
      expect(hits.map((h) => h.clinic.id), containsAll(['in', 'out']));
      expect(hits, hasLength(2));
    },
  );

  test('near 0, 0 a clinic across both signs is found', () async {
    final ClinicRepositoryFirestore repo = _repo(
      _Service([
        _doc('sw', 'South West', -0.0001, -0.0001),
        _doc('ne', 'North East', 0.0001, 0.0001),
      ]),
    );
    final List<ClinicHit> hits =
        ((await repo.nearby(0.0001, 0.0001)) as Ok<List<ClinicHit>>).value;
    expect(hits.map((h) => h.clinic.id), ['ne', 'sw']);
    expect(hits.first.distanceKm, lessThan(0.01));
    expect(
      Geohash.encode(0.0001, 0.0001, precision: 5),
      isNot(Geohash.encode(-0.0001, -0.0001, precision: 5)),
    );
  });

  test('a negative latitude search sorts by real distance', () async {
    const double lat = -33.8688, lng = 151.2093;
    final ClinicRepositoryFirestore repo = _repo(
      _Service([
        _doc('far', 'Far', lat + 0.03, lng),
        _doc('near', 'Near', lat + 0.01, lng),
      ]),
    );
    final List<ClinicHit> hits =
        ((await repo.nearby(lat, lng)) as Ok<List<ClinicHit>>).value;
    expect(hits.map((h) => h.clinic.id), ['near', 'far']);
  });
}
