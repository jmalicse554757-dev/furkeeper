import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository_fake.dart';
import 'package:furkeeper/ui/clinics/clinic_details_screen.dart';

import '../../helpers/fake_connectivity.dart';
import '../../helpers/pump_app.dart';

/// The words the reports screens use when a write waits for the server.
const String _savedOnPhone =
    'Saved on this phone. We’ll send it when you’re back online.';
const String _thanks = 'Thanks! We will check this clinic.';

const Clinic _clinic = Clinic(
  id: 'Clin2bbbbbbbbbbbbbbb',
  name: 'Sample Vet Clinic',
  kind: ClinicKind.vet,
  source: ClinicSource.osm,
  lat: 7.0800,
  lng: 125.6200,
);

void _phoneSize(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(1170, 2532)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Opens the clinic and sends one "wrong phone number" report.
Future<ClinicRepositoryFake> _sendReport(
  WidgetTester tester, {
  required bool online,
}) async {
  _phoneSize(tester);
  final FakeConnectivityService connectivity = FakeConnectivityService();
  if (!online) connectivity.set(false);
  // The repository decides sent vs queued (unit-tested there).
  final ClinicRepositoryFake clinics = ClinicRepositoryFake(clinics: [_clinic])
    ..reportAs = online ? FlagSend.sent : FlagSend.queued;
  final GoRouter router = await pumpApp(
    tester,
    clinicRepository: clinics,
    connectivity: connectivity,
  );
  router.pushNamed(
    AppRouteNames.clinicDetails,
    pathParameters: {AppRouteParams.clinicId: _clinic.id},
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(ClinicDetailsScreen.reportLabel));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Wrong phone number'));
  await tester.pump();
  await tester.tap(find.text('Send report'));
  await tester.pumpAndSettle();
  return clinics;
}

void main() {
  testWidgets('offline: the report says it is saved on this phone', (
    tester,
  ) async {
    final ClinicRepositoryFake clinics = await _sendReport(
      tester,
      online: false,
    );

    expect(clinics.reports.single, '${_clinic.id}|wrong_phone|');
    expect(find.text(_savedOnPhone), findsOneWidget);
    expect(find.text(_thanks), findsNothing);
  });

  testWidgets('online: the report still says thanks', (tester) async {
    await _sendReport(tester, online: true);

    expect(find.text(_thanks), findsOneWidget);
    expect(find.text(_savedOnPhone), findsNothing);
  });
}
