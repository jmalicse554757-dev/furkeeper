import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/data/services/notification_firestore_service.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';

class _Db extends Fake implements FirebaseFirestore {
  final _QueryCapture query = _QueryCapture();
  Stream<QuerySnapshot<Map<String, Object?>>> snapshots = const Stream.empty();
  final List<_Write> writes = [];

  @override
  CollectionReference<Map<String, Object?>> collection(String path) =>
      _Collection(this, path);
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

  @override
  Query<Map<String, Object?>> orderBy(Object field, {bool descending = false}) {
    db.query
      ..path = path
      ..orderBy = field.toString()
      ..descending = descending;
    return _Query(db);
  }
}

// ignore: subtype_of_sealed_class
class _Query extends Fake implements Query<Map<String, Object?>> {
  _Query(this.db);
  final _Db db;

  @override
  Query<Map<String, Object?>> limit(int value) {
    db.query.limit = value;
    return this;
  }

  @override
  Stream<QuerySnapshot<Map<String, Object?>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => db.snapshots;
}

// ignore: subtype_of_sealed_class
class _Document extends Fake
    implements DocumentReference<Map<String, Object?>> {
  _Document(this.db, this.path);
  final _Db db;
  @override
  final String path;

  @override
  CollectionReference<Map<String, Object?>> collection(String name) =>
      _Collection(db, '$path/$name');

  @override
  Future<void> update(Map<Object, Object?> data) async {
    db.writes.add(_Write('update', path, data));
  }
}

class _QueryCapture {
  String? path;
  String? orderBy;
  bool? descending;
  int? limit;
}

class _Write {
  _Write(this.kind, this.path, this.data);
  final String kind;
  final String path;
  final Object? data;
}

class _Metadata extends Fake implements SnapshotMetadata {
  _Metadata(this.hasPendingWrites);
  @override
  final bool hasPendingWrites;
}

// ignore: subtype_of_sealed_class
class _Doc extends Fake implements QueryDocumentSnapshot<Map<String, Object?>> {
  _Doc(this.id, this.value, this.metadata);
  @override
  final String id;
  final Map<String, Object?> value;
  @override
  final SnapshotMetadata metadata;

  @override
  Map<String, Object?> data() => value;
}

class _Snapshot extends Fake implements QuerySnapshot<Map<String, Object?>> {
  _Snapshot(this.docs);
  @override
  final List<QueryDocumentSnapshot<Map<String, Object?>>> docs;
}

void main() {
  test(
    'watch is owner-scoped, newest-first, capped, and maps timestamps',
    () async {
      final _Db db = _Db()
        ..snapshots = Stream.value(
          _Snapshot([
            _Doc('n1', {
              'title': 'Report update',
              'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 5, 12)),
              'read': false,
            }, _Metadata(true)),
          ]),
        );

      final List<PetDoc> docs = await FirestoreNotificationService(db)
          .watch('alice')
          .first;

      expect(db.query.path, 'users/alice/notifications');
      expect(db.query.orderBy, 'createdAt');
      expect(db.query.descending, isTrue);
      expect(db.query.limit, 50);
      expect(docs, hasLength(1));
      expect(docs.single.id, 'n1');
      expect(docs.single.data['title'], 'Report update');
      expect(
        (docs.single.data['createdAt']! as DateTime).toUtc(),
        DateTime.utc(2026, 12, 5, 12),
      );
      expect(docs.single.hasPendingWrites, isTrue);
    },
  );

  test(
    'setRead changes only the selected owner notification read field',
    () async {
      final _Db db = _Db();
      await FirestoreNotificationService(db)
          .setRead(uid: 'alice', id: 'n1', read: true);

      expect(db.writes, hasLength(1));
      expect(db.writes.single.kind, 'update');
      expect(db.writes.single.path, 'users/alice/notifications/n1');
      expect(db.writes.single.data, {'read': true});
    },
  );
}
