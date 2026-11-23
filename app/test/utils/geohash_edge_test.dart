import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/geohash.dart';

double _haversineKm(double lat1, double lng1, double lat2, double lng2) {
  const double earthRadiusKm = 6371;
  double radians(double degrees) => degrees * math.pi / 180;

  final double dLat = radians(lat2 - lat1);
  final double dLng = radians(lng2 - lng1);
  final double sinHalfLat = math.sin(dLat / 2);
  final double sinHalfLng = math.sin(dLng / 2);
  final double a =
      sinHalfLat * sinHalfLat +
      math.cos(radians(lat1)) *
          math.cos(radians(lat2)) *
          sinHalfLng *
          sinHalfLng;
  return 2 * earthRadiusKm * math.asin(math.min(1, math.sqrt(a)));
}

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

  test('Davao City Hall to SM Lanang distance matches Haversine within 1%', () {
    const double cityHallLat = 7.0647;
    const double cityHallLng = 125.6088;
    const double smLanangLat = 7.0995;
    const double smLanangLng = 125.6311;

    final double expected = _haversineKm(
      cityHallLat,
      cityHallLng,
      smLanangLat,
      smLanangLng,
    );
    final double actual = Geohash.distanceKm(
      cityHallLat,
      cityHallLng,
      smLanangLat,
      smLanangLng,
    );

    // The fixed points are about 4.6 km apart.
    expect((actual - expected).abs(), lessThanOrEqualTo(expected * 0.01));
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
