// Map strip layout (Freebuff, Dec 8): the focused pin and the OSM credit
// sit in the visible band between the white top strip and the list sheet,
// on small and tall phones, at 100 % and 200 % text. Checked by geometry,
// not taps (the strip is IgnorePointer).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository_fake.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository.dart';
import 'package:furkeeper/ui/clinics/clinic_details_screen.dart';
import 'package:furkeeper/ui/clinics/vet_map_screen.dart';
import 'package:furkeeper/ui/clinics/widgets/clinic_map.dart';
import 'package:furkeeper/ui/clinics/widgets/clinic_pin.dart';
import 'package:furkeeper/utils/ph_places.dart';

import '../../helpers/pump_app.dart';

/// A clinic right on the map's starting centre: its pin is the focused one.
final Clinic _here = Clinic(
  id: 'Clin1aaaaaaaaaaaaaaa',
  name: 'Sample Animal Hospital',
  kind: ClinicKind.vet,
  source: ClinicSource.osm,
  lat: defaultPlace.lat,
  lng: defaultPlace.lng,
);

const List<Size> _phones = [Size(360, 640), Size(393, 852)];
const List<double> _scales = [1.0, 2.0];

void _phone(WidgetTester tester, Size size, double scale) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<GoRouter> _pump(WidgetTester tester, List<Clinic> clinics) async {
  final GoRouter router = await pumpApp(
    tester,
    clinicRepository: ClinicRepositoryFake(clinics: clinics),
  );
  return router;
}

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.pumpAndSettle();
}

/// Pins on the map (the map key under the chips uses small ones too).
final Finder _mapPins = find.descendant(
  of: find.byType(ClinicMap),
  matching: find.byType(ClinicPin),
);

/// The visible band: below the strip, above the list sheet.
({double top, double bottom}) _band(WidgetTester tester) => (
  top: tester.getRect(find.byKey(VetMapScreen.stripKey)).bottom,
  bottom: tester.getRect(find.byKey(VetMapScreen.sheetKey)).top,
);

void _expectInside(Rect r, Rect area, String what) {
  expect(r.top, greaterThanOrEqualTo(area.top - 0.5), reason: '$what top');
  expect(
    r.bottom,
    lessThanOrEqualTo(area.bottom + 0.5),
    reason: '$what bottom',
  );
  expect(r.left, greaterThanOrEqualTo(area.left - 0.5), reason: '$what left');
  expect(r.right, lessThanOrEqualTo(area.right + 0.5), reason: '$what right');
}

void main() {
  for (final Size size in _phones) {
    for (final double scale in _scales) {
      final String label =
          '${size.width.toInt()}x${size.height.toInt()} at ${(scale * 100).round()} %';

      testWidgets('vet map $label: focused pin and credit in the band', (
        tester,
      ) async {
        _phone(tester, size, scale);
        final GoRouter router = await _pump(tester, [_here]);
        router.goNamed(AppRouteNames.vets);
        await _settle(tester);
        expect(tester.takeException(), isNull);

        final ({double top, double bottom}) band = _band(tester);
        expect(band.bottom - band.top, greaterThan(0), reason: 'no band');
        final Rect screen = Offset.zero & size;
        final Rect visible = Rect.fromLTRB(
          0,
          band.top,
          size.width,
          band.bottom,
        );

        // The credit: on screen, fully in the band (not under the strip,
        // not under the sheet), so nothing covers it.
        final Rect credit = tester.getRect(find.byType(MapCredit));
        _expectInside(credit, screen, 'credit (screen)');
        _expectInside(credit, visible, 'credit (band)');
        expect(find.byType(MapCredit).hitTestable(), findsOneWidget);
        // Big text: the map key moves from the strip into the list sheet
        // (after the clinic list since Dec 9, so it may not be built yet).
        if (scale < 1.5) expect(find.byType(MapLegend), findsOneWidget);
        final bool keyInStrip = find
            .descendant(
              of: find.byKey(VetMapScreen.stripKey),
              matching: find.byType(MapLegend),
            )
            .evaluate()
            .isNotEmpty;
        expect(keyInStrip, scale < 1.5);

        // The focused pin: fully in the band and clear of the credit.
        final Rect pin = tester.getRect(_mapPins);
        _expectInside(pin, visible, 'pin');
        expect(pin.overlaps(credit), isFalse, reason: 'pin under the credit');
      });

      testWidgets('vet map $label: a group fit keeps its pins in the band', (
        tester,
      ) async {
        _phone(tester, size, scale);
        // Two clinics ~110 m apart, east and west of the centre: one count
        // circle (the band is wide but short on a small phone).
        final List<Clinic> two = [
          _here.copyWith(lng: defaultPlace.lng - 0.0005),
          _here.copyWith(
            id: 'Clin2bbbbbbbbbbbbbbb',
            name: 'Sample Vet Clinic',
            lng: defaultPlace.lng + 0.0005,
          ),
        ];
        final GoRouter router = await _pump(tester, two);
        router.goNamed(AppRouteNames.vets);
        await _settle(tester);
        final ({double top, double bottom}) band = _band(tester);
        final Rect visible = Rect.fromLTRB(
          0,
          band.top,
          size.width,
          band.bottom,
        );
        _expectInside(
          tester.getRect(find.byType(ClusterPin)),
          visible,
          'cluster',
        );

        // Tap the circle: it zooms to fit the group (the circle is in the
        // band, so the tap reaches it).
        await tester.tap(find.byType(ClusterPin));
        await _settle(tester);
        await _settle(tester);
        expect(find.byType(ClusterPin), findsNothing);
        final Rect credit = tester.getRect(find.byType(MapCredit));
        expect(_mapPins, findsNWidgets(2));
        for (int i = 0; i < 2; i++) {
          final Rect r = tester.getRect(_mapPins.at(i));
          _expectInside(r, visible, 'pin');
          expect(r.overlaps(credit), isFalse, reason: 'pin under the credit');
        }
      });

      testWidgets('clinic details $label: mini map credit on screen', (
        tester,
      ) async {
        _phone(tester, size, scale);
        final GoRouter router = await _pump(tester, [_here]);
        router.pushNamed(
          AppRouteNames.clinicDetails,
          pathParameters: {AppRouteParams.clinicId: _here.id},
        );
        await _settle(tester);
        expect(tester.takeException(), isNull);
        final Rect map = tester.getRect(
          find.bySemanticsLabel('Small map showing where ${_here.name} is'),
        );
        final Rect credit = tester.getRect(find.byType(MapCredit));
        _expectInside(credit, Offset.zero & size, 'credit (screen)');
        _expectInside(credit, map, 'credit (mini map)');
        final Rect pin = tester.getRect(find.byType(ClinicPin));
        _expectInside(pin, map, 'pin (mini map)');
        expect(pin.overlaps(credit), isFalse, reason: 'pin under the credit');
        expect(find.text(ClinicDetailsScreen.osmCredit), findsOneWidget);
      });
    }
  }

  test('the clinic repository fake is the one the screens read', () {
    expect(ClinicRepositoryFake(), isA<ClinicRepository>());
  });
}
