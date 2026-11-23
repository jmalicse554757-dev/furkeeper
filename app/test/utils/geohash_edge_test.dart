import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/geohash.dart';

void main() {
  test('encode and decoded bounds round-trip through the cell centre', () {
    for (final (double lat, double lng) in [
      (7.0731, 125.6128),
      (-33.8688, 151.2093),
      (0, 0),
    ]) {
      final String hash = Geohash.encode(lat, lng, precision: 8);
      final (double south, double west, double north, double east) =
          Geohash.bounds(hash);
      expect(lat, inInclusiveRange(south, north));
      expect(lng, inInclusiveRange(west, east));

      final double decodedLat = (south + north) / 2;
      final double decodedLng = (west + east) / 2;
      expect(Geohash.encode(decodedLat, decodedLng, precision: 8), hash);
    }
  });

  test('returns the eight cells across each edge and corner', () {
    const int precision = 5;
    final String hash = Geohash.encode(7.0731, 125.6128, precision: precision);
    final (double south, double west, double north, double east) =
        Geohash.bounds(hash);
    final double centerLat = (south + north) / 2;
    final double centerLng = (west + east) / 2;
    final List<String> expected = [];

    for (final int dy in [-1, 0, 1]) {
      for (final int dx in [-1, 0, 1]) {
        expected.add(
          Geohash.encode(
            centerLat + dy * (north - south),
            centerLng + dx * (east - west),
            precision: precision,
          ),
        );
      }
    }

    final List<String> actual = Geohash.withNeighbours(hash);
    expect(actual, hasLength(9));
    expect(actual.toSet(), hasLength(9));
    expect(actual.toSet(), equals(expected.toSet()));
    expect(actual, contains(hash));
  });

  test('Davao City Hall to SM Lanang is about 4.6 km (within 5%)', () {
    // A fixed value, not the same formula again: dLat 0.0348° ≈ 3.87 km,
    // dLng 0.0223° × cos 7° ≈ 2.46 km → √(3.87² + 2.46²) ≈ 4.59 km.
    final double km = Geohash.distanceKm(7.0647, 125.6088, 7.0995, 125.6311);
    expect(km, closeTo(4.59, 4.59 * 0.05));
  });

  test('encodes the latitude and longitude limits', () {
    for (final double lat in [-90, 90]) {
      for (final double lng in [-180, 180]) {
        final String hash = Geohash.encode(lat, lng, precision: 9);
        final (double south, double west, double north, double east) =
            Geohash.bounds(hash);
        expect(lat, inInclusiveRange(south, north));
        expect(lng, inInclusiveRange(west, east));
      }
    }
  });
}
