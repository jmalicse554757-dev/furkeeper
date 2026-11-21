import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository_firestore.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/data/services/record_firestore_service.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/fake_record_service.dart';

const AppUser _alice = AppUser(uid: 'alice', email: 'alice@example.com');
const AppUser _bob = AppUser(uid: 'bob', email: 'bob@example.com');

const Pet _kaido = Pet(id: 'p1', name: 'Kaido', species: Species.dog);
const Pet _muning = Pet(id: 'p2', name: 'Muning', species: Species.cat);
const Pet _inMemory = Pet(
  id: 'p3',
  name: 'Bantay',
  species: Species.dog,
  passedAway: true,
);

Future<void> _settle() => Future<void>.delayed(Duration.zero);

RecordDoc _doc(String id, {String title = 'Deworming', DateTime? given}) =>
    RecordDoc(
      id: id,
      data: {
        'type': 'deworming',
        'title': title,
        'dateGiven': given ?? DateTime(2026, 11, 1),
      },
    );

final RecordDraft _draft = RecordDraft(
  type: RecordType.deworming,
  title: 'Deworming',
  dateGiven: DateTime(2026, 11, 2),
  nextDue: DateTime(2027, 2, 2),
);

PetRecord _record(String id, {String petId = 'p1', bool done = false}) =>
    PetRecord(
      id: id,
      petId: petId,
      type: RecordType.deworming,
      title: 'Deworming',
      dateGiven: DateTime(2026, 11, 2),
      nextDue: DateTime(2027, 2, 2),
      doneAt: done ? DateTime(2026, 11, 3) : null,
    );

class _Setup {
  _Setup({AppUser? signedIn = _alice}) {
    auth = AuthRepositoryFake(users: UserRepositoryFake(), signedIn: signedIn);
    repo = RecordRepositoryFirestore(
      service: service,
      photos: photos,
      auth: auth,
      pendingAfter: const Duration(milliseconds: 20),
      log: logs.add,
    );
  }

  final List<String> events = [];
  late final FakeRecordFirestoreService service = FakeRecordFirestoreService(
    events: events,
  );
  late final FakeRecordPhotoService photos = FakeRecordPhotoService(events);
  final List<String> logs = [];
  late final AuthRepositoryFake auth;
  late final RecordRepositoryFirestore repo;
  final List<RecordsState> states = [];

  Future<StreamSubscription<RecordsState>> listen(Set<String> petIds) async {
    final StreamSubscription<RecordsState> sub = repo
        .watchRecords(petIds)
        .listen(states.add);
    addTearDown(sub.cancel);
    await _settle();
    return sub;
  }

  Future<void> signInAs(AppUser user) async {
    auth.googleAccount = user;
    await auth.signInWithGoogle();
    await _settle();
  }
}

void main() {
  group('watchRecords', () {
    test('loading until every pet has a snapshot, then newest first', () async {
      final _Setup s = _Setup();
      await s.listen({'p1', 'p2'});
      expect(s.states.single, isA<RecordsLoading>());

      s.service.emit('alice', 'p1', [
        _doc('a', given: DateTime(2026, 1, 1)),
        _doc('b', given: DateTime(2026, 6, 1)),
      ]);
      await _settle();
      expect(s.states.last, isA<RecordsLoading>());

      s.service.emit('alice', 'p2', [], fromCache: true);
      await _settle();
      final RecordsReady ready = s.states.last as RecordsReady;
      expect(ready.of('p1').map((r) => r.id), ['b', 'a']);
      expect(ready.of('p2'), isEmpty);
      expect(ready.fromCache, isTrue);
      expect(ready.of('p1').first.petId, 'p1');
    });

    test('no pets or signed out = ready and empty', () async {
      final _Setup s = _Setup();
      await s.listen({});
      expect((s.states.single as RecordsReady).byPet, isEmpty);

      final _Setup out = _Setup(signedIn: null);
      await out.listen({'p1'});
      expect((out.states.single as RecordsReady).byPet, isEmpty);
      expect(out.service.listening, isEmpty);
    });

    test('an unreadable doc is skipped and logged by id only', () async {
      final _Setup s = _Setup();
      await s.listen({'p1'});
      s.service.emit('alice', 'p1', [
        _doc('a'),
        const RecordDoc(
          id: 'bad',
          data: {'type': 'surgery', 'title': 'Secret'},
        ),
      ]);
      await _settle();
      expect((s.states.last as RecordsReady).of('p1').map((r) => r.id), ['a']);
      expect(s.logs.single, contains('bad'));
      expect(s.logs.single, isNot(contains('Secret')));
    });

    test('a read error → failed, every pet stream stopped', () async {
      final _Setup s = _Setup();
      await s.listen({'p1', 'p2'});
      s.service.emitError('alice', 'p2', 'permission-denied');
      await _settle();
      expect((s.states.last as RecordsFailed).error.error, PetError.notAllowed);
      expect(s.service.listening, isEmpty);
    });

    test('switching user stops the old streams first', () async {
      final _Setup s = _Setup();
      await s.listen({'p1'});
      expect(s.service.listening, {'alice/p1'});
      await s.signInAs(_bob);
      expect(s.service.listening, {'bob/p1'});
      s.service.emit('alice', 'p1', [_doc('a')]);
      await _settle();
      expect(s.states.last, isA<RecordsLoading>());
    });

    test('cancel stops listening', () async {
      final _Setup s = _Setup();
      final StreamSubscription<RecordsState> sub = await s.listen({'p1'});
      await sub.cancel();
      expect(s.service.listening, isEmpty);
    });
  });

  group('addRecord', () {
    test('new id → photos → write (with the mapped draft)', () async {
      final _Setup s = _Setup();
      final Result<RecordWrite> result = await s.repo.addRecord(
        _kaido,
        _draft,
        photos: const [
          PreparedPhoto('/tmp/a.jpg'),
          PreparedPhoto('/tmp/b.jpg'),
        ],
      );
      final String id = (result as Ok<RecordWrite>).value.recordId;
      expect(s.events, [
        'newRecordId $id',
        'addRecordPhoto $id',
        'addRecordPhoto $id',
        'write addRecord',
      ]);
      final Map<String, Object?> written =
          s.service.callsTo('addRecord').single.args['record']!
              as Map<String, Object?>;
      expect(written['type'], 'deworming');
      expect(written['remind'], {'d3': true, 'd1': true, 'd0': true});
      expect(s.photos.of('p1', id), ['/tmp/a.jpg', '/tmp/b.jpg']);
    });

    test('BR-10: a pet in the memorial is read-only', () async {
      final _Setup s = _Setup();
      final Result<RecordWrite> result = await s.repo.addRecord(
        _inMemory,
        _draft,
      );
      expect(
        ((result as Error).error as PetException).error,
        PetError.passedAway,
      );
      expect(s.service.calls, isEmpty);
    });

    test('signed out → notSignedIn', () async {
      final _Setup s = _Setup(signedIn: null);
      final Result<RecordWrite> result = await s.repo.addRecord(_kaido, _draft);
      expect(
        ((result as Error).error as PetException).error,
        PetError.notSignedIn,
      );
    });

    test('a photo that fails to save stops the write', () async {
      final _Setup s = _Setup();
      s.photos.failSave = true;
      final Result<RecordWrite> result = await s.repo.addRecord(
        _kaido,
        _draft,
        photos: const [PreparedPhoto('/tmp/a.jpg')],
      );
      expect(
        ((result as Error).error as PetException).error,
        PetError.photoFailed,
      );
      expect(s.service.callsTo('addRecord'), isEmpty);
      expect(s.events.last, startsWith('deleteRecordPhotos'));
    });

    test('a denied write deletes the saved photos', () async {
      final _Setup s = _Setup();
      s.service.failWith = 'permission-denied';
      final Result<RecordWrite> result = await s.repo.addRecord(
        _kaido,
        _draft,
        photos: const [PreparedPhoto('/tmp/a.jpg')],
      );
      expect(
        ((result as Error).error as PetException).error,
        PetError.notAllowed,
      );
      expect(s.photos.saved, isEmpty);
      expect(s.logs.single, 'Record add failed (permission-denied)');
    });

    test('offline: pending on the phone → ok with pendingSync', () async {
      final _Setup s = _Setup();
      s.service
        ..hold = Completer<void>()
        ..pendingLocally = true;
      final Result<RecordWrite> result = await s.repo.addRecord(_kaido, _draft);
      expect((result as Ok<RecordWrite>).value.pendingSync, isTrue);
    });

    test('not confirmed and not on the phone → timeout', () async {
      final _Setup s = _Setup();
      s.service.hold = Completer<void>();
      final Result<RecordWrite> result = await s.repo.addRecord(_kaido, _draft);
      expect(((result as Error).error as PetException).error, PetError.timeout);
    });
  });

  group('updateRecord', () {
    test('writes only what changed', () async {
      final _Setup s = _Setup();
      final PetRecord record = _record('r1');
      await s.repo.updateRecord(
        _kaido,
        record,
        RecordDraft.fromRecord(record).copyWith(product: 'Drontal'),
      );
      final args = s.service.callsTo('updateRecord').single.args;
      expect(args['set'], {'product': 'Drontal'});
      expect(args['remove'], isEmpty);
    });

    test('nothing changed: no write, photo edit still applied', () async {
      final _Setup s = _Setup();
      final PetRecord record = _record('r1');
      s.photos.saved['p1/r1'] = ['/old/1.jpg', '/old/2.jpg'];
      final Result<RecordWrite> result = await s.repo.updateRecord(
        _kaido,
        record,
        RecordDraft.fromRecord(record),
        photos: RecordPhotoEdit(
          keep: [File('/old/2.jpg')],
          add: const [PreparedPhoto('/tmp/new.jpg')],
        ),
      );
      expect(result, isA<Ok<RecordWrite>>());
      expect(s.service.calls, isEmpty);
      expect(s.photos.of('p1', 'r1'), ['/old/2.jpg', '/tmp/new.jpg']);
    });

    test('a failed write leaves the photos alone', () async {
      final _Setup s = _Setup();
      s.service.failWith = 'unavailable';
      final PetRecord record = _record('r1');
      s.photos.saved['p1/r1'] = ['/old/1.jpg'];
      final Result<RecordWrite> result = await s.repo.updateRecord(
        _kaido,
        record,
        RecordDraft.fromRecord(record).copyWith(title: 'New'),
        photos: const RecordPhotoEdit(),
      );
      expect(((result as Error).error as PetException).error, PetError.offline);
      expect(s.photos.of('p1', 'r1'), ['/old/1.jpg']);
    });

    test('BR-10: memorial pet → passedAway, no write', () async {
      final _Setup s = _Setup();
      final PetRecord record = _record('r1', petId: 'p3');
      final Result<RecordWrite> result = await s.repo.updateRecord(
        _inMemory,
        record,
        RecordDraft.fromRecord(record).copyWith(title: 'New'),
      );
      expect(
        ((result as Error).error as PetException).error,
        PetError.passedAway,
      );
      expect(s.service.calls, isEmpty);
    });
  });

  group('deleteRecord', () {
    test('deletes the doc, then its photos', () async {
      final _Setup s = _Setup();
      s.photos.saved['p1/r1'] = ['/old/1.jpg'];
      final Result<RecordWrite> result = await s.repo.deleteRecord(
        _kaido,
        _record('r1'),
      );
      expect(result, isA<Ok<RecordWrite>>());
      expect(s.events, ['write deleteRecord', 'deleteRecordPhotos r1']);
    });

    test('a denied delete keeps the photos', () async {
      final _Setup s = _Setup();
      s.service.failWith = 'permission-denied';
      s.photos.saved['p1/r1'] = ['/old/1.jpg'];
      await s.repo.deleteRecord(_kaido, _record('r1'));
      expect(s.photos.of('p1', 'r1'), ['/old/1.jpg']);
    });

    test('offline: queued (gone from the cache) → pendingSync', () async {
      final _Setup s = _Setup();
      s.service
        ..hold = Completer<void>()
        ..pendingLocally = false;
      final Result<RecordWrite> result = await s.repo.deleteRecord(
        _kaido,
        _record('r1'),
      );
      expect((result as Ok<RecordWrite>).value.pendingSync, isTrue);
    });

    test('BR-10: memorial pet → passedAway', () async {
      final _Setup s = _Setup();
      final Result<RecordWrite> result = await s.repo.deleteRecord(
        _inMemory,
        _record('r1', petId: 'p3'),
      );
      expect(
        ((result as Error).error as PetException).error,
        PetError.passedAway,
      );
    });
  });

  group('markDone (BR-14)', () {
    test('one batch: old record id + the next record', () async {
      final _Setup s = _Setup();
      final RecordDraft next = _draft.copyWith(
        dateGiven: DateTime(2027, 2, 2),
        nextDue: DateTime(2027, 5, 2),
      );
      final Result<RecordWrite> result = await s.repo.markDone(
        _muning,
        _record('r1', petId: 'p2'),
        next,
      );
      final String nextId = (result as Ok<RecordWrite>).value.recordId;
      final args = s.service.callsTo('markDone').single.args;
      expect(args['recordId'], 'r1');
      expect(args['nextId'], nextId);
      expect((args['next']! as Map)['dateGiven'], DateTime(2027, 2, 2));
    });

    test('undo: one batch (doneAt removed, the new record deleted)', () async {
      final _Setup s = _Setup();
      final Result<RecordWrite> result = await s.repo.undoMarkDone(
        _kaido,
        _record('r1', done: true),
        'next1',
      );
      expect(result, isA<Ok<RecordWrite>>());
      final args = s.service.callsTo('undoMarkDone').single.args;
      expect(args['recordId'], 'r1');
      expect(args['nextId'], 'next1');
    });

    test('undo offline: pending on the phone → ok with pendingSync', () async {
      final _Setup s = _Setup();
      s.service
        ..hold = Completer<void>()
        ..pendingLocally = true;
      final Result<RecordWrite> result = await s.repo.undoMarkDone(
        _kaido,
        _record('r1', done: true),
        'next1',
      );
      expect((result as Ok<RecordWrite>).value.pendingSync, isTrue);
    });

    test('already done → no write', () async {
      final _Setup s = _Setup();
      final Result<RecordWrite> result = await s.repo.markDone(
        _kaido,
        _record('r1', done: true),
        _draft,
      );
      expect(result, isA<Ok<RecordWrite>>());
      expect(s.service.calls, isEmpty);
    });
  });

  test('photosFor lists the phone files', () async {
    final _Setup s = _Setup();
    s.photos.saved['p1/r1'] = ['/a.jpg'];
    expect((await s.repo.photosFor('p1', 'r1')).single.path, '/a.jpg');
  });
}
