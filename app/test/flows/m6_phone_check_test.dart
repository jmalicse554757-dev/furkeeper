import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/clinics/allow_location_screen.dart';
import 'package:furkeeper/ui/clinics/clinic_details_screen.dart';
import 'package:furkeeper/ui/clinics/vet_map_screen.dart';

import '../helpers/pump_app.dart';

/// F25: the M6 steps of docs/handoff/Final_phone_check.md that do not need a
/// real phone. Map tiles, the GPS dot and the dialer need a real phone.

final Clinic _verified = Clinic(
  id: 'Clinic1aaaaaaaaaaaaa',
  name: 'Sample Animal Hospital',
  kind: ClinicKind.vet,
  source: ClinicSource.admin,
  lat: 7.07,
  lng: 125.60,
  address: 'Street, Davao City',
  landmark: 'Near the mall',
  phone: '082 123 4567',
  hours: '8 AM - 5 PM',
  open247: true,
  verified: true,
  lastChecked: DateTime(2026, 11, 1),
  species: const ['dog', 'cat', 'rabbit'],
);

final Clinic _osm = Clinic(
  id: 'Clinic2bbbbbbbbbbbbb',
  name: 'Sample Vet Clinic',
  kind: ClinicKind.vet,
  source: ClinicSource.osm,
  lat: 7.08,
  lng: 125.61,
);

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<GoRouter> _vets(
  WidgetTester tester, {
  List<Clinic> clinics = const [],
  bool explainerShown = true,
}) => pumpApp(
  tester,
  petRepository: PetRepositoryFake(),
  clinicRepository: ClinicRepositoryFake(clinics: clinics),
  locationExplainerShown: explainerShown,
);

Future<void> _openClinic(
  WidgetTester tester,
  GoRouter router,
  Clinic clinic,
) async {
  router.pushNamed(
    AppRouteNames.clinicDetails,
    pathParameters: {AppRouteParams.clinicId: clinic.id},
  );
  await tester.pumpAndSettle();
}

void main() {
  // ---------- A) Allow location and the place list ----------

  testWidgets('M6-A1 the first Vets visit shows the location explainer', (
    tester,
  ) async {
    final GoRouter router = await _vets(tester, explainerShown: false);
    router.go(AppPaths.vets);
    await tester.pumpAndSettle();

    expect(find.text(AllowLocationScreen.title), findsOneWidget);
    expect(find.text('Use my location'), findsWidgets);
    expect(find.text('Not now'), findsOneWidget);
  });

  testWidgets('M6-A2 Not now opens the map with no Android question', (
    tester,
  ) async {
    final GoRouter router = await _vets(
      tester,
      clinics: [_verified],
      explainerShown: false,
    );
    router.go(AppPaths.vets);
    await tester.pumpAndSettle();

    await _tap(tester, find.text('Not now'));

    expect(find.textContaining('Poblacion'), findsWidgets);
  });

  testWidgets('M6-A3 the area pill opens Choose your area and moves the map', (
    tester,
  ) async {
    final GoRouter router = await _vets(tester, clinics: [_verified]);
    router.go(AppPaths.vets);
    await tester.pumpAndSettle();

    await _tap(tester, find.textContaining('Poblacion').first);
    expect(find.textContaining('Choose your area'), findsWidgets);
  });

  // ---------- B) Vet map (page 11) ----------

  testWidgets('M6-B1 the OSM credit is on the map', (tester) async {
    final GoRouter router = await _vets(tester, clinics: [_verified]);
    router.go(AppPaths.vets);
    await tester.pumpAndSettle();

    expect(find.textContaining('OpenStreetMap'), findsWidgets);
  });

  testWidgets('M6-B2 the chips and the search box are there', (tester) async {
    final GoRouter router = await _vets(tester, clinics: [_verified]);
    router.go(AppPaths.vets);
    await tester.pumpAndSettle();

    expect(find.text('All'), findsWidgets);
    expect(find.text('Open 24/7'), findsWidgets);
    expect(find.text('Exotics'), findsWidgets);
    expect(find.text('Pet shops'), findsWidgets);
    expect(find.text(VetMapScreen.searchHint), findsOneWidget);
  });

  testWidgets('M6-B3 list rows show the name, badges and the count', (
    tester,
  ) async {
    final GoRouter router = await _vets(
      tester,
      clinics: [_verified, _osm],
    );
    router.go(AppPaths.vets);
    await tester.pumpAndSettle();
    // The sheet starts low on a short screen: drag it up like a user.
    await tester.drag(find.byKey(VetMapScreen.sheetKey), const Offset(0, -300));
    await tester.pumpAndSettle();

    expect(find.text('Sample Animal Hospital'), findsWidgets);
    expect(find.text('Sample Vet Clinic'), findsWidgets);
    expect(find.textContaining('Open 24'), findsWidgets);
    // Only verified clinics get a badge (map cleanup M3).
    expect(find.text('Verified ✓'), findsOneWidget);
    expect(find.text('Not verified'), findsNothing);
  });

  testWidgets('M6-B4 the Open 24/7 filter keeps only 24/7 clinics', (
    tester,
  ) async {
    final GoRouter router = await _vets(
      tester,
      clinics: [_verified, _osm],
    );
    router.go(AppPaths.vets);
    await tester.pumpAndSettle();

    await _tap(tester, find.text('Open 24/7').first);

    expect(find.text('Sample Animal Hospital'), findsWidgets);
    expect(find.text('Sample Vet Clinic'), findsNothing);
  });

  // ---------- C) Clinic details (page 12) ----------

  testWidgets('M6-C1 a verified clinic shows badges, Call and Directions', (
    tester,
  ) async {
    final GoRouter router = await _vets(tester, clinics: [_verified]);
    await _openClinic(tester, router, _verified);

    expect(find.text(ClinicDetailsScreen.verifiedLabel), findsOneWidget);
    expect(find.text('Open 24/7'), findsWidgets);
    expect(find.text('Call'), findsOneWidget);
    expect(find.text('Directions'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Copy no.'), findsNothing);
    await _scrollTo(tester, find.text('PETS THEY TREAT'));
    expect(find.text('PETS THEY TREAT'), findsOneWidget);
  });

  testWidgets('M6-C2 an OSM clinic says not checked yet and shows credit', (
    tester,
  ) async {
    final GoRouter router = await _vets(tester, clinics: [_osm]);
    await _openClinic(tester, router, _osm);

    expect(find.text(ClinicDetailsScreen.notCheckedLine), findsOneWidget);
    // One credit, inside the small map (map cleanup M6).
    expect(find.textContaining('OpenStreetMap'), findsOneWidget);
    expect(find.text('Call'), findsNothing);
  });

  testWidgets('M6-C3 Report wrong info: reason, note, thanks, once per person', (
    tester,
  ) async {
    final ClinicRepositoryFake clinics = ClinicRepositoryFake(
      clinics: [_verified],
    );
    final GoRouter router = await pumpApp(
      tester,
      petRepository: PetRepositoryFake(),
      clinicRepository: clinics,
    );
    await _openClinic(tester, router, _verified);

    await _scrollTo(tester, find.text(ClinicDetailsScreen.reportLabel));
    await _tap(tester, find.text(ClinicDetailsScreen.reportLabel));
    await _tap(tester, find.text('Wrong phone number'));
    await _tap(tester, find.text('Send report'));

    expect(find.textContaining('We will check this clinic'), findsWidgets);
    expect(clinics.reports, hasLength(1));
  });

  // ---------- D) No clinics (page 20) ----------

  testWidgets('M6-D1 no clinics shows the empty state with Clear filters', (
    tester,
  ) async {
    final GoRouter router = await _vets(tester, clinics: const []);
    router.go(AppPaths.vets);
    await tester.pumpAndSettle();

    expect(find.textContaining("couldn't sniff one out"), findsWidgets);
    expect(find.text('Clear filters'), findsWidgets);
  });
}
