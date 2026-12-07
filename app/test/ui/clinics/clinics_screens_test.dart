import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository_fake.dart';
import 'package:furkeeper/data/services/location_service.dart';
import 'package:furkeeper/ui/clinics/allow_location_screen.dart';
import 'package:furkeeper/ui/clinics/clinic_details_screen.dart';
import 'package:furkeeper/ui/clinics/empty_clinics_view.dart';
import 'package:furkeeper/ui/clinics/vet_map_screen.dart';
import 'package:furkeeper/ui/clinics/widgets/clinic_map.dart';
import 'package:furkeeper/ui/clinics/widgets/clinic_pin.dart';

import '../../helpers/fake_export_service.dart';
import '../../helpers/fake_location_service.dart';
import '../../helpers/pump_app.dart';

final Clinic _verified = Clinic(
  id: 'Clin1aaaaaaaaaaaaaaa',
  name: 'Sample Animal Hospital',
  kind: ClinicKind.vet,
  source: ClinicSource.admin,
  lat: 7.0750,
  lng: 125.6130,
  address: 'Street, Davao City',
  landmark: 'the mall',
  phone: '(082) 000 0000',
  open247: true,
  species: const ['dog', 'cat', 'rabbit', 'bird'],
  verified: true,
  lastChecked: DateTime.now().subtract(const Duration(days: 10)),
);

const Clinic _osm = Clinic(
  id: 'Clin2bbbbbbbbbbbbbbb',
  name: 'Sample Vet Clinic',
  kind: ClinicKind.vet,
  source: ClinicSource.osm,
  lat: 7.0800,
  lng: 125.6200,
);

const Clinic _shop = Clinic(
  id: 'Clin3ccccccccccccccc',
  name: 'Sample Pet Shop',
  kind: ClinicKind.petshop,
  source: ClinicSource.osm,
  lat: 7.0740,
  lng: 125.6140,
);

void _phoneSize(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(1170, 2532)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<GoRouter> _vets(
  WidgetTester tester, {
  ClinicRepositoryFake? clinics,
  LocationService? location,
  bool explainerShown = true,
}) async {
  _phoneSize(tester);
  final GoRouter router = await pumpApp(
    tester,
    clinicRepository:
        clinics ?? ClinicRepositoryFake(clinics: [_verified, _osm, _shop]),
    locationService: location,
    locationExplainerShown: explainerShown,
  );
  router.goNamed(AppRouteNames.vets);
  await tester.pumpAndSettle();
  return router;
}

void main() {
  test('tiles are off in tests; the map credit is OSM', () {
    expect(MapTiles.enabled, isFalse);
    expect(MapTiles.credit, 'OpenStreetMap contributors');
    expect(MapTiles.userAgentPackage, 'com.joshuamalicse.furkeeper');
  });

  group('Vet map (9, page 11)', () {
    testWidgets('search, chips, area, list with badges, OSM credit', (
      tester,
    ) async {
      await _vets(tester);
      expect(find.text(VetMapScreen.searchHint), findsOneWidget);
      for (final String chip in ['All', 'Open 24/7', 'Exotics', 'Pet shops']) {
        expect(find.bySemanticsLabel(chip), findsWidgets);
      }
      expect(
        find.textContaining('Poblacion (downtown), Davao City'),
        findsOneWidget,
      );
      expect(find.text('Nearby vets'), findsOneWidget);
      expect(find.text('3 clinics'), findsOneWidget);
      expect(find.text('Sample Animal Hospital'), findsOneWidget);
      expect(find.text('Open 24/7'), findsWidgets);
      // M3: only verified clinics get a badge; no "Not verified" in the list.
      expect(find.text('Verified ✓'), findsOneWidget);
      expect(find.text('Not verified'), findsNothing);
      expect(find.textContaining('open 24/7'), findsOneWidget);
      // M2: the map key under the chips.
      expect(find.byType(MapLegend), findsOneWidget);
      expect(find.bySemanticsLabel(MapLegend.label), findsOneWidget);
      expect(find.byTooltip(VetMapScreen.myLocationLabel), findsOneWidget);
      // BR-45: the credit is on screen, not under the list sheet.
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      expect(find.byType(MapCredit).hitTestable(), findsOneWidget);
    });

    testWidgets('Open 24/7 filter, then No clinics with Clear filters', (
      tester,
    ) async {
      await _vets(tester, clinics: ClinicRepositoryFake(clinics: [_osm]));
      await tester.tap(find.bySemanticsLabel('Open 24/7').first);
      await tester.pumpAndSettle();
      expect(find.text(EmptyClinicsView.title(null)), findsOneWidget);
      expect(find.text(EmptyClinicsView.suggestLabel), findsOneWidget);
      await tester.ensureVisible(find.text('Clear filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(find.text('Sample Vet Clinic'), findsOneWidget);
    });

    testWidgets('the area pill opens the place list (no geocoding)', (
      tester,
    ) async {
      final ClinicRepositoryFake clinics = ClinicRepositoryFake();
      await _vets(tester, clinics: clinics);
      await tester.tap(find.bySemanticsLabel(RegExp('^Area: ')));
      await tester.pumpAndSettle();
      expect(find.text('Choose your area'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'talomo');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Talomo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Talomo, Davao City'), findsWidgets);
      expect(clinics.lastCentre, (7.0450, 125.5750));
    });

    testWidgets('a row opens Clinic details with the distance', (tester) async {
      await _vets(tester);
      await tester.tap(find.text('Sample Animal Hospital'));
      await tester.pumpAndSettle();
      expect(find.byType(ClinicDetailsScreen), findsOneWidget);
      expect(find.textContaining('Veterinary clinic · '), findsOneWidget);
      expect(find.textContaining(' away'), findsOneWidget);
    });

    testWidgets('first visit: screen 16; Not now → back on the map', (
      tester,
    ) async {
      await _vets(tester, explainerShown: false);
      expect(find.text(AllowLocationScreen.title), findsOneWidget);
      expect(find.text(AllowLocationScreen.body), findsOneWidget);
      await tester.tap(find.text(AllowLocationScreen.laterLabel));
      await tester.pumpAndSettle();
      expect(find.byType(VetMapScreen), findsOneWidget);
      expect(find.byType(AllowLocationScreen), findsNothing);
    });

    testWidgets('screen 16: Use my location → system dialog → near you', (
      tester,
    ) async {
      // Far from the starting place (downtown Davao): the map must move.
      final FakeLocationService location = FakeLocationService(
        position: (14.5995, 120.9842),
      );
      await _vets(tester, explainerShown: false, location: location);
      await tester.tap(find.text(AllowLocationScreen.useLabel));
      await tester.pumpAndSettle();
      expect(location.calls['request'], 1);
      expect(find.textContaining('Near you'), findsOneWidget);
      // The blue dot is in the open part of the map: below the search box,
      // above the OSM credit and the list sheet (found on the emulator).
      final Finder dot = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'You are here',
      );
      expect(dot, findsOneWidget);
      final Offset c = tester.getCenter(dot);
      expect(c.dx, closeTo(tester.view.physicalSize.width / 3 / 2, 1));
      expect(
        c.dy,
        greaterThan(tester.getBottomLeft(find.byType(TextField)).dy),
      );
      expect(c.dy, lessThan(tester.getTopLeft(find.byType(MapCredit)).dy));
    });

    testWidgets('location already allowed: the map moves to the phone', (
      tester,
    ) async {
      // Found on the emulator: the first update already had the new centre
      // and the map stayed on the starting place.
      await _vets(
        tester,
        location: FakeLocationService(
          now: LocationAccess.granted,
          position: (14.5995, 120.9842),
        ),
      );
      expect(find.textContaining('Near you'), findsOneWidget);
      final Finder dot = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'You are here',
      );
      expect(dot, findsOneWidget);
      final Offset c = tester.getCenter(dot);
      expect(c.dx, closeTo(tester.view.physicalSize.width / 3 / 2, 1));
      expect(
        c.dy,
        greaterThan(tester.getBottomLeft(find.byType(TextField)).dy),
      );
      expect(c.dy, lessThan(tester.getTopLeft(find.byType(MapCredit)).dy));
    });

    testWidgets('M4: the red SOS · 24/7 pill turns on Open 24/7 (BR-22)', (
      tester,
    ) async {
      await _vets(
        tester,
        clinics: ClinicRepositoryFake(clinics: [_osm, _verified]),
      );
      expect(find.text('2 clinics'), findsOneWidget);
      final Finder sos = find.bySemanticsLabel(VetMapScreen.sosLabel);
      expect(sos, findsOneWidget);
      expect(find.text(VetMapScreen.sosText), findsOneWidget);
      expect(tester.getSize(sos).height, greaterThanOrEqualTo(48));
      final Material pill = tester.widget<Material>(
        find
            .ancestor(
              of: find.text(VetMapScreen.sosText),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(pill.color, AppColors.red);
      // The "Open 24/7" chip stays.
      expect(find.bySemanticsLabel('Open 24/7'), findsOneWidget);
      await tester.tap(sos);
      await tester.pumpAndSettle();
      expect(find.text('1 clinic'), findsOneWidget);
      expect(find.text('Sample Vet Clinic'), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Open 24/7')),
        matchesSemantics(
          label: 'Open 24/7',
          isButton: true,
          isSelected: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
          hasSelectedState: true,
        ),
      );
    });

    testWidgets('M1/M2: close pins share a count circle; far ones are pins', (
      tester,
    ) async {
      // _verified and _shop are ~150 m apart: one circle at zoom 14.
      await _vets(tester);
      expect(find.bySemanticsLabel('2 places here. Zoom in'), findsOneWidget);
      expect(find.byType(ClusterPin), findsOneWidget);
      expect(find.byType(ClinicPin), findsWidgets);
      expect(find.bySemanticsLabel('Sample Vet Clinic'), findsOneWidget);
      // No black "24/7" bubble on the map any more.
      expect(find.text('24/7'), findsNothing);
      // Tap the circle → zooms in until they split.
      await tester.tap(find.byType(ClusterPin));
      await tester.pumpAndSettle();
      // The groups follow 150 ms after the zoom stops (debounced).
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.byType(ClusterPin), findsNothing);
      expect(
        find.bySemanticsLabel('Sample Animal Hospital, open 24/7'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Sample Pet Shop, pet shop'),
        findsOneWidget,
      );
    });

    testWidgets('M8: a search that finds nothing offers Google Maps', (
      tester,
    ) async {
      await _vets(tester);
      expect(find.textContaining('Search Google Maps'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Bark Clinic');
      await tester.pumpAndSettle();
      final Finder google = find.text(
        EmptyClinicsView.googleLabel('Bark Clinic'),
      );
      await tester.ensureVisible(google);
      expect(google, findsOneWidget);
      expect(
        EmptyClinicsView.googleLabel('Bark Clinic'),
        "Search Google Maps for 'Bark Clinic'",
      );
    });

    testWidgets('M8: no clinics at all offers Google Maps for the area', (
      tester,
    ) async {
      await _vets(tester, clinics: ClinicRepositoryFake());
      final Finder google = find.textContaining('Search Google Maps for');
      await tester.ensureVisible(google);
      expect(google, findsOneWidget);
      expect(
        find.textContaining("'veterinary clinic Poblacion"),
        findsOneWidget,
      );
    });

    test('M8: long queries are shortened in the label', () {
      final String q = 'a' * 60;
      expect(
        EmptyClinicsView.googleLabel(q),
        "Search Google Maps for '${'a' * 39}…'",
      );
      expect(EmptyClinicsView.googleLabel('🐶' * 41), contains('…'));
    });

    testWidgets('SOS from Home: Open 24/7 on (BR-22)', (tester) async {
      _phoneSize(tester);
      await pumpApp(
        tester,
        clinicRepository: ClinicRepositoryFake(clinics: [_verified, _osm]),
      );
      await tester.tap(find.text('SOS').first);
      await tester.pumpAndSettle();
      expect(find.byType(VetMapScreen), findsOneWidget);
      expect(find.text('1 clinic'), findsOneWidget);
      expect(find.text('Sample Vet Clinic'), findsNothing);
    });
  });

  group('Clinic details (10, page 12)', () {
    Future<void> open(WidgetTester tester, Clinic clinic) async {
      _phoneSize(tester);
      final GoRouter router = await pumpApp(
        tester,
        clinicRepository: ClinicRepositoryFake(clinics: [clinic]),
      );
      router.pushNamed(
        AppRouteNames.clinicDetails,
        pathParameters: {AppRouteParams.clinicId: clinic.id},
      );
      await tester.pumpAndSettle();
    }

    testWidgets('verified 24/7: mini map, badges, actions, details, pets', (
      tester,
    ) async {
      await open(tester, _verified);
      // M6: a small map with the clinic pin and the OSM credit inside.
      expect(
        find.bySemanticsLabel(
          'Small map showing where Sample Animal Hospital is',
        ),
        findsOneWidget,
      );
      expect(find.byType(ClinicPin), findsOneWidget);
      expect(find.byType(MapCredit), findsOneWidget);
      expect(find.byIcon(Icons.local_hospital_rounded), findsNothing);
      expect(find.text('Open 24/7'), findsOneWidget);
      expect(find.text(ClinicDetailsScreen.verifiedLabel), findsOneWidget);
      expect(find.text(ClinicDetailsScreen.mayBeOutdated), findsNothing);
      expect(find.text(ClinicDetailsScreen.notCheckedLine), findsNothing);
      expect(find.text('Sample Animal Hospital'), findsOneWidget);
      // Directions · Call · Share, in that order; no Copy no.
      final List<double> xs = [
        for (final String a in ['Directions', 'Call', 'Share'])
          tester.getCenter(find.bySemanticsLabel(a)).dx,
      ];
      expect(xs, orderedEquals([...xs]..sort()));
      expect(find.bySemanticsLabel('Copy no.'), findsNothing);
      expect(find.text('Street, Davao City'), findsOneWidget);
      expect(find.text('Near the mall'), findsOneWidget);
      expect(find.text('Open 24 hours'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Rabbits'), 200);
      expect(find.text('Rabbits'), findsOneWidget);
      // M7: no "Open in OpenStreetMap" row.
      expect(find.textContaining('Open in OpenStreetMap'), findsNothing);
      await tester.scrollUntilVisible(
        find.text(ClinicDetailsScreen.osmCredit),
        200,
      );
      // One credit in the map, one at the bottom (BR-45).
      expect(find.text(ClinicDetailsScreen.osmCredit), findsWidgets);
    });

    testWidgets('M7: a clinic with an OSM id has no OpenStreetMap row', (
      tester,
    ) async {
      await open(tester, _osm.copyWith(osmId: 'n123'));
      await tester.scrollUntilVisible(
        find.text(ClinicDetailsScreen.reportLabel),
        200,
      );
      expect(find.textContaining('Open in OpenStreetMap'), findsNothing);
    });

    testWidgets('OSM clinic: one "not checked" line, no phone actions', (
      tester,
    ) async {
      await open(tester, _osm);
      expect(find.bySemanticsLabel('Call'), findsNothing);
      expect(find.bySemanticsLabel('Directions'), findsOneWidget);
      expect(find.bySemanticsLabel('Share'), findsOneWidget);
      // M6: one line; no Not verified / Hours not checked pills or rows.
      expect(find.text(ClinicDetailsScreen.notCheckedLine), findsOneWidget);
      expect(find.text('Not verified'), findsNothing);
      expect(find.text(ClinicDetailsScreen.hoursNotChecked), findsNothing);
      expect(find.text('Call before you go.'), findsNothing);
      expect(find.text(ClinicDetailsScreen.osmCredit), findsWidgets);
      expect(find.text('PETS THEY TREAT'), findsNothing);
    });

    testWidgets('verified with no hours: the Hours not checked row stays', (
      tester,
    ) async {
      await open(tester, _verified.copyWith(open247: false, hours: null));
      expect(find.text(ClinicDetailsScreen.hoursNotChecked), findsOneWidget);
      expect(find.text(ClinicDetailsScreen.notCheckedLine), findsNothing);
    });

    testWidgets('Share sends the name, address, phone and map link', (
      tester,
    ) async {
      _phoneSize(tester);
      final FakeFileShareService share = FakeFileShareService();
      final GoRouter router = await pumpApp(
        tester,
        clinicRepository: ClinicRepositoryFake(clinics: [_verified]),
        fileShareService: share,
      );
      router.pushNamed(
        AppRouteNames.clinicDetails,
        pathParameters: {AppRouteParams.clinicId: _verified.id},
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Share'));
      await tester.pumpAndSettle();
      expect(share.messages.single.subject, 'Sample Animal Hospital');
      expect(
        share.messages.single.text,
        'Sample Animal Hospital\n'
        'Street, Davao City\n'
        '(082) 000 0000\n'
        'https://www.google.com/maps/search/?api=1&query=7.075%2C125.613',
      );
      share.failNext = true;
      await tester.tap(find.bySemanticsLabel('Share'));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't open sharing on this phone."), findsOneWidget);
    });

    testWidgets('verified but not checked for 6+ months: May be outdated', (
      tester,
    ) async {
      await open(tester, _verified.copyWith(lastChecked: DateTime(2025, 1, 1)));
      expect(find.text(ClinicDetailsScreen.mayBeOutdated), findsOneWidget);
    });

    testWidgets('Report wrong info (BR-24): reason + note → thanks', (
      tester,
    ) async {
      _phoneSize(tester);
      final ClinicRepositoryFake clinics = ClinicRepositoryFake(
        clinics: [_osm],
      );
      final GoRouter router = await pumpApp(tester, clinicRepository: clinics);
      router.pushNamed(
        AppRouteNames.clinicDetails,
        pathParameters: {AppRouteParams.clinicId: _osm.id},
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(ClinicDetailsScreen.reportLabel));
      await tester.pumpAndSettle();
      expect(find.text('What is wrong?'), findsOneWidget);
      await tester.tap(find.text('Wrong phone number'));
      await tester.enterText(find.byType(TextField), 'They moved');
      await tester.pump();
      await tester.tap(find.text('Send report'));
      await tester.pumpAndSettle();
      expect(clinics.reports.single, '${_osm.id}|wrong_phone|They moved');
      expect(find.text('Thanks! We will check this clinic.'), findsOneWidget);
    });

    testWidgets('unknown clinic: says so', (tester) async {
      _phoneSize(tester);
      final GoRouter router = await pumpApp(
        tester,
        clinicRepository: ClinicRepositoryFake(clinics: [_osm]),
      );
      router.pushNamed(
        AppRouteNames.clinicDetails,
        pathParameters: {AppRouteParams.clinicId: 'missing'},
      );
      await tester.pumpAndSettle();
      expect(find.text(ClinicDetailsScreen.goneMessage), findsOneWidget);
    });
  });
}
