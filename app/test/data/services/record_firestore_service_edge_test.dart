import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/data/services/record_firestore_service.dart';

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
    'addRecord keeps the suggested shape at its nested path with server times',
    () async {
      final _Db db = _Db();
      await FirestoreRecordService(db).addRecord(
        uid: 'ana',
        petId: 'pet-1',
        recordId: 'record-1',
        record: {
          'type': 'vaccine',
          'title': 'Rabies',
          'dateGiven': DateTime.utc(2026, 11, 1),
          'nextDue': DateTime.utc(2027, 11, 1),
          'suggested': true,
        },
      );

      final _Batch batch = db.batches.single;
      expect(batch.commitCalls, 1);
      expect(batch.writes.single.kind, 'set');
      expect(batch.writes.single.path, 'users/ana/pets/pet-1/records/record-1');
      final Map<String, Object?> record =
          batch.writes.single.data! as Map<String, Object?>;
      expect(record['type'], 'vaccine');
      expect(record['title'], 'Rabies');
      expect(record['dateGiven'], DateTime.utc(2026, 11, 1));
      expect(record['nextDue'], DateTime.utc(2027, 11, 1));
      expect(record['suggested'], isTrue);
      expect(record['createdAt'], isA<FieldValue>());
      expect(record['updatedAt'], isA<FieldValue>());
    },
  );

  test(
    'update removes cleared fields and delete uses the same nested record path',
    () async {
      final _Db db = _Db();
      final FirestoreRecordService service = FirestoreRecordService(db);

      await service.updateRecord(
        uid: 'ana',
        petId: 'pet-1',
        recordId: 'record-1',
        set: const {'title': 'Updated'},
        remove: const {'product'},
      );
      await service.deleteRecord(
        uid: 'ana',
        petId: 'pet-1',
        recordId: 'record-1',
      );

      final _Write update = db.batches[0].writes.single;
      expect(update.path, 'users/ana/pets/pet-1/records/record-1');
      expect(update.kind, 'update');
      final Map<Object, Object?> fields = update.data! as Map<Object, Object?>;
      expect(fields['title'], 'Updated');
      expect(fields['product'], isA<FieldValue>());
      expect(fields['updatedAt'], isA<FieldValue>());
      final _Write delete = db.batches[1].writes.single;
      expect(delete.path, 'users/ana/pets/pet-1/records/record-1');
      expect(delete.kind, 'delete');
    },
  );

  test(
    'markDone and undo update/delete the two records in separate batches',
    () async {
      final _Db db = _Db();
      final FirestoreRecordService service = FirestoreRecordService(db);
      await service.markDone(
        uid: 'ana',
        petId: 'pet-1',
        recordId: 'record-1',
        nextId: 'record-2',
        next: {
          'type': 'vaccine',
          'title': 'Rabies',
          'dateGiven': DateTime.utc(2027, 11, 1),
          'suggested': true,
        },
      );
      await service.undoMarkDone(
        uid: 'ana',
        petId: 'pet-1',
        recordId: 'record-1',
        nextId: 'record-2',
      );

      expect(db.batches, hasLength(2));
      final List<_Write> mark = db.batches[0].writes;
      expect(mark.map((w) => (w.kind, w.path)), [
        ('update', 'users/ana/pets/pet-1/records/record-1'),
        ('set', 'users/ana/pets/pet-1/records/record-2'),
      ]);
      final Map<Object, Object?> done = mark[0].data! as Map<Object, Object?>;
      expect(done['doneAt'], isA<FieldValue>());
      expect(done['updatedAt'], isA<FieldValue>());
      final Map<String, Object?> next = mark[1].data! as Map<String, Object?>;
      expect(next['dateGiven'], DateTime.utc(2027, 11, 1));
      expect(next['suggested'], isTrue);
      expect(next['createdAt'], isA<FieldValue>());
      expect(next['updatedAt'], isA<FieldValue>());

      final List<_Write> undo = db.batches[1].writes;
      expect(undo.map((w) => (w.kind, w.path)), [
        ('update', 'users/ana/pets/pet-1/records/record-1'),
        ('delete', 'users/ana/pets/pet-1/records/record-2'),
      ]);
      final Map<Object, Object?> undone = undo[0].data! as Map<Object, Object?>;
      expect(undone['doneAt'], isA<FieldValue>());
      expect(undone['updatedAt'], isA<FieldValue>());
    },
  );

  test('record pending-local query uses cache metadata only', () async {
    final _Db db = _Db();
    final bool pending = await FirestoreRecordService(db)
        .recordPendingLocally(uid: 'ana', petId: 'pet-1', recordId: 'record-1');

    expect(pending, isTrue);
    expect(db.reads, hasLength(1));
    expect(db.reads.keys.single, 'users/ana/pets/pet-1/records/record-1');
    expect(db.reads.values.single?.source, Source.cache);
  });
}
