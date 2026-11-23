import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/ph_places.dart';

void main() {
  test('every place has a non-empty name', () {
    for (final PhPlace place in phPlaces) {
      expect(place.name.trim(), isNotEmpty, reason: place.label);
    }
  });

  test('place names are unique', () {
    final List<String> names = phPlaces.map((place) => place.name).toList();
    expect(names.toSet(), hasLength(names.length));
  });

  // "Inside the Philippines" is already in ph_places_test.dart.

  test('Davao City districts are inside the Davao City bounds', () {
    final List<PhPlace> districts = phPlaces
        .where((place) => place.region == 'Davao City')
        .toList();

    expect(districts, isNotEmpty);
    for (final PhPlace district in districts) {
      expect(district.lat, inInclusiveRange(6.9, 7.6), reason: district.label);
      expect(
        district.lng,
        inInclusiveRange(125.2, 125.7),
        reason: district.label,
      );
    }
  });
}
