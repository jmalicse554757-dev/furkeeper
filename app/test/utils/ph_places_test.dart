import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/ph_places.dart';

void main() {
  test('Davao City districts come first; default is downtown Davao', () {
    expect(phPlaces.first.region, 'Davao City');
    expect(defaultPlace.region, 'Davao City');
  });

  test('every place is inside the Philippines (no geocoding needed)', () {
    for (final PhPlace p in phPlaces) {
      expect(p.lat, inInclusiveRange(4.5, 21.5), reason: p.label);
      expect(p.lng, inInclusiveRange(116, 127), reason: p.label);
    }
  });

  test('names are unique', () {
    expect(phPlaces.map((p) => p.label).toSet(), hasLength(phPlaces.length));
  });

  test('search by name or region, any case', () {
    expect(searchPlaces('talomo').single.name, 'Talomo');
    expect(searchPlaces('metro manila').length, greaterThan(5));
    expect(searchPlaces(''), phPlaces);
    expect(searchPlaces('zzz'), isEmpty);
  });
}
