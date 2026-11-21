import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_firestore.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/fake_pet_photo_service.dart';
import '../../../helpers/fake_pet_service.dart';
import '../../../helpers/fake_record_service.dart';

const AppUser _alice = AppUser(uid: 'alice', email: 'alice@example.com');
const AppUser _bob = AppUser(uid: 'bob', email: 'bob@example.com');

Future<void> _settle() => Future<void>.delayed(Duration.zero);

PetDoc _doc(
  String id,
  String name, {
  DateTime? createdAt,
  bool passedAway = false,
  bool pending = false,
}) => PetDoc(
  id: id,
  data: {
    'name': name,
    'species': 'dog',
    'passedAway': passedAway,
    if (passedAway) 'passedAwayAt': DateTime(2026, 11, 1),
    'createdAt': ?createdAt,
  },
  hasPendingWrites: pending,
);

class _Setup {
  _Setup({AppUser? signedIn = _alice}) {
    auth = AuthRepositoryFake(users: UserRepositoryFake(), signedIn: signedIn);
    repo = PetRepositoryFirestore(
      service: service,
      photos: photos,
      auth: auth,
      recordPhotos: recordPhotos,
      pendingAfter: const Duration(milliseconds: 20),
      log: logs.add,
    );
  }

  final List<String> events = [];
  late final FakePetFirestoreService service = FakePetFirestoreService(
    events: events,
  );
  late final FakePetPhotoService photos = FakePetPhotoService(events);
  late final FakeRecordPhotoService recordPhotos = FakeRecordPhotoService(
    events,
  );
  final List<String> logs = [];
  late final AuthRepositoryFake auth;
  late final PetRepositoryFirestore repo;
  final List<PetsState> states = [];

  /// Listens to watchPets for the rest of the test.
  Future<void> listen() async {
    final StreamSubscription<PetsState> sub = repo.watchPets().listen(
      states.add,
    );
    addTearDown(sub.cancel);
    await _settle();
  }

  Future<void> signInAs(AppUser user) async {
    auth.googleAccount = user;
    await auth.signInWithGoogle();
    await _settle();
  }

  List<String> namesIn(PetsState state) =>
      (state as PetsReady).pets.map((p) => p.name).toList();
}

const PetDraft _draft = PetDraft(
  name: ' Kaido ',
  species: Species.dog,
  breed: 'Aspin',
);

void main() {
  group('watchPets follows the signed-in user', () {
    test('signed out → an empty list, no Firestore listener', () async {
      final _Setup s = _Setup(signedIn: null);
      await s.listen();

      expect(s.states.single, isA<PetsReady>());
      expect((s.states.single as PetsReady).pets, isEmpty);
      expect(s.service.listening, isEmpty);
    });

    test("loading, then the user's pets", () async {
      final _Setup s = _Setup();
      await s.listen();
      expect(s.states.single, isA<PetsLoading>());
      expect(s.service.listening, {'alice'});

      s.service.emit('alice', [_doc('a1', 'Kaido')], fromCache: true);
      await _settle();

      expect(s.namesIn(s.states.last), ['Kaido']);
      expect((s.states.last as PetsReady).fromCache, isTrue);
    });

    test('sign out → empty; another sign-in → loading, then only their '
        'pets', () async {
      final _Setup s = _Setup();
      await s.listen();
      s.service.emit('alice', [_doc('a1', 'Kaido')]);
      await _settle();

      await s.auth.signOut();
      await _settle();
      expect((s.states.last as PetsReady).pets, isEmpty);
      expect(s.service.listening, isEmpty);

      await s.signInAs(_bob);
      expect(s.states.last, isA<PetsLoading>());
      expect(s.service.listening, {'bob'});

      // A late snapshot for the previous user is never shown.
      s.service.emit('alice', [_doc('a2', 'Muning')]);
      s.service.emit('bob', [_doc('b1', 'Bantay')]);
      await _settle();

      final List<String> shown = [
        for (final PetsState state in s.states)
          if (state is PetsReady) ...s.namesIn(state),
      ];
      expect(shown, ['Kaido', 'Bantay']);
    });

    test('switching users directly never shows the old pets', () async {
      final _Setup s = _Setup();
      await s.listen();
      s.service.emit('alice', [_doc('a1', 'Kaido')]);
      await _settle();

      await s.signInAs(_bob);
      expect(s.states.last, isA<PetsLoading>());
      expect(s.service.listening, {'bob'});
    });

    test(
      'a read error becomes PetsFailed, logged with the code only',
      () async {
        final _Setup s = _Setup();
        await s.listen();
        s.service.emitError('alice', 'permission-denied');
        await _settle();

        expect((s.states.last as PetsFailed).error.error, PetError.notAllowed);
        expect(s.logs.single, contains('permission-denied'));
      },
    );

    test('order: living pets by createdAt (pending last), then passed away; '
        'unreadable docs skipped', () async {
      final _Setup s = _Setup();
      await s.listen();
      s.service.emit('alice', [
        _doc('p1', 'Old', createdAt: DateTime(2026, 1, 1), passedAway: true),
        _doc('p2', 'New', pending: true),
        _doc('p3', 'Second', createdAt: DateTime(2026, 3, 1)),
        _doc('p4', 'First', createdAt: DateTime(2026, 2, 1)),
        const PetDoc(
          id: 'bad',
          data: {'name': 'X', 'species': 'dragon'},
          hasPendingWrites: false,
        ),
      ]);
      await _settle();

      expect(s.namesIn(s.states.last), ['First', 'Second', 'New', 'Old']);
      expect(s.logs.single, 'Skipped an unreadable pet doc (bad)');
    });
  });

  group('addPet (BR-07)', () {
    test('writes the new pet map with a new id', () async {
      final _Setup s = _Setup();
      final Result<PetWrite> result = await s.repo.addPet(_draft);

      final PetWrite write = (result as Ok<PetWrite>).value;
      expect(write.pendingSync, isFalse);
      final call = s.service.callsTo('addPet').single;
      expect(call.args['petId'], write.petId);
      expect(call.args['uid'], 'alice');
      expect(call.args['pet'], newPetToMap(_draft));
      expect((call.args['pet']! as Map)['name'], 'Kaido');
    });

    test('a pending pet gets a local createdAt estimate until the server '
        'time arrives', () async {
      final _Setup s = _Setup();
      await s.listen();
      final PetWrite write =
          ((await s.repo.addPet(_draft)) as Ok<PetWrite>).value;

      s.service.emit('alice', [_doc(write.petId, 'Kaido', pending: true)]);
      await _settle();
      final Pet pending = (s.states.last as PetsReady).pets.single;
      expect(pending.createdAt, isNotNull);

      final DateTime server = DateTime(2026, 11, 16, 9);
      s.service.emit('alice', [_doc(write.petId, 'Kaido', createdAt: server)]);
      await _settle();
      expect((s.states.last as PetsReady).pets.single.createdAt, server);
    });

    test('20 pets → limitReached, nothing written', () async {
      final _Setup s = _Setup();
      await s.listen();
      s.service.emit('alice', [
        for (int i = 0; i < 20; i++)
          _doc('p$i', 'Pet $i', createdAt: DateTime(2026, 1, i + 1)),
      ]);
      await _settle();

      final Result<PetWrite> result = await s.repo.addPet(_draft);

      expect(
        ((result as Error<PetWrite>).error as PetException).error,
        PetError.limitReached,
      );
      expect(s.service.callsTo('addPet'), isEmpty);
    });

    test('19 pets → the 20th is written', () async {
      final _Setup s = _Setup();
      await s.listen();
      s.service.emit('alice', [
        for (int i = 0; i < 19; i++)
          _doc('p$i', 'Pet $i', createdAt: DateTime(2026, 1, i + 1)),
      ]);
      await _settle();

      expect(await s.repo.addPet(_draft), isA<Ok<PetWrite>>());
    });

    test('signed out → notSignedIn', () async {
      final _Setup s = _Setup(signedIn: null);
      final Result<PetWrite> result = await s.repo.addPet(_draft);
      expect(
        ((result as Error<PetWrite>).error as PetException).error,
        PetError.notSignedIn,
      );
    });

    test('Rules say no → notAllowed, logged without the name', () async {
      final _Setup s = _Setup()..service.failWith = 'permission-denied';
      final Result<PetWrite> result = await s.repo.addPet(_draft);

      expect(
        ((result as Error<PetWrite>).error as PetException).error,
        PetError.notAllowed,
      );
      expect(s.logs.single, 'Pet add failed (permission-denied)');
      expect(s.logs.join(), isNot(contains('Kaido')));
    });
  });

  group('offline-first writes', () {
    test('not confirmed in time but on the phone → ok(pendingSync)', () async {
      final _Setup s = _Setup();
      s.service
        ..hold = Completer<void>()
        ..pendingLocally = true;

      final Result<PetWrite> result = await s.repo.addPet(_draft);

      expect((result as Ok<PetWrite>).value.pendingSync, isTrue);
      s.service.hold!.complete();
      await _settle();
      expect(s.logs, isEmpty);
    });

    test(
      'a later failure of a pending write is logged with the code only',
      () async {
        final _Setup s = _Setup();
        s.service
          ..hold = Completer<void>()
          ..pendingLocally = true;
        await s.repo.addPet(_draft);

        s.service.hold!.completeError(Exception('permission-denied'));
        await _settle();

        expect(s.logs.single, startsWith('Pet add failed after it was saved'));
        expect(s.logs.single, isNot(contains('Kaido')));
      },
    );

    test('not confirmed and not on the phone → timeout', () async {
      final _Setup s = _Setup();
      s.service.hold = Completer<void>();

      final Result<PetWrite> result = await s.repo.addPet(_draft);

      expect(
        ((result as Error<PetWrite>).error as PetException).error,
        PetError.timeout,
      );
      expect(s.logs.single, 'Pet add timed out');
    });

    test('update, passed away and delete use the same rule', () async {
      final _Setup s = _Setup();
      s.service
        ..hold = Completer<void>()
        ..pendingLocally = true;
      const Pet pet = Pet(id: 'p1', name: 'Kaido', species: Species.dog);

      for (final Future<Result<PetWrite>> action in [
        s.repo.updatePet(
          pet,
          const PetDraft(name: 'Kai', species: Species.dog),
        ),
        s.repo.markPassedAway(pet),
        s.repo.undoPassedAway(pet.copyWith(passedAway: true)),
        s.repo.deletePet(pet),
      ]) {
        expect(((await action) as Ok<PetWrite>).value.pendingSync, isTrue);
      }
      s.service.hold!.complete();
    });
  });

  group('updatePet', () {
    const Pet kaido = Pet(
      id: 'p1',
      name: 'Kaido',
      species: Species.dog,
      breed: 'Aspin',
      weightKg: 12,
    );

    test('sends only the changes; a cleared field is removed', () async {
      final _Setup s = _Setup();
      final Result<PetWrite> result = await s.repo.updatePet(
        kaido,
        const PetDraft(name: 'Kaido', species: Species.dog, weightKg: 13),
      );

      expect(result, isA<Ok<PetWrite>>());
      final call = s.service.callsTo('updatePet').single;
      expect(call.args['set'], {'weightKg': 13.0});
      expect(call.args['remove'], {'breed'});
    });

    test('nothing changed → no write', () async {
      final _Setup s = _Setup();
      await s.repo.updatePet(kaido, PetDraft.fromPet(kaido));
      expect(s.service.calls, isEmpty);
    });

    test('a passed-away pet can not be edited (BR-10)', () async {
      final _Setup s = _Setup();
      final Result<PetWrite> result = await s.repo.updatePet(
        kaido.copyWith(passedAway: true),
        const PetDraft(name: 'Kai', species: Species.dog),
      );
      expect(
        ((result as Error<PetWrite>).error as PetException).error,
        PetError.passedAway,
      );
      expect(s.service.calls, isEmpty);
    });
  });

  group('passed away (BR-10)', () {
    const Pet kaido = Pet(id: 'p1', name: 'Kaido', species: Species.dog);

    test('mark and undo set the flag', () async {
      final _Setup s = _Setup();
      await s.repo.markPassedAway(kaido);
      await s.repo.undoPassedAway(kaido.copyWith(passedAway: true));

      expect(
        s.service.callsTo('setPassedAway').map((c) => c.args['passedAway']),
        [true, false],
      );
    });

    test('marking twice writes nothing', () async {
      final _Setup s = _Setup();
      await s.repo.markPassedAway(kaido.copyWith(passedAway: true));
      await s.repo.undoPassedAway(kaido);
      expect(s.service.calls, isEmpty);
    });
  });

  group('deletePet (BR-09)', () {
    const Pet kaido = Pet(id: 'p1', name: 'Kaido', species: Species.dog);

    test('deletes the pet with its records in one batch', () async {
      final _Setup s = _Setup()..service.records = ['r1', 'r2'];
      expect(await s.repo.deletePet(kaido), isA<Ok<PetWrite>>());

      final call = s.service.callsTo('deletePet').single;
      expect(call.args['petId'], 'p1');
      expect(call.args['recordIds'], ['r1', 'r2']);
    });

    test('records read too slow → timeout, nothing deleted', () async {
      final _Setup s = _Setup()..service.holdRecords = Completer();
      final PetRepositoryFirestore repo = PetRepositoryFirestore(
        service: s.service,
        photos: s.photos,
        auth: s.auth,
        readLimit: const Duration(milliseconds: 20),
        log: s.logs.add,
      );

      final Result<PetWrite> result = await repo.deletePet(kaido);

      expect(
        ((result as Error<PetWrite>).error as PetException).error,
        PetError.timeout,
      );
      expect(s.service.callsTo('deletePet'), isEmpty);
    });
  });

  group('photos on this phone', () {
    const PreparedPhoto photo = PreparedPhoto('/cache/pet_photos/1.jpg');
    const Pet kaido = Pet(id: 'p1', name: 'Kaido', species: Species.dog);

    test('add: new id → photo file → write', () async {
      final _Setup s = _Setup();
      final PetWrite write =
          ((await s.repo.addPet(_draft, photo: photo)) as Ok<PetWrite>).value;

      expect(s.events, [
        'newPetId ${write.petId}',
        'savePhoto ${write.petId}',
        'write addPet',
      ]);
      expect(s.photos.saved[write.petId], photo.path);
    });

    test('add: the write fails → the photo file is deleted', () async {
      final _Setup s = _Setup()..service.failWith = 'permission-denied';
      await s.repo.addPet(_draft, photo: photo);

      expect(s.events.last, startsWith('deletePhoto '));
      expect(s.photos.saved, isEmpty);
    });

    test(
      'add: timeout and not on the phone → the photo file is deleted',
      () async {
        final _Setup s = _Setup()..service.hold = Completer<void>();
        await s.repo.addPet(_draft, photo: photo);
        expect(s.photos.saved, isEmpty);
      },
    );

    test(
      'add: pending → the photo stays; a later failure deletes it',
      () async {
        final _Setup s = _Setup();
        s.service
          ..hold = Completer<void>()
          ..pendingLocally = true;
        final PetWrite write =
            ((await s.repo.addPet(_draft, photo: photo)) as Ok<PetWrite>).value;
        expect(write.pendingSync, isTrue);
        expect(s.photos.saved, contains(write.petId));

        s.service.hold!.completeError(Exception('rejected'));
        await _settle();
        await _settle();

        expect(s.photos.saved, isEmpty);
      },
    );

    test('add: the photo save fails → photoFailed, nothing written', () async {
      final _Setup s = _Setup()..photos.failSave = true;
      final Result<PetWrite> result = await s.repo.addPet(_draft, photo: photo);

      expect(
        ((result as Error<PetWrite>).error as PetException).error,
        PetError.photoFailed,
      );
      expect(s.service.callsTo('addPet'), isEmpty);
    });

    test(
      'edit: the photo is replaced only after the update succeeds',
      () async {
        final _Setup s = _Setup();
        await s.repo.updatePet(
          kaido,
          const PetDraft(name: 'Kai', species: Species.dog),
          photo: const PhotoReplace(photo),
        );
        expect(s.events, ['write updatePet', 'savePhoto p1']);
      },
    );

    test('edit: a failed update leaves the old photo', () async {
      final _Setup s = _Setup()..service.failWith = 'permission-denied';
      await s.repo.updatePet(
        kaido,
        const PetDraft(name: 'Kai', species: Species.dog),
        photo: const PhotoReplace(photo),
      );
      expect(s.events, ['write updatePet']);
    });

    test('edit: a pending update replaces the photo', () async {
      final _Setup s = _Setup();
      s.service
        ..hold = Completer<void>()
        ..pendingLocally = true;
      await s.repo.updatePet(
        kaido,
        const PetDraft(name: 'Kai', species: Species.dog),
        photo: const PhotoReplace(photo),
      );
      expect(s.events, ['write updatePet', 'savePhoto p1']);
      s.service.hold!.complete();
    });

    test('edit: only the photo changed → no Firestore write', () async {
      final _Setup s = _Setup();
      final Result<PetWrite> result = await s.repo.updatePet(
        kaido,
        PetDraft.fromPet(kaido),
        photo: const PhotoReplace(photo),
      );
      expect(result, isA<Ok<PetWrite>>());
      expect(s.events, ['savePhoto p1']);
    });

    test('edit: remove photo deletes the file', () async {
      final _Setup s = _Setup();
      s.photos.saved['p1'] = 'old';
      await s.repo.updatePet(
        kaido,
        PetDraft.fromPet(kaido),
        photo: const PhotoRemove(),
      );
      expect(s.photos.saved, isEmpty);
      expect(await s.repo.photoFor('p1'), isNull);
    });

    test('delete: the photo goes after the pet', () async {
      final _Setup s = _Setup();
      s.photos.saved['p1'] = 'old';
      await s.repo.deletePet(kaido);
      expect(s.events, [
        'write deletePet',
        'deletePhoto p1',
        'deletePetRecordPhotos p1',
      ]);
    });

    test('delete fails → the photo stays', () async {
      final _Setup s = _Setup()..service.failWith = 'permission-denied';
      s.photos.saved['p1'] = 'old';
      await s.repo.deletePet(kaido);
      expect(s.photos.saved, contains('p1'));
    });
  });
}
