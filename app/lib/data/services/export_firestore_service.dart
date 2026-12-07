import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:furkeeper/data/services/service_exception.dart';

/// One doc read for the export: its id and plain data (Timestamps are
/// DateTime).
class ExportDoc {
  const ExportDoc(this.id, this.data);

  final String id;
  final Map<String, Object?> data;
}

/// A pet and its records.
class ExportPet {
  const ExportPet(this.pet, this.records);

  final ExportDoc pet;
  final List<ExportDoc> records;
}

/// Everything Download my data puts in the file, read from the server.
class ExportSnapshot {
  const ExportSnapshot({
    required this.user,
    required this.consents,
    required this.consentChanges,
    required this.devices,
    required this.pets,
    required this.notifications,
    required this.reports,
  });

  final Map<String, Object?> user;
  final List<ExportDoc> consents;
  final List<ExportDoc> consentChanges;
  final List<ExportDoc> devices;
  final List<ExportPet> pets;

  /// `users/{uid}/notifications` (in-app Updates; X8, Codex C15).
  final List<ExportDoc> notifications;

  /// The user's own `reports` (uid == theirs; X8, BR-35). Feedback is
  /// write-only and never read back, so it is not in the file.
  final List<ExportDoc> reports;
}

/// Firestore reads for Download my data (BR-35) and its daily counter. No
/// logic here.
abstract interface class ExportFirestoreService {
  /// `counters/{counterId}.exports` from the server (0 when missing).
  Future<int> exportsToday(String counterId);

  /// `counters/{counterId}.exports` +1, as a transaction so it fails at
  /// once offline instead of waiting in the queue (Rules: at most 1, a
  /// verified email and a sign-in ≤ 5 min ago).
  Future<void> bumpExports(String counterId);

  /// The user's own data, from the server.
  Future<ExportSnapshot> read(String uid);
}

class FirestoreExportService implements ExportFirestoreService {
  FirestoreExportService(this._db);

  final FirebaseFirestore _db;

  static const GetOptions _server = GetOptions(source: Source.server);

  DocumentReference<Map<String, Object?>> _user(String uid) =>
      _db.collection('users').doc(uid);

  static Object? _plain(Object? value) => switch (value) {
    Timestamp() => value.toDate(),
    Map() => {
      for (final MapEntry<Object?, Object?> e in value.entries)
        e.key.toString(): _plain(e.value),
    },
    List() => [for (final Object? v in value) _plain(v)],
    _ => value,
  };

  static ExportDoc _doc(DocumentSnapshot<Map<String, Object?>> s) =>
      ExportDoc(s.id, _plain(s.data() ?? const {}) as Map<String, Object?>);

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseException catch (error) {
      throw ServiceException(ServiceSource.firestore, error.code);
    }
  }

  Future<List<ExportDoc>> _list(Query<Map<String, Object?>> c) async {
    final QuerySnapshot<Map<String, Object?>> snap = await c.get(_server);
    return [for (final d in snap.docs) _doc(d)];
  }

  @override
  Future<int> exportsToday(String counterId) => _guard(() async {
    final DocumentSnapshot<Map<String, Object?>> s = await _db
        .collection('counters')
        .doc(counterId)
        .get(_server);
    final Object? n = s.data()?['exports'];
    return n is num ? n.toInt() : 0;
  });

  @override
  Future<void> bumpExports(String counterId) => _guard(
    () => _db.runTransaction((Transaction tx) async {
      final DocumentReference<Map<String, Object?>> ref = _db
          .collection('counters')
          .doc(counterId);
      await tx.get(ref);
      tx.set(ref, {
        'exports': FieldValue.increment(1),
      }, SetOptions(merge: true));
    }, maxAttempts: 1),
  );

  @override
  Future<ExportSnapshot> read(String uid) => _guard(() async {
    final DocumentSnapshot<Map<String, Object?>> user = await _user(uid)
        .get(_server);
    final List<ExportDoc> pets = await _list(_user(uid).collection('pets'));
    return ExportSnapshot(
      user: _doc(user).data,
      consents: await _list(_user(uid).collection('consents')),
      consentChanges: await _list(_user(uid).collection('consentChanges')),
      devices: await _list(_user(uid).collection('devices')),
      pets: [
        for (final ExportDoc pet in pets)
          ExportPet(
            pet,
            await _list(
              _user(uid).collection('pets').doc(pet.id).collection('records'),
            ),
          ),
      ],
      notifications: await _list(_user(uid).collection('notifications')),
      // Rules: a user reads only reports with their own uid.
      reports: await _list(
        _db.collection('reports').where('uid', isEqualTo: uid),
      ),
    );
  });
}
