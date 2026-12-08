import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/ui/clinics/widgets/pin_clusters.dart';

ClinicHit _hit(String id, double lat, double lng, {double km = 1}) => ClinicHit(
  Clinic(
    id: id,
    name: id,
    kind: ClinicKind.vet,
    source: ClinicSource.osm,
    lat: lat,
    lng: lng,
  ),
  km,
);

/// Screen distance (dp) between two clinics at [zoom].
double _dp(ClinicHit a, ClinicHit b, double zoom) {
  const Crs crs = Epsg3857();
  return (crs.latLngToOffset(LatLng(a.clinic.lat, a.clinic.lng), zoom) -
          crs.latLngToOffset(LatLng(b.clinic.lat, b.clinic.lng), zoom))
      .distance;
}

void main() {
  // ~111 m apart (0.001° lat): ~13 dp at zoom 14, ~211 dp at zoom 18.
  final ClinicHit a = _hit('a', 7.0700, 125.6100);
  final ClinicHit b = _hit('b', 7.0710, 125.6100);
  // ~5.5 km away: far apart at zoom 14.
  final ClinicHit far = _hit('far', 7.1200, 125.6100, km: 6);

  test('nothing in, nothing out', () {
    expect(groupPins(const [], 14), isEmpty);
  });

  test('close pins merge; far ones stay single', () {
    expect(_dp(a, b, 14), lessThan(pinClusterRadius));
    final List<PinGroup> g = groupPins([a, b, far], 14);
    expect(g, hasLength(2));
    expect(g.first.hits.map((h) => h.clinic.id), ['a', 'b']);
    expect(g.first.single, isFalse);
    expect(g.last.single, isTrue);
    expect(g.last.hits.single.clinic.id, 'far');
  });

  test('zooming in splits a group', () {
    expect(groupPins([a, b], 14), hasLength(1));
    expect(_dp(a, b, 17), greaterThan(pinClusterRadius));
    expect(groupPins([a, b], 17), hasLength(2));
  });

  test('zooming out merges more', () {
    expect(groupPins([a, b, far], 14), hasLength(2));
    expect(groupPins([a, b, far], 9), hasLength(1));
  });

  test('just under 48 dp merges, just over does not', () {
    final ClinicHit c = _hit('c', 7.0700, 125.6100);
    const double zoom = 15;
    // Find two longitudes 47 dp and 49 dp east of c.
    const Crs crs = Epsg3857();
    final double x0 = crs.latLngToOffset(const LatLng(7.07, 125.61), zoom).dx;
    double lngAt(double dp) {
      double lo = 125.61;
      double hi = 125.7;
      for (int i = 0; i < 60; i++) {
        final double mid = (lo + hi) / 2;
        final double x = crs.latLngToOffset(LatLng(7.07, mid), zoom).dx;
        if (x - x0 < dp) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      return lo;
    }

    expect(groupPins([c, _hit('n', 7.07, lngAt(47))], zoom), hasLength(1));
    expect(groupPins([c, _hit('n', 7.07, lngAt(49))], zoom), hasLength(2));
  });

  test('the same place twice is one group until the most zoom', () {
    final ClinicHit twin = _hit('twin', 7.0700, 125.6100);
    expect(groupPins([a, twin], 17.9), hasLength(1));
    // At the map's most zoom nothing groups (zooming can't split them).
    expect(groupPins([a, twin], pinClusterMaxZoom), hasLength(2));
  });

  test('list order is kept: nearest first leads its group', () {
    final List<PinGroup> g = groupPins([b, a], 14);
    expect(g.single.hits.map((h) => h.clinic.id), ['b', 'a']);
  });

  test('a group is centred between its clinics; points are all of them', () {
    final PinGroup g = groupPins([a, b], 14).single;
    expect(g.centre.latitude, closeTo(7.0705, 1e-9));
    expect(g.centre.longitude, closeTo(125.61, 1e-9));
    expect(g.points, hasLength(2));
    final PinGroup one = groupPins([far], 14).single;
    expect(one.centre, const LatLng(7.12, 125.61));
  });

  test('panning does not change groups (only zoom does)', () {
    // Same shape moved 0.3° east: same grouping.
    final List<ClinicHit> moved = [
      for (final ClinicHit h in [a, b, far])
        _hit(h.clinic.id, h.clinic.lat, h.clinic.lng + 0.3),
    ];
    List<List<String>> ids(List<PinGroup> g) => [
      for (final PinGroup p in g) [for (final h in p.hits) h.clinic.id],
    ];
    expect(ids(groupPins(moved, 14)), ids(groupPins([a, b, far], 14)));
  });

  test('a seed only pulls in pins near itself (no long chains)', () {
    // a-b 13 dp, b-c 13 dp... a chain of 6 at 0.001° steps, zoom 15
    // (~26 dp a step): each group holds pins within 48 dp of its first.
    final List<ClinicHit> chain = [
      for (int i = 0; i < 6; i++) _hit('p$i', 7.07 + i * 0.001, 125.61),
    ];
    final List<PinGroup> g = groupPins(chain, 15);
    expect(g.length, greaterThan(1));
    for (final PinGroup p in g) {
      for (final ClinicHit h in p.hits) {
        expect(_dp(p.hits.first, h, 15), lessThan(pinClusterRadius));
      }
    }
  });

  group('groupZoom (tap on a count circle)', () {
    const Size view = Size(393, 774);
    const EdgeInsets padding = EdgeInsets.only(top: 296, bottom: 385);
    // East-west neighbours ~110 m apart.
    final PinGroup ew = PinGroup([
      _hit('w', 7.07, 125.6095),
      _hit('e', 7.07, 125.6105),
    ]);

    double spreadAt(PinGroup g, double z) => _dp(g.hits[0], g.hits[1], z);

    test('at least one step in, and the pins split', () {
      final double z = groupZoom(ew, zoom: 14, view: view, padding: padding);
      expect(z, greaterThanOrEqualTo(15));
      expect(spreadAt(ew, z), greaterThanOrEqualTo(pinClusterRadius));
      expect(groupPins(ew.hits, z), hasLength(2));
    });

    test('with room, the whole group (plus half a pin) fits the band', () {
      final double z = groupZoom(ew, zoom: 14, view: view, padding: padding);
      final double bandW = view.width - padding.horizontal - 2 * 28;
      expect(spreadAt(ew, z), lessThanOrEqualTo(bandW + 0.5));
    });

    test('never past the most zoom', () {
      final PinGroup same = PinGroup([
        _hit('a', 7.07, 125.61),
        _hit('b', 7.07, 125.61),
      ]);
      expect(
        groupZoom(same, zoom: 17.5, view: view, padding: padding),
        pinClusterMaxZoom,
      );
    });

    test('a short band still splits a tall group', () {
      final PinGroup ns = PinGroup([
        _hit('s', 7.0695, 125.61),
        _hit('n', 7.0705, 125.61),
      ]);
      const EdgeInsets tight = EdgeInsets.only(top: 400, bottom: 330);
      final double z = groupZoom(ns, zoom: 14, view: view, padding: tight);
      expect(groupPins(ns.hits, z), hasLength(2));
    });
  });
}
