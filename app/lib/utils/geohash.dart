import 'dart:math' as math;

/// Geohash for the nearby clinic search (M6). Our own small version:
/// geoflutterfire_plus needs cloud_firestore ^6 and we use ^7 (M6 plan).
abstract final class Geohash {
  static const String _base32 = '0123456789bcdefghjkmnpqrstuvwxyz';

  /// The geohash of [lat], [lng] with [precision] characters.
  static String encode(double lat, double lng, {int precision = 9}) {
    double latMin = -90, latMax = 90, lngMin = -180, lngMax = 180;
    final StringBuffer out = StringBuffer();
    bool evenBit = true;
    int bit = 0;
    int ch = 0;
    while (out.length < precision) {
      if (evenBit) {
        final double mid = (lngMin + lngMax) / 2;
        if (lng >= mid) {
          ch = (ch << 1) | 1;
          lngMin = mid;
        } else {
          ch = ch << 1;
          lngMax = mid;
        }
      } else {
        final double mid = (latMin + latMax) / 2;
        if (lat >= mid) {
          ch = (ch << 1) | 1;
          latMin = mid;
        } else {
          ch = ch << 1;
          latMax = mid;
        }
      }
      evenBit = !evenBit;
      if (++bit == 5) {
        out.write(_base32[ch]);
        bit = 0;
        ch = 0;
      }
    }
    return out.toString();
  }

  /// The box a geohash covers: (south, west, north, east).
  static (double, double, double, double) bounds(String hash) {
    double latMin = -90, latMax = 90, lngMin = -180, lngMax = 180;
    bool evenBit = true;
    for (final int code in hash.codeUnits) {
      final int idx = _base32.indexOf(String.fromCharCode(code));
      if (idx < 0) throw ArgumentError.value(hash, 'hash', 'not a geohash');
      for (int n = 4; n >= 0; n--) {
        final int bitN = (idx >> n) & 1;
        if (evenBit) {
          final double mid = (lngMin + lngMax) / 2;
          if (bitN == 1) {
            lngMin = mid;
          } else {
            lngMax = mid;
          }
        } else {
          final double mid = (latMin + latMax) / 2;
          if (bitN == 1) {
            latMin = mid;
          } else {
            latMax = mid;
          }
        }
        evenBit = !evenBit;
      }
    }
    return (latMin, lngMin, latMax, lngMax);
  }

  /// [hash] and its 8 neighbours (no duplicates), same precision.
  static List<String> withNeighbours(String hash) {
    final (double s, double w, double n, double e) = bounds(hash);
    final double dLat = n - s;
    final double dLng = e - w;
    final double cLat = (s + n) / 2;
    final double cLng = (w + e) / 2;
    final List<String> out = [];
    for (final int dy in [-1, 0, 1]) {
      for (final int dx in [-1, 0, 1]) {
        final double lat = (cLat + dy * dLat).clamp(-89.999999, 89.999999);
        double lng = cLng + dx * dLng;
        if (lng > 180) lng -= 360;
        if (lng < -180) lng += 360;
        final String h = encode(lat, lng, precision: hash.length);
        if (!out.contains(h)) out.add(h);
      }
    }
    return out;
  }

  /// How far from any point the 9 cells of [withNeighbours] always reach,
  /// at latitude [lat]: one cell's height or width, whichever is smaller
  /// (cells get narrower away from the equator). Precision 5 at Davao
  /// (7° N) ≈ 4.85 km, Manila (14.6° N) ≈ 4.73 km.
  static double reachKm(double lat, int precision) {
    final int bits = 5 * precision;
    final int lngBits = (bits + 1) ~/ 2;
    final int latBits = bits ~/ 2;
    const double kmPerDegree = 6371.0088 * math.pi / 180;
    final double heightKm = 180 / (1 << latBits) * kmPerDegree;
    final double widthKm =
        360 / (1 << lngBits) * kmPerDegree * math.cos(lat * math.pi / 180);
    return math.min(heightKm, widthKm);
  }

  /// Great-circle distance in km (haversine).
  static double distanceKm(double lat1, double lng1, double lat2, double lng2) {
    const double r = 6371.0088;
    double rad(double d) => d * math.pi / 180;
    final double dLat = rad(lat2 - lat1);
    final double dLng = rad(lng2 - lng1);
    final double a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * r * math.asin(math.min(1, math.sqrt(a)));
  }
}
