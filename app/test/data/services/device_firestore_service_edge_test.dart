import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/data/services/device_firestore_service.dart';

class _Db extends Fake implements FirebaseFirestore {
  final List<_Batch> batches = [];
  final List<_Write> directWrites = [];
  GetOptions? queryOptions;
  QuerySnapshot<Map<String, Object?>> queryResult = _QuerySnapshot([]);

  @override
  CollectionReference<Map<String, Object?>> collection(String path) =>
      _Collection(this, path);

  @override
  WriteBatch batch() {
    final _Batch b = _Batch();
    batches.add(b);
    return b;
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

  @override
  Future<QuerySnapshot<Map<String, Object?>>> get([GetOptions? options]) async {
    db.queryOptions = options;
    return db.queryResult;
  }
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
  Future<void> set(Map<String, Object?> data, [SetOptions? options]) async {
    db.directWrites.add(_Write('set', path, data, options));
  }

  @override
  Future<void> update(Map<Object, Object?> data) async {
    db.directWrites.add(_Write('update', path, data));
  }

  @override
  Future<void> delete() async {
    db.directWrites.add(_Write('delete', path, null));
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
  int commits = 0;

  @override
  void update<T>(DocumentReference<T> document, T data) {
    writes.add(_Write('update', document.path, data));
  }

  @override
  Future<void> commit() async => commits++;
}

// ignore: subtype_of_sealed_class
class _Snapshot extends Fake
    implements QueryDocumentSnapshot<Map<String, Object?>> {
  _Snapshot(this.id, this.value, this.metadata);
  @override
  final String id;
  final Map<String, Object?> value;
  @override
  final SnapshotMetadata metadata;

  @override
  Map<String, Object?> data() => value;
}

class _Metadata extends Fake implements SnapshotMetadata {
  _Metadata(this.hasPendingWrites);
  @override
  final bool hasPendingWrites;
}

class _QuerySnapshot extends Fake
    implements QuerySnapshot<Map<String, Object?>> {
  _QuerySnapshot(this.docs);
  @override
  final List<QueryDocumentSnapshot<Map<String, Object?>>> docs;
}

void main() {
  test('listDevices uses server data and maps device timestamps', () async {
    final _Db db = _Db()
      ..queryResult = _QuerySnapshot([
        _Snapshot('device-a', {
          'model': 'Phone',
          'appVersion': '2.0',
          'signedInAt': Timestamp.fromDate(DateTime.utc(2026, 12, 5)),
          'lastSeenAt': Timestamp.fromDate(DateTime.utc(2026, 12, 6)),
          'revoked': false,
        }, _Metadata(true)),
      ]);

    final List<DeviceDoc> devices = await FirestoreDeviceService(db)
        .listDevices('alice');

    expect(db.queryOptions?.source, Source.server);
    expect(devices, hasLength(1));
    expect(devices.single.id, 'device-a');
    expect(devices.single.model, 'Phone');
    expect(devices.single.appVersion, '2.0');
    expect(devices.single.signedInAt!.toUtc(), DateTime.utc(2026, 12, 5));
    expect(devices.single.lastSeenAt!.toUtc(), DateTime.utc(2026, 12, 6));
    expect(devices.single.revoked, isFalse);
  });

  test(
    'sign-in and check-in use this owner device path and server fields',
    () async {
      final _Db db = _Db();
      final FirestoreDeviceService service = FirestoreDeviceService(db);

      await service.signIn(
        'alice',
        'A' * 20,
        model: 'Phone',
        appVersion: '2.0',
      );
      await service.checkIn(
        'alice',
        'A' * 20,
        model: 'Phone 2',
        appVersion: '2.1',
      );

      expect(db.directWrites.map((w) => (w.kind, w.path)), [
        ('set', 'users/alice/devices/${'A' * 20}'),
        ('update', 'users/alice/devices/${'A' * 20}'),
      ]);
      final Map<String, Object?> signIn =
          db.directWrites[0].data! as Map<String, Object?>;
      expect(signIn['model'], 'Phone');
      expect(signIn['appVersion'], '2.0');
      expect(signIn['signedInAt'], isA<FieldValue>());
      expect(signIn['lastSeenAt'], isA<FieldValue>());
      expect(signIn['revoked'], isFalse);
      final Map<Object, Object?> checkIn =
          db.directWrites[1].data! as Map<Object, Object?>;
      expect(checkIn, {
        'model': 'Phone 2',
        'appVersion': '2.1',
        'lastSeenAt': isA<FieldValue>(),
      });
    },
  );

  test('revoke batches only requested device docs and remove deletes one owner doc', () async {
    final _Db db = _Db();
    final FirestoreDeviceService service = FirestoreDeviceService(db);
    await service.revoke('alice', ['device-a', 'device-b']);
    await service.remove('alice', 'device-a');

    expect(db.batches, hasLength(1));
    expect(db.batches.single.commits, 1);
    expect(db.batches.single.writes.map((w) => (w.kind, w.path)), [
      ('update', 'users/alice/devices/device-a'),
      ('update', 'users/alice/devices/device-b'),
    ]);
    expect(
      db.batches.single.writes.map((w) => w.data),
      everyElement({'revoked': true}),
    );
    expect(db.directWrites.single.kind, 'delete');
    expect(db.directWrites.single.path, 'users/alice/devices/device-a');
  });
}
