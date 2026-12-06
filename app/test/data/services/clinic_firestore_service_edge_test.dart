import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/data/services/clinic_firestore_service.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';

class _Db extends Fake implements FirebaseFirestore {
  final List<_Write> writes = [];
  final List<String> documentReads = [];
  final _QueryCapture query = _QueryCapture();
  QuerySnapshot<Map<String, Object?>> queryResult = _QuerySnapshot([]);
  final Map<String, DocumentSnapshot<Map<String, Object?>>> documents = {};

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
    db.query.path = path;
    db.query.orderBy = field.toString();
    db.query.descending = descending;
    return _Query(db);
  }
}

// ignore: subtype_of_sealed_class
class _Query extends Fake implements Query<Map<String, Object?>> {
  _Query(this.db);
  final _Db db;

  @override
  Query<Map<String, Object?>> startAt(Iterable<Object?> values) {
    db.query.startAt = values.toList();
    return this;
  }

  @override
  Query<Map<String, Object?>> endAt(Iterable<Object?> values) {
    db.query.endAt = values.toList();
    return this;
  }

  @override
  Query<Map<String, Object?>> limit(int limit) {
    db.query.limit = limit;
    return this;
  }

  @override
  Future<QuerySnapshot<Map<String, Object?>>> get([
    GetOptions? options,
  ]) async => db.queryResult;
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
    db.documentReads.add(path);
    return db.documents[path] ?? _Snapshot(id, null, false, _Metadata(false));
  }

  @override
  Future<void> set(Map<String, Object?> data, [SetOptions? options]) async {
    db.writes.add(_Write('set', path, data));
  }
}

class _QueryCapture {
  String? path;
  String? orderBy;
  bool? descending;
  List<Object?>? startAt;
  List<Object?>? endAt;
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
class _Snapshot extends Fake implements DocumentSnapshot<Map<String, Object?>> {
  _Snapshot(this.id, this.value, this.exists, this.metadata);
  @override
  final String id;
  final Map<String, Object?>? value;
  @override
  final bool exists;
  @override
  final SnapshotMetadata metadata;

  @override
  Map<String, Object?>? data() => value;
}

// ignore: subtype_of_sealed_class
class _QueryDoc extends Fake
    implements QueryDocumentSnapshot<Map<String, Object?>> {
  _QueryDoc(this.id, this.value, this.metadata);
  @override
  final String id;
  final Map<String, Object?> value;
  @override
  final SnapshotMetadata metadata;

  @override
  Map<String, Object?> data() => value;
}

class _QuerySnapshot extends Fake
    implements QuerySnapshot<Map<String, Object?>> {
  _QuerySnapshot(this.docs);
  @override
  final List<QueryDocumentSnapshot<Map<String, Object?>>> docs;
}

void main() {
  test(
    'prefix query uses geohash bounds, limit, and maps Firestore values',
    () async {
      final _Db db = _Db()
        ..queryResult = _QuerySnapshot([
          _QueryDoc('c1', {
            'name': 'Clinic',
            'geo': {
              'geohash': 'abc123',
              'point': const GeoPoint(7.1, 125.6),
              'updatedAt': Timestamp.fromDate(DateTime.utc(2026, 12, 5)),
            },
          }, _Metadata(true)),
        ]);

      final List<PetDoc> clinics = await FirestoreClinicService(db)
          .byGeohashPrefix('abc');

      expect(db.query.path, 'clinics');
      expect(db.query.orderBy, 'geo.geohash');
      expect(db.query.descending, isFalse);
      expect(db.query.startAt, ['abc']);
      expect(db.query.endAt, ['abc']);
      expect(db.query.limit, clinicsPerQuery); // F5: 50
      expect(clinics, hasLength(1));
      expect(clinics.single.id, 'c1');
      expect(clinics.single.hasPendingWrites, isTrue);
      final Map<String, Object?> geo =
          clinics.single.data['geo']! as Map<String, Object?>;
      expect(geo['point'], {'lat': 7.1, 'lng': 125.6});
      expect(
        (geo['updatedAt']! as DateTime).toUtc(),
        DateTime.utc(2026, 12, 5),
      );
    },
  );

  test(
    'get reads the requested clinic path and returns null when missing',
    () async {
      final _Db db = _Db()
        ..documents['clinics/c1'] = _Snapshot(
          'c1',
          {'name': 'Clinic'},
          true,
          _Metadata(false),
        );
      final FirestoreClinicService service = FirestoreClinicService(db);

      expect((await service.get('c1'))?.data, {'name': 'Clinic'});
      expect(await service.get('missing'), isNull);
      expect(db.documentReads, ['clinics/c1', 'clinics/missing']);
    },
  );

  test(
    'flag uses clinic and user path, timestamp, and omits an empty note',
    () async {
      final _Db db = _Db();
      final FirestoreClinicService service = FirestoreClinicService(db);
      await service.addFlag(
        clinicId: 'c1',
        uid: 'alice',
        reason: 'wrong_info',
        note: 'Old phone number',
      );
      await service.addFlag(clinicId: 'c2', uid: 'bob', reason: 'closed');

      expect(db.writes.map((w) => (w.kind, w.path)), [
        ('set', 'clinics/c1/flags/alice'),
        ('set', 'clinics/c2/flags/bob'),
      ]);
      final Map<String, Object?> first =
          db.writes[0].data! as Map<String, Object?>;
      expect(first['reason'], 'wrong_info');
      expect(first['note'], 'Old phone number');
      expect(first['createdAt'], isA<FieldValue>());
      final Map<String, Object?> second =
          db.writes[1].data! as Map<String, Object?>;
      expect(second['reason'], 'closed');
      expect(second.containsKey('note'), isFalse);
      expect(second['createdAt'], isA<FieldValue>());
    },
  );
}
