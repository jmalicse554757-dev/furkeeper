import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/data/services/user_firestore_service.dart';

class _Db extends Fake implements FirebaseFirestore {
  final List<_Batch> batches = [];
  final List<_Write> directWrites = [];
  final List<_Tx> transactions = [];
  int maxAttempts = 0;
  int generatedId = 0;

  @override
  CollectionReference<Map<String, Object?>> collection(String path) =>
      _Collection(this, path);

  @override
  WriteBatch batch() {
    final _Batch batch = _Batch();
    batches.add(batch);
    return batch;
  }

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> action, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    // The fake completes immediately; the service uses the default timeout.
    this.maxAttempts = maxAttempts;
    final _Tx tx = _Tx();
    transactions.add(tx);
    return action(tx);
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
      _Document(db, '$path/${id ?? 'auto-${++db.generatedId}'}');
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
  Future<void> update(Map<Object, Object?> data) async {
    db.directWrites.add(_Write('update', path, data));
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
  Future<void> commit() async {
    commitCalls++;
  }
}

class _Tx extends Fake implements Transaction {
  final List<String> readPaths = [];
  final List<_Write> writes = [];

  @override
  Future<DocumentSnapshot<T>> get<T>(DocumentReference<T> document) async {
    readPaths.add(document.path);
    return _Snapshot<T>(document.id, true, _Metadata(false));
  }

  @override
  Transaction update(
    DocumentReference<Object?> document,
    Map<Object, Object?> data,
  ) {
    writes.add(_Write('update', document.path, data));
    return this;
  }
}

class _Metadata extends Fake implements SnapshotMetadata {
  _Metadata(this.hasPendingWrites);

  @override
  final bool hasPendingWrites;
}

// ignore: subtype_of_sealed_class
class _Snapshot<T> extends Fake implements DocumentSnapshot<T> {
  _Snapshot(this.id, this.exists, this.metadata);

  @override
  final String id;
  @override
  final bool exists;
  @override
  final SnapshotMetadata metadata;

  @override
  T? data() => null;
}

void main() {
  test(
    'createUserWithConsent writes exact owner paths and timestamps together',
    () async {
      final _Db db = _Db();
      await FirestoreUserService(db).createUserWithConsent(
        uid: 'ana',
        version: 'v1',
        user: const {'name': 'Ana', 'email': 'ana@example.test'},
        consent: const {'terms': true, 'dataProcessing': true},
      );

      expect(db.batches, hasLength(1));
      final _Batch batch = db.batches.single;
      expect(batch.commitCalls, 1);
      expect(batch.writes.map((w) => (w.kind, w.path)), [
        ('set', 'users/ana/consents/v1'),
        ('set', 'users/ana'),
      ]);
      expect(batch.writes[0].data, {
        'terms': true,
        'dataProcessing': true,
        'acceptedAt': isA<FieldValue>(),
      });
      expect(batch.writes[1].data, {
        'name': 'Ana',
        'email': 'ana@example.test',
        'createdAt': isA<FieldValue>(),
      });
    },
  );

  test(
    'optional consent updates the owner setting and appends its log together',
    () async {
      final _Db db = _Db();
      await FirestoreUserService(db)
          .setOptionalConsent(uid: 'ana', key: 'tips', value: false);

      final _Batch batch = db.batches.single;
      expect(batch.commitCalls, 1);
      expect(batch.writes.map((w) => (w.kind, w.path)), [
        ('update', 'users/ana'),
        ('set', 'users/ana/consentChanges/auto-1'),
      ]);
      expect(batch.writes[0].data, {'settings.tips': false});
      expect(batch.writes[1].data, {
        'key': 'tips',
        'value': false,
        'at': isA<FieldValue>(),
      });
    },
  );

  test(
    'updateUser scopes to uid and encodes cleared fields as deletes',
    () async {
      final _Db db = _Db();
      await FirestoreUserService(db).updateUser(
        'ana',
        const {'name': 'Ana M.'},
        remove: const {'city', 'phone'},
      );

      expect(db.directWrites, hasLength(1));
      final _Write write = db.directWrites.single;
      expect(write.path, 'users/ana');
      expect(write.kind, 'update');
      final Map<Object, Object?> data = write.data! as Map<Object, Object?>;
      expect(data['name'], 'Ana M.');
      expect(data.keys, containsAll(['city', 'phone']));
      expect(data['city'], isA<FieldValue>());
      expect(data['phone'], isA<FieldValue>());
    },
  );

  test(
    'deletion request uses one transaction; cancellation clears its field',
    () async {
      final _Db db = _Db();
      final FirestoreUserService service = FirestoreUserService(db);

      await service.setDeletionRequested('ana', requested: true);
      expect(db.maxAttempts, 1);
      expect(db.transactions.single.readPaths, ['users/ana']);
      expect(db.transactions.single.writes.single.path, 'users/ana');
      expect(db.transactions.single.writes.single.data, {
        'deletionRequestedAt': isA<FieldValue>(),
      });

      await service.setDeletionRequested('ana', requested: false);
      final _Write cancel = db.directWrites.single;
      expect(cancel.path, 'users/ana');
      expect(cancel.data, {'deletionRequestedAt': isA<FieldValue>()});
    },
  );
}
