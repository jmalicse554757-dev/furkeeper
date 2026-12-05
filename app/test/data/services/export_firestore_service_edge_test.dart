import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/data/services/export_firestore_service.dart';

class _FakeFirestore extends Fake implements FirebaseFirestore {
  final List<String> collectionReads = [];
  final List<String> documentReads = [];

  @override
  CollectionReference<Map<String, Object?>> collection(String path) =>
      _FakeCollection(this, path);
}

// ignore: subtype_of_sealed_class
class _FakeCollection extends Fake
    implements CollectionReference<Map<String, Object?>> {
  _FakeCollection(this.db, this.path);

  final _FakeFirestore db;
  @override
  final String path;

  @override
  DocumentReference<Map<String, Object?>> doc([String? id]) =>
      _FakeDocument(db, '$path/${id ?? 'generated'}');

  @override
  Future<QuerySnapshot<Map<String, Object?>>> get([GetOptions? options]) async {
    db.collectionReads.add(path);
    final List<QueryDocumentSnapshot<Map<String, Object?>>> docs =
        switch (path) {
          'users/alice/pets' => [
            _FakeSnapshot('pet-1', {'name': 'Mochi'}),
          ],
          'users/alice/pets/pet-1/records' => [
            _FakeSnapshot('record-1', {
              'title': 'Vaccine',
              'at': Timestamp.fromDate(DateTime.utc(2026, 12, 1)),
            }),
          ],
          'users/alice/consents' => [
            _FakeSnapshot('v1', {'terms': true}),
          ],
          'users/alice/consentChanges' => [
            _FakeSnapshot('change-1', {'key': 'tips', 'value': false}),
          ],
          'users/alice/devices' => [
            _FakeSnapshot('device-1', {'model': 'Phone'}),
          ],
          'users/alice/notifications' => [
            _FakeSnapshot('note-1', {'kind': 'update', 'read': false}),
          ],
          _ => <QueryDocumentSnapshot<Map<String, Object?>>>[],
        };
    return _FakeQuerySnapshot(docs);
  }
}

// ignore: subtype_of_sealed_class
class _FakeDocument extends Fake
    implements DocumentReference<Map<String, Object?>> {
  _FakeDocument(this.db, this.path);

  final _FakeFirestore db;
  @override
  final String path;

  @override
  String get id => path.split('/').last;

  @override
  CollectionReference<Map<String, Object?>> collection(String name) =>
      _FakeCollection(db, '$path/$name');

  @override
  Future<DocumentSnapshot<Map<String, Object?>>> get([
    GetOptions? options,
  ]) async {
    db.documentReads.add(path);
    return _FakeSnapshot(id, path == 'users/alice' ? {'name': 'Alice'} : null);
  }
}

// ignore: subtype_of_sealed_class
class _FakeSnapshot extends Fake
    implements QueryDocumentSnapshot<Map<String, Object?>> {
  _FakeSnapshot(this.id, this.value);

  @override
  final String id;
  final Map<String, Object?>? value;

  @override
  bool get exists => value != null;

  @override
  Map<String, Object?> data() => value ?? const {};
}

class _FakeQuerySnapshot extends Fake
    implements QuerySnapshot<Map<String, Object?>> {
  _FakeQuerySnapshot(this.docs);

  @override
  final List<QueryDocumentSnapshot<Map<String, Object?>>> docs;
}

void main() {
  test(
    'export reads the requested owner and every implemented subcollection',
    () async {
      final _FakeFirestore db = _FakeFirestore();
      final FirestoreExportService service = FirestoreExportService(db);

      final ExportSnapshot result = await service.read('alice');

      expect(db.documentReads, ['users/alice']);
      expect(
        db.collectionReads,
        containsAll([
          'users/alice/pets',
          'users/alice/consents',
          'users/alice/consentChanges',
          'users/alice/devices',
          'users/alice/pets/pet-1/records',
          'users/alice/notifications',
        ]),
      );
      expect(db.collectionReads, hasLength(6));
      expect(db.collectionReads, everyElement(startsWith('users/alice/')));
      expect(result.user, {'name': 'Alice'});
      expect(result.consents.single.id, 'v1');
      expect(result.consentChanges.single.id, 'change-1');
      expect(result.devices.single.id, 'device-1');
      expect(result.pets.single.pet.id, 'pet-1');
      expect(result.pets.single.records.single.id, 'record-1');
      expect(result.notifications.single.data, {
        'kind': 'update',
        'read': false,
      });
      expect(
        (result.pets.single.records.single.data['at'] as DateTime).toUtc(),
        DateTime.utc(2026, 12, 1),
      );
    },
  );

  test(
    'reads every users subcollection in Rules, including notifications',
    () async {
      final _FakeFirestore db = _FakeFirestore();
      await FirestoreExportService(db).read('alice');
      expect(db.collectionReads, contains('users/alice/notifications'));
    },
  );
}
