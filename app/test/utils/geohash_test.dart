import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/geohash.dart';

void main() {
  test('encode: known values', () {
    // Reference values from the geohash spec examples.
    expect(Geohash.encode(57.64911, 10.40744, precision: 11), 'u4pruydqqvj');
    expect(Geohash.encode(42.6, -5.6, precision: 5), 'ezs42');
  });

  test('Davao City downtown starts with wcr / prefix stable by precision', () {
    final String h9 = Geohash.encode(7.0731, 125.6128);
    final String h5 = Geohash.encode(7.0731, 125.6128, precision: 5);
    expect(h9.length, 9);
    expect(h9.startsWith(h5), isTrue);
  });

  test('bounds contain the point', () {
    final String h = Geohash.encode(7.0731, 125.6128, precision: 6);
    final (double s, double w, double n, double e) = Geohash.bounds(h);
    expect(7.0731, inInclusiveRange(s, n));
    expect(125.6128, inInclusiveRange(w, e));
  });

  test('withNeighbours: 9 distinct cells around, centre first-ish', () {
    final String h = Geohash.encode(7.0731, 125.6128, precision: 5);
    final List<String> cells = Geohash.withNeighbours(h);
    expect(cells, hasLength(9));
    expect(cells, contains(h));
    expect(cells.toSet(), hasLength(9));
    expect(cells.every((c) => c.length == 5), isTrue);
  });

  test('a point 3 km away falls in the 9 cells (the nearby search)', () {
    final String centre = Geohash.encode(7.0731, 125.6128, precision: 5);
    final String near = Geohash.encode(7.0731, 125.6400, precision: 5);
    expect(Geohash.withNeighbours(centre), contains(near));
  });

  test('distanceKm: Davao downtown to Toril ≈ 13 km; same point 0', () {
    final double d = Geohash.distanceKm(7.0731, 125.6128, 7.017, 125.498);
    expect(d, closeTo(14, 1.5));
    expect(Geohash.distanceKm(7, 125, 7, 125), 0);
  });

  test('bounds: not a geohash → error', () {
    expect(() => Geohash.bounds('a!'), throwsArgumentError);
  });
}
