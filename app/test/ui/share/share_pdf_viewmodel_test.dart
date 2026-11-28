import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/file_share_service.dart';
import 'package:furkeeper/ui/share/share_pdf_renderer.dart';
import 'package:furkeeper/ui/share/share_pdf_viewmodel.dart';
import 'package:furkeeper/utils/share_pdf_content.dart';

import '../../helpers/fake_export_service.dart';
import '../../helpers/fake_share_pdf_renderer.dart';

/// Share with vet (24): BR-04 verified email, BR-25 phone off by default,
/// BR-26 built on the phone + no copy kept, suggestions left out.
void main() {
  late AuthRepositoryFake auth;
  late FakeSharePdfRenderer renderer;
  late FakeFileShareService share;

  SharePdfViewModel make({
    bool verified = true,
    String? phone = '0917 123 4521',
    String petId = 'p1',
  }) {
    final UserRepositoryFake users = UserRepositoryFake(
      profiles: {
        'u1': UserProfile(
          name: 'Ana Cruz',
          email: 'ana@example.com',
          policyVersion: 'v1',
          phone: phone,
        ),
      },
    );
    auth = AuthRepositoryFake(
      users: users,
      signedIn: AppUser(uid: 'u1', emailVerified: verified),
    );
    renderer = FakeSharePdfRenderer();
    share = FakeFileShareService();
    final SharePdfViewModel vm = SharePdfViewModel(
      petId: petId,
      auth: auth,
      users: users,
      pets: PetRepositoryFake(
        pets: const [Pet(id: 'p1', name: 'Kaido', species: Species.dog)],
      ),
      records: RecordRepositoryFake(
        records: [
          PetRecord(
            id: 'v1',
            petId: 'p1',
            type: RecordType.vaccine,
            title: 'Anti-rabies',
            dateGiven: DateTime(2026, 3, 1),
          ),
          PetRecord(
            id: 's1',
            petId: 'p1',
            type: RecordType.vaccine,
            title: 'Suggested shot',
            dateGiven: DateTime(2026, 11, 1),
            suggested: true,
          ),
        ],
      ),
      renderer: renderer,
      share: share,
      now: () => DateTime(2026, 11, 28),
    );
    addTearDown(vm.dispose);
    return vm;
  }

  test('loads; phone switch shown and off; counts skip suggestions', () async {
    final SharePdfViewModel vm = make();
    expect(vm.loading, isTrue);
    await pumpEventQueue();
    expect(vm.loading, isFalse);
    expect(vm.petName, 'Kaido');
    expect(vm.parts, contains(SharePdfPart.ownerPhone));
    expect(vm.isOn(SharePdfPart.ownerPhone), isFalse);
    expect(vm.countFor(SharePdfPart.vaccines), 1);
    expect(vm.preview!.ownerLine, 'Owner: Ana Cruz');
  });

  test('no phone in the profile → no phone switch', () async {
    final SharePdfViewModel vm = make(phone: null);
    await pumpEventQueue();
    expect(vm.parts, isNot(contains(SharePdfPart.ownerPhone)));
  });

  test('share: rendered on the phone and handed to the share sheet', () async {
    final SharePdfViewModel vm = make();
    await pumpEventQueue();
    await vm.share.execute();
    expect(vm.shared, isTrue);
    final ({String fileName, List<int> bytes, String mimeType}) sent =
        share.sharedBytes.single;
    expect(sent.fileName, 'furkeeper-records-2026-11-28.pdf');
    expect(sent.mimeType, 'application/pdf');
    final String text = utf8.decode(sent.bytes);
    expect(text, contains('Anti-rabies'));
    expect(text, isNot(contains('Suggested shot')));
    expect(text, isNot(contains('0917')), reason: 'BR-25 phone off');
  });

  test('phone turned on → in the PDF', () async {
    final SharePdfViewModel vm = make();
    await pumpEventQueue();
    vm.setPart(SharePdfPart.ownerPhone, true);
    await vm.share.execute();
    expect(
      utf8.decode(share.sharedBytes.single.bytes),
      contains('0917 123 4521'),
    );
  });

  test('BR-04: not verified → emailNotVerified, nothing rendered', () async {
    final SharePdfViewModel vm = make(verified: false);
    await pumpEventQueue();
    expect(vm.emailVerified, isFalse);
    await vm.share.execute();
    expect(vm.error, AuthError.emailNotVerified.message);
    expect(renderer.rendered, isEmpty);
    expect(share.sharedBytes, isEmpty);
    await vm.resendVerification.execute();
    expect(auth.calls['resendVerificationEmail'], 1);
  });

  test('nothing picked → canShare false', () async {
    final SharePdfViewModel vm = make();
    await pumpEventQueue();
    expect(vm.canShare, isTrue);
    for (final SharePdfPart p in SharePdfPart.values) {
      vm.setPart(p, false);
    }
    expect(vm.canShare, isFalse);
  });

  test('a deleted pet shows as missing', () async {
    final SharePdfViewModel vm = make(petId: 'gone');
    await pumpEventQueue();
    expect(vm.missing, isTrue);
    expect(vm.canShare, isFalse);
  });

  test('render or share failure → unknown message', () async {
    final SharePdfViewModel vm = make();
    await pumpEventQueue();
    renderer.failNext = true;
    await vm.share.execute();
    expect(vm.error, AuthError.unknown.message);
  });

  test('the basic layout makes a real PDF', () async {
    final SharePdfViewModel vm = make();
    await pumpEventQueue();
    final List<int> bytes = await const BasicSharePdfRenderer().render(
      vm.preview!,
    );
    expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
  });

  group('SharePlusFileShareService: no copy kept (BR-26)', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('fk_share_');
    });
    tearDown(() => temp.delete(recursive: true));

    test('the file exists while sharing and is gone right after', () async {
      bool existedDuringShare = false;
      String? sharedPath;
      final SharePlusFileShareService service = SharePlusFileShareService(
        tempDir: () async => temp,
        send: (ShareParams p) async {
          sharedPath = p.files!.single.path;
          existedDuringShare = File(sharedPath!).existsSync();
          return null;
        },
      );
      await service.shareBytes(
        fileName: 'x.pdf',
        bytes: const [1, 2, 3],
        mimeType: 'application/pdf',
      );
      expect(existedDuringShare, isTrue);
      expect(File(sharedPath!).existsSync(), isFalse);
    });

    test('a failed share still deletes the file', () async {
      String? sharedPath;
      final SharePlusFileShareService service = SharePlusFileShareService(
        tempDir: () async => temp,
        send: (ShareParams p) async {
          sharedPath = p.files!.single.path;
          throw StateError('no share sheet');
        },
      );
      await expectLater(
        service.shareText(
          fileName: 'x.json',
          content: '{}',
          mimeType: 'application/json',
        ),
        throwsStateError,
      );
      expect(File(sharedPath!).existsSync(), isFalse);
    });

    test('clearLeftovers removes the export and share_plus folders', () async {
      await Directory('${temp.path}/share_plus').create();
      await File('${temp.path}/share_plus/old.pdf').writeAsBytes([1]);
      await Directory('${temp.path}/export').create();
      await SharePlusFileShareService(tempDir: () async => temp)
          .clearLeftovers();
      expect(Directory('${temp.path}/share_plus').existsSync(), isFalse);
      expect(Directory('${temp.path}/export').existsSync(), isFalse);
    });
  });
}
