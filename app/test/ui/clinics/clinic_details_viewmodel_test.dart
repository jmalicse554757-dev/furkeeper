import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository_fake.dart';
import 'package:furkeeper/ui/clinics/clinic_details_viewmodel.dart';

import '../../helpers/fake_export_service.dart';

const Clinic _full = Clinic(
  id: 'Clin1aaaaaaaaaaaaaaa',
  name: 'Sample Animal Hospital',
  kind: ClinicKind.vet,
  source: ClinicSource.admin,
  lat: 7.075,
  lng: 125.613,
  address: 'Street, Davao City',
  phone: '(082) 000 0000',
  verified: true,
  osmId: 'n123',
);

const Clinic _bare = Clinic(
  id: 'Clin2bbbbbbbbbbbbbbb',
  name: 'Sample Vet Clinic',
  kind: ClinicKind.vet,
  source: ClinicSource.osm,
  lat: 7.08,
  lng: 125.62,
);

Future<ClinicDetailsViewModel> _load(
  Clinic c,
  FakeFileShareService share,
) async {
  final ClinicDetailsViewModel vm = ClinicDetailsViewModel(
    clinicId: c.id,
    clinics: ClinicRepositoryFake(clinics: [c]),
    share: share,
  );
  addTearDown(vm.dispose);
  await vm.load();
  return vm;
}

void main() {
  test(
    'map link: Google Maps search at the clinic spot (no API key)',
    () async {
      final ClinicDetailsViewModel vm = await _load(
        _full,
        FakeFileShareService(),
      );
      expect(vm.mapUrl!.host, 'www.google.com');
      expect(vm.mapUrl!.path, '/maps/search/');
      expect(vm.mapUrl!.queryParameters, {
        'api': '1',
        'query': '7.075,125.613',
      });
    },
  );

  test(
    'share text: name, address, phone, link; missing ones left out',
    () async {
      final ClinicDetailsViewModel full = await _load(
        _full,
        FakeFileShareService(),
      );
      expect(full.shareText!.split('\n'), [
        'Sample Animal Hospital',
        'Street, Davao City',
        '(082) 000 0000',
        full.mapUrl.toString(),
      ]);
      final ClinicDetailsViewModel bare = await _load(
        _bare,
        FakeFileShareService(),
      );
      expect(bare.shareText!.split('\n'), [
        'Sample Vet Clinic',
        bare.mapUrl.toString(),
      ]);
      expect(bare.notVerified, isTrue);
      expect(full.notVerified, isFalse);
    },
  );

  test('share(): opens the sheet; false when it fails', () async {
    final FakeFileShareService share = FakeFileShareService();
    final ClinicDetailsViewModel vm = await _load(_full, share);
    expect(await vm.share(), isTrue);
    expect(share.messages.single.subject, 'Sample Animal Hospital');
    share.failNext = true;
    expect(await vm.share(), isFalse);
    expect(share.messages, hasLength(1));
  });

  test('unknown clinic: nothing to share', () async {
    final FakeFileShareService share = FakeFileShareService();
    final ClinicDetailsViewModel vm = ClinicDetailsViewModel(
      clinicId: 'missing',
      clinics: ClinicRepositoryFake(clinics: [_full]),
      share: share,
    );
    addTearDown(vm.dispose);
    await vm.load();
    expect(vm.gone, isTrue);
    expect(vm.mapUrl, isNull);
    expect(vm.shareText, isNull);
    expect(await vm.share(), isFalse);
    expect(share.messages, isEmpty);
  });
}
