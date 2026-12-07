import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository_fake.dart';
import 'package:furkeeper/data/repositories/location/location_repository.dart';
import 'package:furkeeper/data/services/location_service.dart';
import 'package:furkeeper/ui/clinics/vet_map_viewmodel.dart';
import 'package:furkeeper/utils/ph_places.dart';

import '../../helpers/fake_local_prefs.dart';
import '../../helpers/fake_location_service.dart';

Clinic _c(
  String id,
  double lat,
  double lng, {
  bool open247 = false,
  bool verified = false,
  ClinicKind kind = ClinicKind.vet,
  List<String> species = const ['dog', 'cat'],
  String? name,
}) => Clinic(
  id: id,
  name: name ?? 'Clinic $id',
  kind: kind,
  source: verified ? ClinicSource.admin : ClinicSource.osm,
  lat: lat,
  lng: lng,
  open247: open247,
  verified: verified,
  species: species,
);

/// Around downtown Davao (7.0731, 125.6128).
final List<Clinic> _davao = [
  _c('near', 7.0750, 125.6130, name: 'Happy Paws Vet'),
  _c('osm247', 7.0800, 125.6150, open247: true),
  _c('ver247', 7.0900, 125.6300, open247: true, verified: true),
  _c('exotic', 7.0700, 125.6200, species: ['dog', 'rabbit', 'bird']),
  _c('shop', 7.0740, 125.6140, kind: ClinicKind.petshop),
];

Future<void> _settle() async {
  for (int i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late ClinicRepositoryFake clinics;
  late FakeLocationService location;
  late FakeLocalPrefsService prefs;

  VetMapViewModel make() {
    final VetMapViewModel vm = VetMapViewModel(
      clinics: clinics,
      location: LocationRepository(service: location, prefs: prefs),
    );
    addTearDown(vm.dispose);
    return vm;
  }

  setUp(() {
    clinics = ClinicRepositoryFake(clinics: _davao);
    location = FakeLocationService();
    prefs = FakeLocalPrefsService();
  });

  group('start', () {
    test('location allowed: searches near the phone (blue dot)', () async {
      location
        ..now = LocationAccess.granted
        ..position = (7.0760, 125.6140);
      final VetMapViewModel vm = make();
      await vm.start();
      expect(vm.nearMe, isTrue);
      expect(vm.centreLabel, 'Near you');
      expect(clinics.lastCentre, (7.0760, 125.6140));
      expect(vm.takeExplainerRequest(), isFalse);
      expect(vm.visible.first.clinic.id, 'near'); // ~155 m
    });

    test(
      'first time, not allowed: asks for screen 16 once; Davao meanwhile',
      () async {
        final VetMapViewModel vm = make();
        await vm.start();
        expect(vm.takeExplainerRequest(), isTrue);
        expect(vm.takeExplainerRequest(), isFalse);
        expect(vm.nearMe, isFalse);
        expect(vm.centreLabel, defaultPlace.label);
        expect(clinics.lastCentre, (defaultPlace.lat, defaultPlace.lng));
      },
    );

    test('explainer already shown: place list, no question', () async {
      prefs.values[LocationRepository.explainerKey] = true;
      final VetMapViewModel vm = make();
      await vm.start();
      expect(vm.takeExplainerRequest(), isFalse);
      expect(vm.loading, isFalse);
      expect(vm.visible, hasLength(5));
    });

    test('after screen 16 allowed it: the phone location', () async {
      final VetMapViewModel vm = make();
      await vm.start();
      location.now = LocationAccess.granted;
      await vm.afterExplainer();
      expect(vm.nearMe, isTrue);
    });
  });

  group('filters and search (page 11)', () {
    late VetMapViewModel vm;

    setUp(() async {
      prefs.values[LocationRepository.explainerKey] = true;
      vm = make();
      await vm.start();
    });

    test('Open 24/7, Exotics, Pet shops; counts and titles', () {
      vm.setFilter(ClinicFilter.open247);
      expect(vm.visible.map((h) => h.clinic.id), ['osm247', 'ver247']);
      expect(vm.countText, '2 clinics');
      vm.setFilter(ClinicFilter.exotics);
      expect(vm.visible.single.clinic.id, 'exotic');
      expect(vm.countText, '1 clinic');
      vm.setFilter(ClinicFilter.petShops);
      expect(vm.visible.single.clinic.id, 'shop');
      expect(vm.listTitle, 'Pet shops nearby');
      expect(vm.countText, '1 shop');
    });

    test('search by name, any case; Clear filters resets', () {
      vm.setQuery('happy');
      expect(vm.visible.single.clinic.id, 'near');
      vm.setQuery('zzz');
      expect(vm.visible, isEmpty);
      expect(vm.emptyText, contains('Nothing matches "zzz"'));
      vm.clearFilters();
      expect(vm.visible, hasLength(5));
    });

    test('BR-22 SOS: 24/7 only, verified first, then distance', () {
      vm.applySos();
      expect(vm.sos, isTrue);
      expect(vm.filter, ClinicFilter.open247);
      expect(vm.visible.map((h) => h.clinic.id), ['ver247', 'osm247']);
      vm.setFilter(ClinicFilter.all);
      expect(vm.sos, isFalse);
    });

    test('No clinics (18) texts by filter', () async {
      final VetMapViewModel few = VetMapViewModel(
        clinics: ClinicRepositoryFake(clinics: [_davao.first]),
        location: LocationRepository(service: location, prefs: prefs),
      );
      addTearDown(few.dispose);
      await few.start();
      few.setFilter(ClinicFilter.open247);
      expect(few.visible, isEmpty);
      expect(
        few.emptyText,
        'No 24/7 clinic near you yet. Try removing a filter.',
      );
      few.setFilter(ClinicFilter.exotics);
      expect(few.emptyText, contains('exotic pets'));
      few.setFilter(ClinicFilter.petShops);
      expect(few.emptyText, contains('pet shop'));
    });
  });

  test('nothing within 10 km of a place: "Try another area"', () async {
    prefs.values[LocationRepository.explainerKey] = true;
    final VetMapViewModel vm = make();
    await vm.start();
    await vm.choosePlace(phPlaces.firstWhere((p) => p.name == 'Baguio City'));
    expect(vm.visible, isEmpty);
    expect(vm.centreLabel, 'Baguio City, Benguet');
    expect(vm.emptyText, contains('Baguio City, Benguet'));
  });

  group('Use my location', () {
    late VetMapViewModel vm;

    setUp(() async {
      prefs.values[LocationRepository.explainerKey] = true;
      vm = make();
      await vm.start();
    });

    test('asks, then uses the phone location', () async {
      await vm.useMyLocation();
      expect(location.calls['request'], 1);
      expect(vm.nearMe, isTrue);
    });

    test('denied / blocked / location off: a note, the place stays', () async {
      location.afterRequest = LocationAccess.denied;
      await vm.useMyLocation();
      expect(vm.takeMessage(), 'No problem. Pick your area instead.');
      location
        ..now = LocationAccess.deniedForever
        ..afterRequest = LocationAccess.deniedForever;
      await vm.useMyLocation();
      expect(vm.takeMessage(), contains('Settings'));
      location.now = LocationAccess.serviceOff;
      await vm.useMyLocation();
      expect(vm.takeMessage(), contains('Location is off'));
      expect(vm.nearMe, isFalse);
    });

    test('allowed but no fix: a note', () async {
      location
        ..now = LocationAccess.granted
        ..position = null;
      await vm.useMyLocation();
      expect(vm.takeMessage(), contains("Couldn't find your location"));
    });
  });

  test('a read error shows its message; retry works', () async {
    prefs.values[LocationRepository.explainerKey] = true;
    clinics.failNext = ClinicError.offline;
    final VetMapViewModel vm = make();
    await vm.start();
    await _settle();
    expect(vm.error!.error, ClinicError.offline);
    await vm.retry();
    expect(vm.error, isNull);
    expect(vm.visible, isNotEmpty);
  });

  group('Search Google Maps (M8)', () {
    Future<VetMapViewModel> started() async {
      prefs.values[LocationRepository.explainerKey] = true;
      final VetMapViewModel vm = make();
      await vm.start();
      await _settle();
      return vm;
    }

    test('hidden while there are results', () async {
      final VetMapViewModel vm = await started();
      expect(vm.googleMapsQuery, isNull);
      expect(vm.googleMapsSearchUrl, isNull);
      vm.setQuery('happy');
      expect(vm.googleMapsQuery, isNull);
    });

    test('a search that finds nothing: the search text', () async {
      final VetMapViewModel vm = await started();
      vm.setQuery('  Bark & Co Clinic ');
      expect(vm.visible, isEmpty);
      expect(vm.googleMapsQuery, 'Bark & Co Clinic');
      final Uri url = vm.googleMapsSearchUrl!;
      expect(url.scheme, 'https');
      expect(url.host, 'www.google.com');
      expect(url.path, '/maps/search/');
      expect(url.queryParameters, {'api': '1', 'query': 'Bark & Co Clinic'});
      expect(url.toString(), contains('query=Bark+%26+Co+Clinic'));
    });

    test(
      'filters only (no search text): no button, Clear filters is the fix',
      () async {
        clinics = ClinicRepositoryFake(clinics: [_davao.first]);
        final VetMapViewModel vm = await started();
        vm.setFilter(ClinicFilter.open247);
        expect(vm.visible, isEmpty);
        expect(vm.googleMapsQuery, isNull);
      },
    );

    test('no clinics at all: vets in the area, or near me', () async {
      clinics = ClinicRepositoryFake();
      final VetMapViewModel vm = await started();
      expect(vm.googleMapsQuery, 'veterinary clinic ${defaultPlace.label}');
      vm.setFilter(ClinicFilter.petShops);
      expect(vm.googleMapsQuery, 'pet shop ${defaultPlace.label}');
      location
        ..now = LocationAccess.granted
        ..position = (7.0760, 125.6140);
      await vm.useMyLocation();
      expect(vm.googleMapsQuery, 'pet shop near me');
    });

    test('hidden while loading or on a read error', () async {
      clinics = ClinicRepositoryFake()..failNext = ClinicError.offline;
      final VetMapViewModel vm = await started();
      expect(vm.error, isNotNull);
      expect(vm.googleMapsQuery, isNull);
    });
  });
}
