// Vets list sheet (Freebuff, Dec 9, planner pick B): the header is readable
// and the first clinic card is laid out at 100 % and 200 % text; the #86
// map band rule stays, so the start shows the whole first card on a tall
// phone and at least its name + badge on a small one. Tapping the sheet
// header (or TalkBack's "Show list") opens the list: no drag needed.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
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
  name: 'Davao Vet Clinic',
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

Future<void> _open(WidgetTester tester, Size size, double scale) async {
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
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.pumpAndSettle();
}

Rect _sheet(WidgetTester tester) =>
    tester.getRect(find.byKey(VetMapScreen.sheetKey));

final Finder _card = find.byKey(VetMapScreen.rowKey(_first.id));

Finder _inCard(String text) =>
    find.descendant(of: _card, matching: find.text(text));

void _expectIn(Rect r, Rect sheet, String what) {
  expect(r.top, greaterThanOrEqualTo(sheet.top - 0.5), reason: '$what top');
  expect(
    r.bottom,
    lessThanOrEqualTo(sheet.bottom + 0.5),
    reason: '$what bottom',
  );
}

void main() {
  for (final Size size in _phones) {
    for (final double scale in _scales) {
      final String label =
          '${size.width.toInt()}x${size.height.toInt()} at ${(scale * 100).round()} %';

      testWidgets('vets sheet $label: readable header, card laid out', (
        tester,
      ) async {
        await _open(tester, size, scale);
        expect(tester.takeException(), isNull);
        final Rect title = tester.getRect(
          find.descendant(
            of: find.byKey(VetMapScreen.sheetKey),
            matching: find.text('Nearby vets'),
          ),
        );
        // Readable: wide enough for the words, at most 2 lines.
        expect(title.width, greaterThan(100), reason: 'title width');
        expect(title.height, lessThan(24 * scale * 1.4 * 2 + 1));
        final Rect card = tester.getRect(_card);
        expect(card.width, greaterThan(size.width - 2 * 24 - 1));
        // A compact card (the test font draws letters as squares, so it is
        // taller than on a phone).
        expect(card.height, inExclusiveRange(48, 400), reason: 'card height');
      });
    }
  }

  testWidgets('393x852 at 100 %: the whole first card shows at the start', (
    tester,
  ) async {
    await _open(tester, const Size(393, 852), 1);
    _expectIn(tester.getRect(_card), _sheet(tester), 'card');
  });

  testWidgets('360x640 at 100 %: the name and badge show at the start', (
    tester,
  ) async {
    await _open(tester, const Size(360, 640), 1);
    final Rect sheet = _sheet(tester);
    _expectIn(tester.getRect(_inCard(_first.name)), sheet, 'name');
    _expectIn(tester.getRect(_inCard('Verified ✓')), sheet, 'badge');
  });

  testWidgets('360x640: tapping the header opens the list', (tester) async {
    await _open(tester, const Size(360, 640), 1);
    final double before = _sheet(tester).height;
    await tester.tap(find.byKey(VetMapScreen.sheetHeaderKey));
    await tester.pumpAndSettle();
    expect(_sheet(tester).height, greaterThan(before + 100));
    _expectIn(tester.getRect(_card), _sheet(tester), 'card');
    // Again: back to the start size (the map shows).
    await tester.tap(find.byKey(VetMapScreen.sheetHeaderKey));
    await tester.pumpAndSettle();
    expect(_sheet(tester).height, closeTo(before, 1));
  });

  testWidgets('360x640 at 200 %: the header opens the list, the card starts '
      'in view (the rest may need a scroll: accepted)', (tester) async {
    await _open(tester, const Size(360, 640), 2);
    final double before = _sheet(tester).height;
    await tester.tap(find.byKey(VetMapScreen.sheetHeaderKey));
    await tester.pumpAndSettle();
    expect(_sheet(tester).height, greaterThan(before + 100));
    _expectIn(tester.getRect(_inCard(_first.name)), _sheet(tester), 'name');
    expect(tester.takeException(), isNull);
  });

  testWidgets('TalkBack: "Show list" opens the list, then "Show map"', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await _open(tester, const Size(360, 640), 1);
    final double before = _sheet(tester).height;
    final SemanticsNode node = tester.getSemantics(
      find.bySemanticsLabel(VetMapScreen.showListLabel),
    );
    expect(
      node,
      isSemantics(
        label: VetMapScreen.showListLabel,
        isButton: true,
        hasTapAction: true,
      ),
    );
    tester.semantics.tap(find.semantics.byLabel(VetMapScreen.showListLabel));
    await tester.pumpAndSettle();
    expect(_sheet(tester).height, greaterThan(before + 100));
    expect(find.bySemanticsLabel(VetMapScreen.showMapLabel), findsOneWidget);
    handle.dispose();
  });
}
