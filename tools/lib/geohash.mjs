// Geohash encode, the same algorithm as app/lib/utils/geohash.dart, so the
// app's prefix queries find what the scripts write.
const BASE32 = '0123456789bcdefghjkmnpqrstuvwxyz';

export function encodeGeohash(lat, lng, precision = 9) {
  let latMin = -90, latMax = 90, lngMin = -180, lngMax = 180;
  let out = '';
  let even = true;
  let bit = 0;
  let ch = 0;
  while (out.length < precision) {
    if (even) {
      const mid = (lngMin + lngMax) / 2;
      if (lng >= mid) { ch = (ch << 1) | 1; lngMin = mid; } else { ch <<= 1; lngMax = mid; }
    } else {
      const mid = (latMin + latMax) / 2;
      if (lat >= mid) { ch = (ch << 1) | 1; latMin = mid; } else { ch <<= 1; latMax = mid; }
    }
    even = !even;
    if (++bit === 5) {
      out += BASE32[ch];
      bit = 0;
      ch = 0;
    }
  }
  return out;
}

/** Rough box around the Philippines: imports keep only places inside it. */
export function inPhilippines(lat, lng) {
  return lat >= 4.2 && lat <= 21.4 && lng >= 116.0 && lng <= 127.0;
}
