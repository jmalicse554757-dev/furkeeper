import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository_fake.dart';
import 'package:furkeeper/data/repositories/location/location_repository.dart';
import 'package:furkeeper/ui/clinics/vet_map_viewmodel.dart';

import '../../helpers/fake_local_prefs.dart';
import '../../helpers/fake_location_service.dart';

// M6 edge cases for SOS (BR-22: Open 24/7 only, verified first).
//
// Already covered by vet_map_viewmodel_test.dart, not repeated here: the
// first-open location flow, the filter chips and counts, the name search,
// the basic SOS order, the No clinics texts, Use my location and retry.

Clinic _c(
  String id, {
  required double lat,
  double lng = 125.6128,
  bool open247 = false,
  bool verified = false,
}) => Clinic(
  id: id,
  name: 'Clinic $id',
  kind: ClinicKind.vet,
  source: verified ? ClinicSource.admin : ClinicSource.osm,
  lat: lat,
  lng: lng,
  open247: open247,
  verified: verified,
  species: const ['dog', 'cat'],
);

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
    location = FakeLocationService();
    prefs = FakeLocalPrefsService();
    prefs.values[LocationRepository.explainerKey] = true;
  });

  test('a closed verified clinic never shows in SOS', () async {
    clinics = ClinicRepositoryFake(
      clinics: [
        _c('open-unverified', lat: 7.08, open247: true),
        // Verified but closes at night, nearer than the open one.
        _c('closed-verified', lat: 7.074, verified: true),
      ],
    );
    final VetMapViewModel vm = make();
    await vm.start();
    vm.applySos();
    expect(vm.visible.map((h) => h.clinic.id), ['open-unverified']);
  });

  test('SOS with no 24/7 clinic: empty with the SOS message', () async {
    clinics = ClinicRepositoryFake(
      clinics: [_c('day', lat: 7.08, verified: true)],
    );
    final VetMapViewModel vm = make();
    await vm.start();
    vm.applySos();
    expect(vm.visible, isEmpty);
    expect(vm.emptyText, 'No 24/7 clinic near you yet. Try removing a filter.');
  });

  test('SOS + a name that matches nothing keeps the SOS message', () async {
    clinics = ClinicRepositoryFake(
      clinics: [_c('open', lat: 7.08, open247: true)],
    );
    final VetMapViewModel vm = make();
    await vm.start();
    vm.applySos();
    vm.setQuery('zzz');
    expect(vm.visible, isEmpty);
    expect(vm.emptyText, contains('No 24/7 clinic near you yet'));
  });

  test(
    'SOS: verified first even when it is the farthest open clinic',
    () async {
      clinics = ClinicRepositoryFake(
        clinics: [
          _c('near', lat: 7.0735, open247: true),
          _c('middle', lat: 7.076, open247: true),
          _c('far', lat: 7.12, open247: true, verified: true),
        ],
      );
      final VetMapViewModel vm = make();
      await vm.start();
      vm.applySos();
      expect(vm.visible.map((h) => h.clinic.id), ['far', 'near', 'middle']);
    },
  );

  test('SOS with two verified open clinics keeps them by distance', () async {
    clinics = ClinicRepositoryFake(
      clinics: [
        _c('v-far', lat: 7.10, open247: true, verified: true),
        _c('open', lat: 7.074, open247: true),
        _c('v-near', lat: 7.0745, open247: true, verified: true),
      ],
    );
    final VetMapViewModel vm = make();
    await vm.start();
    vm.applySos();
    expect(vm.visible.map((h) => h.clinic.id), ['v-near', 'v-far', 'open']);
  });

  test('without SOS the list is pure distance, verified or not', () async {
    clinics = ClinicRepositoryFake(
      clinics: [
        _c('v-far', lat: 7.10, open247: true, verified: true),
        _c('near', lat: 7.074),
      ],
    );
    final VetMapViewModel vm = make();
    await vm.start();
    expect(vm.visible.map((h) => h.clinic.id), ['near', 'v-far']);
  });

  test('leaving Open 24/7 turns SOS off; Clear filters too', () async {
    clinics = ClinicRepositoryFake(
      clinics: [_c('open', lat: 7.08, open247: true), _c('shop', lat: 7.09)],
    );
    final VetMapViewModel vm = make();
    await vm.start();
    vm.applySos();
    vm.setFilter(ClinicFilter.petShops);
    expect(vm.sos, isFalse);
    expect(vm.filter, ClinicFilter.petShops);
    vm.applySos();
    vm.clearFilters();
    expect(vm.sos, isFalse);
    expect(vm.filter, ClinicFilter.all);
    expect(vm.query, isEmpty);
  });
}
