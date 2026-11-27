import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:furkeeper/data/services/service_exception.dart';

/// One guide doc as plain values (Timestamp → DateTime).
class GuideDoc {
  const GuideDoc({required this.id, required this.data});

  final String id;
  final Map<String, Object?> data;
}

/// `guides` (M12). Read-only: the app never writes guides. Queries always
/// ask for published ones (the Rules refuse anything else, BR-41).
abstract interface class GuideFirestoreService {
  /// Published guides for [species] ("dog" or "cat"); cached offline by
  /// Firestore, so the last ones stay readable without internet.
  Stream<List<GuideDoc>> watchPublished(String species);

  /// One published guide, or null (missing, a draft, or no access).
  Future<GuideDoc?> get(String guideId);
}

class FirestoreGuideService implements GuideFirestoreService {
  FirestoreGuideService(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, Object?>> get _guides =>
      _db.collection('guides');

  static Object? _plain(Object? v) {
    if (v is Timestamp) return v.toDate();
    if (v is List) return [for (final Object? x in v) _plain(x)];
    return v;
  }

  static GuideDoc _doc(DocumentSnapshot<Map<String, Object?>> d) => GuideDoc(
    id: d.id,
    data: {
      for (final MapEntry<String, Object?> e in (d.data() ?? {}).entries)
        e.key: _plain(e.value),
    },
  );

  @override
  Stream<List<GuideDoc>> watchPublished(String species) => _guides
      .where('published', isEqualTo: true)
      .where('species', isEqualTo: species)
      .snapshots()
      .map((s) => [for (final d in s.docs) _doc(d)])
      .handleError(
        (Object e) => throw e is FirebaseException
            ? ServiceException(ServiceSource.firestore, e.code)
            : e,
      );

  @override
  Future<GuideDoc?> get(String guideId) async {
    try {
      final DocumentSnapshot<Map<String, Object?>> d = await _guides
          .doc(guideId)
          .get();
      return d.exists && d.data()?['published'] == true ? _doc(d) : null;
    } on FirebaseException catch (e) {
      // A draft is not readable (permission-denied): same as missing.
      if (e.code == 'permission-denied' || e.code == 'not-found') return null;
      throw ServiceException(ServiceSource.firestore, e.code);
    }
  }
}
