// Vets list sheet (Freebuff, Dec 9): at 100 % and 200 % text on small and
// tall phones, the header is readable and the first clinic card is laid
// out at full width (name not squeezed by the badge), right under the
// header in the sheet.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository_fake.dart';
import 'package:furkeeper/ui/clinics/vet_map_screen.dart';
import 'package:furkeeper/utils/ph_places.dart';

import '../../helpers/pump_app.dart';

// The fullest card: verified, 24/7, address.
final Clinic _first = Clinic(
  id: 'Clin1aaaaaaaaaaaaaaa',
  name: 'Sample Animal Hospital',
  kind: ClinicKind.vet,
  source: ClinicSource.admin,
  lat: defaultPlace.lat,
  lng: defaultPlace.lng,
  address: 'Street, Davao City',
  phone: '082 123 4567',
  open247: true,
  verified: true,
);

final Clinic _second = Clinic(
  id: 'Clin2bbbbbbbbbbbbbbb',
  name: 'Sample Vet Clinic',
  kind: ClinicKind.vet,
  source: ClinicSource.osm,
  lat: defaultPlace.lat + 0.01,
  lng: defaultPlace.lng + 0.01,
);

const List<Size> _phones = [Size(360, 640), Size(393, 852)];
const List<double> _scales = [1.0, 2.0];

void main() {
  for (final Size size in _phones) {
    for (final double scale in _scales) {
      final String label =
          '${size.width.toInt()}x${size.height.toInt()} at ${(scale * 100).round()} %';

      testWidgets('vets sheet $label: readable header, first card laid out', (
        tester,
      ) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final GoRouter router = await pumpApp(
          tester,
          clinicRepository: ClinicRepositoryFake(clinics: [_first, _second]),
        );
        router.goNamed(AppRouteNames.vets);
        for (int i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final Rect sheet = tester.getRect(find.byKey(VetMapScreen.sheetKey));
        final Finder title = find.descendant(
          of: find.byKey(VetMapScreen.sheetKey),
          matching: find.text('Nearby vets'),
        );
        // Readable: wide enough for the words, at most 2 lines.
        final Rect titleRect = tester.getRect(title);
        expect(titleRect.width, greaterThan(100), reason: 'title width');
        expect(titleRect.height, lessThan(24 * scale * 1.4 * 2 + 1));

        final Rect card = tester.getRect(
          find.byKey(VetMapScreen.rowKey(_first.id)),
        );
        expect(card.width, greaterThan(size.width - 2 * 24 - 1));
        expect(card.top, greaterThanOrEqualTo(sheet.top), reason: 'card top');
        // Laid out as a card, not a column of single letters (the test
        // font draws every letter as a square, so it is taller than on a
        // phone).
        expect(card.height, inExclusiveRange(48, 400), reason: 'card height');
      });
    }
  }
}
