import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';

class _Db extends Fake implements FirebaseFirestore {
  final List<_Batch> batches = [];
  final Map<String, GetOptions?> reads = {};

  @override
  CollectionReference<Map<String, Object?>> collection(String path) =>
      _Collection(this, path);

  @override
  WriteBatch batch() {
    final _Batch batch = _Batch();
    batches.add(batch);
    return batch;
  }
}

// ignore: subtype_of_sealed_class
class _Collection extends Fake
    implements CollectionReference<Map<String, Object?>> {
  _Collection(this.db, this.path);

  final _Db db;
  @override
  final String path;

  @override
  DocumentReference<Map<String, Object?>> doc([String? id]) =>
      _Document(db, '$path/${id ?? 'generated'}');
}

// ignore: subtype_of_sealed_class
class _Document extends Fake
    implements DocumentReference<Map<String, Object?>> {
  _Document(this.db, this.path);

  final _Db db;
  @override
  final String path;

  @override
  String get id => path.split('/').last;

  @override
  CollectionReference<Map<String, Object?>> collection(String name) =>
      _Collection(db, '$path/$name');

  @override
  Future<DocumentSnapshot<Map<String, Object?>>> get([
    GetOptions? options,
  ]) async {
    db.reads[path] = options;
    return _Snapshot(id, _Metadata(true), true);
  }
}

class _Write {
  _Write(this.kind, this.path, this.data, [this.options]);

  final String kind;
  final String path;
  final Object? data;
  final SetOptions? options;
}

class _Batch extends Fake implements WriteBatch {
  final List<_Write> writes = [];
  int commitCalls = 0;

  @override
  WriteBatch set<T>(
    DocumentReference<T> document,
    T data, [
    SetOptions? options,
  ]) {
    writes.add(_Write('set', document.path, data, options));
    return this;
  }

  @override
  void update<T>(DocumentReference<T> document, T data) {
    writes.add(_Write('update', document.path, data));
  }

  @override
  void delete(DocumentReference<Object?> document) {
    writes.add(_Write('delete', document.path, null));
  }

  @override
  Future<void> commit() async {
    commitCalls++;
  }
}

class _Metadata extends Fake implements SnapshotMetadata {
  _Metadata(this.hasPendingWrites);

  @override
  final bool hasPendingWrites;
}

// ignore: subtype_of_sealed_class
class _Snapshot extends Fake implements DocumentSnapshot<Map<String, Object?>> {
  _Snapshot(this.id, this.metadata, this.exists);

  @override
  final String id;
  @override
  final SnapshotMetadata metadata;
  @override
  final bool exists;

  @override
  Map<String, Object?>? data() => null;
}

void main() {
  test(
    'addPet writes pet and counter paths in one batch with server times',
    () async {
      final _Db db = _Db();
      await FirestorePetService(db).addPet(
        uid: 'ana',
        petId: 'pet-1',
        pet: const {'name': 'Mochi', 'species': 'cat'},
      );

      final _Batch batch = db.batches.single;
      expect(batch.commitCalls, 1);
      expect(batch.writes.map((w) => (w.kind, w.path)), [
        ('set', 'users/ana/pets/pet-1'),
        ('update', 'users/ana'),
      ]);
      final Map<String, Object?> pet =
          batch.writes[0].data! as Map<String, Object?>;
      expect(pet['name'], 'Mochi');
      expect(pet['species'], 'cat');
      expect(pet['createdAt'], isA<FieldValue>());
      expect(pet['updatedAt'], isA<FieldValue>());
      final Map<Object, Object?> counter =
          batch.writes[1].data! as Map<Object, Object?>;
      expect(counter['petCount'], isA<FieldValue>());
      expect(counter['lastPetId'], 'pet-1');
    },
  );

  test('memorial transitions set and remove passedAwayAt', () async {
    final _Db db = _Db();
    final FirestorePetService service = FirestorePetService(db);
    await service.setPassedAway(uid: 'ana', petId: 'pet-1', passedAway: true);
    await service.setPassedAway(uid: 'ana', petId: 'pet-1', passedAway: false);

    expect(db.batches, hasLength(2));
    final Map<Object, Object?> mark =
        db.batches[0].writes.single.data! as Map<Object, Object?>;
    expect(db.batches[0].writes.single.path, 'users/ana/pets/pet-1');
    expect(mark['passedAway'], isTrue);
    expect(mark['passedAwayAt'], isA<FieldValue>());
    expect(mark['updatedAt'], isA<FieldValue>());
    final Map<Object, Object?> undo =
        db.batches[1].writes.single.data! as Map<Object, Object?>;
    expect(undo['passedAway'], isFalse);
    expect(undo['passedAwayAt'], isA<FieldValue>());
    expect(undo['updatedAt'], isA<FieldValue>());
  });

  test(
    'deletePet uses 450 record chunks; pet and counter are only in last',
    () async {
      final _Db db = _Db();
      await FirestorePetService(db).deletePet(
        uid: 'ana',
        petId: 'pet-1',
        recordIds: [for (int i = 0; i < 451; i++) 'record-$i'],
      );

      expect(db.batches, hasLength(2));
      expect(db.batches.map((b) => b.writes.length), [450, 3]);
      expect(db.batches.map((b) => b.commitCalls), [1, 1]);
      expect(db.batches.first.writes.every((w) => w.kind == 'delete'), isTrue);
      expect(
        db.batches.first.writes.every(
          (w) => w.path.startsWith('users/ana/pets/pet-1/records/'),
        ),
        isTrue,
      );
      expect(
        db.batches.first.writes.map((w) => w.path),
        isNot(contains('users/ana/pets/pet-1')),
      );
      expect(
        db.batches.first.writes.map((w) => w.path),
        isNot(contains('users/ana')),
      );

      final List<_Write> last = db.batches.last.writes;
      expect(last[0].path, 'users/ana/pets/pet-1/records/record-450');
      expect(last[0].kind, 'delete');
      expect(last[1].path, 'users/ana/pets/pet-1');
      expect(last[1].kind, 'delete');
      expect(last[2].path, 'users/ana');
      expect(last[2].kind, 'update');
      final Map<Object, Object?> count = last[2].data! as Map<Object, Object?>;
      expect(count['petCount'], isA<FieldValue>());
      expect(count['lastPetId'], 'pet-1');
    },
  );

  test('pending-local checks use only the cache and report metadata', () async {
    final _Db db = _Db();
    final FirestorePetService service = FirestorePetService(db);

    expect(await service.petPendingLocally(uid: 'ana', petId: 'pet-1'), isTrue);
    expect(await service.counterPendingLocally('ana'), isTrue);
    expect(db.reads.keys, containsAll(['users/ana/pets/pet-1', 'users/ana']));
    expect(db.reads.values.every((o) => o?.source == Source.cache), isTrue);
  });
}
