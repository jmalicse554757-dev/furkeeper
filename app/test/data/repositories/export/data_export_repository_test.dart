import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/export/data_export_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/export_firestore_service.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/fake_export_service.dart';
import '../../../helpers/fake_pet_photo_service.dart';
import '../../../helpers/fake_record_service.dart';

AuthError? _errorOf(Result<void> r) => switch (r) {
  Error(error: AuthException(:final error)) => error,
  _ => null,
};

/// Download my data (BR-35, BR-04, 15.4 #4): checks, once a day, built on
/// the phone, share sheet, photos by name only.
void main() {
  final DateTime now = DateTime.utc(2026, 11, 28, 2); // 10:00 Manila
  const String counterId = 'u1_2026-11-28';
  late AuthRepositoryFake auth;
  late FakeExportFirestoreService service;
  late FakePetPhotoService petPhotos;
  late FakeRecordPhotoService recordPhotos;
  late FakeFileShareService share;
  late DataExportRepositoryFirestore repo;
  final List<String> logs = [];

  setUp(() {
    auth = AuthRepositoryFake(
      users: UserRepositoryFake(),
      signedIn: const AppUser(
        uid: 'u1',
        email: 'ana@example.com',
        emailVerified: true,
      ),
    );
    service = FakeExportFirestoreService(
      data: ExportSnapshot(
        user: {
          'name': 'Ana',
          'email': 'ana@example.com',
          'lastPetId': 'p1',
          'createdAt': DateTime.utc(2026, 11, 10),
        },
        consents: const [
          ExportDoc('v1', {'terms': true, 'dataProcessing': true}),
        ],
        consentChanges: const [],
        devices: const [],
        pets: [
          ExportPet(const ExportDoc('p1', {'name': 'Kaido'}), [
            ExportDoc('r1', {
              'type': 'vaccine',
              'title': 'Anti-rabies',
              'dateGiven': DateTime.utc(2026, 3, 1),
            }),
          ]),
        ],
        notifications: const [],
        reports: const [],
      ),
    );
    petPhotos = FakePetPhotoService([])..saved['p1'] = 'tmp/x.jpg';
    recordPhotos = FakeRecordPhotoService([])
      ..saved['p1/r1'] = ['/data/user/0/app/files/pets/p1/records/r1_1.jpg'];
    share = FakeFileShareService();
    logs.clear();
    repo = DataExportRepositoryFirestore(
      auth: auth,
      service: service,
      petPhotos: petPhotos,
      recordPhotos: recordPhotos,
      share: share,
      now: () => now,
      log: logs.add,
    );
  });

  test('ok: one JSON on the share sheet, counter used once', () async {
    expect(await repo.downloadMyData(), isA<Ok<void>>());
    expect(share.shared.single.fileName, 'furkeeper-data-2026-11-28.json');
    expect(share.shared.single.mimeType, 'application/json');
    expect(service.counters[counterId], 1);
    final Map<String, Object?> file =
        jsonDecode(share.shared.single.content) as Map<String, Object?>;
    expect((file['account'] as Map)['name'], 'Ana');
  });

  test('photos are listed by file name only, never a phone path', () async {
    await repo.downloadMyData();
    final String content = share.shared.single.content;
    final Map<String, Object?> file =
        jsonDecode(content) as Map<String, Object?>;
    final Map pet = (file['pets'] as List).single as Map;
    expect(pet['photo'], 'p1.jpg');
    expect(((pet['records'] as List).single as Map)['photos'], ['r1_1.jpg']);
    expect(content, isNot(contains('/data/user')));
    expect(content, isNot(contains('pets/p1')));
  });

  test('not verified → emailNotVerified, nothing read or counted', () async {
    auth = AuthRepositoryFake(
      users: UserRepositoryFake(),
      signedIn: const AppUser(uid: 'u1', email: 'ana@example.com'),
    );
    repo = DataExportRepositoryFirestore(
      auth: auth,
      service: service,
      petPhotos: petPhotos,
      recordPhotos: recordPhotos,
      share: share,
      now: () => now,
    );
    expect(_errorOf(await repo.downloadMyData()), AuthError.emailNotVerified);
    expect(service.calls, isEmpty);
  });

  test('old sign-in → needsRecentLogin, nothing read or counted', () async {
    auth.recentSignIn = false;
    expect(_errorOf(await repo.downloadMyData()), AuthError.needsRecentLogin);
    expect(service.calls, isEmpty);
    expect(share.shared, isEmpty);
  });

  test('second time today → exportLimit, nothing read', () async {
    service.counters[counterId] = 1;
    expect(_errorOf(await repo.downloadMyData()), AuthError.exportLimit);
    expect(service.calls, ['exportsToday']);
  });

  test('a failed read costs nothing: the counter is not used', () async {
    service.failNext['read'] = 'unavailable';
    expect(_errorOf(await repo.downloadMyData()), AuthError.needsOnline);
    expect(service.counters[counterId], isNull);
  });

  test(
    'counter refused (5-minute window) → needsRecentLogin, no share',
    () async {
      service.failNext['bumpExports'] = 'permission-denied';
      expect(_errorOf(await repo.downloadMyData()), AuthError.needsRecentLogin);
      expect(share.shared, isEmpty);
    },
  );

  test('share sheet failure → unknown; logs never hold data', () async {
    share.failNext = true;
    expect(_errorOf(await repo.downloadMyData()), AuthError.unknown);
    expect(logs.join(), isNot(contains('Ana')));
    expect(logs.join(), isNot(contains('Kaido')));
  });

  test(
    'refreshes the token first (a just-verified email reaches the Rules)',
    () async {
      await repo.downloadMyData();
      expect(auth.calls['refreshToken'], 1);
    },
  );
}
