import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';

/// The most clinic docs one geohash-cell query reads (Master Plan 15.6 #4:
/// no query reads more than 50 documents at once; A1 audit F5, was 200).
/// A nearby search asks the 9 cells around the user, so at most 9 × 50.
/// A cell with more than 50 clinics returns the first 50 by geohash; fine
/// for the Davao data (64 clinics in all), revisit with paging for denser
/// cities.
const int clinicsPerQuery = 50;

/// Firestore access for `clinics` (M6). Admin scripts write clinics; the
/// app reads them and adds one flag per user (BR-24). No logic here.
abstract interface class ClinicFirestoreService {
  /// Clinics whose `geo.geohash` starts with [prefix], at most
  /// [clinicsPerQuery]. GeoPoints come back as {'lat', 'lng'} maps.
  Future<List<PetDoc>> byGeohashPrefix(String prefix);

  Future<PetDoc?> get(String clinicId);

  /// `clinics/{clinicId}/flags/{uid}` with a server createdAt.
  Future<void> addFlag({
    required String clinicId,
    required String uid,
    required String reason,
    String? note,
  });
}

class FirestoreClinicService implements ClinicFirestoreService {
  FirestoreClinicService(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, Object?>> get _clinics =>
      _db.collection('clinics');

  static Object? _plain(Object? v) {
    if (v is Timestamp) return v.toDate();
    if (v is GeoPoint) return {'lat': v.latitude, 'lng': v.longitude};
    if (v is Map) {
      return {
        for (final MapEntry<Object?, Object?> e in v.entries)
          e.key.toString(): _plain(e.value),
      };
    }
    if (v is List) return [for (final Object? x in v) _plain(x)];
    return v;
  }

  static PetDoc _doc(DocumentSnapshot<Map<String, Object?>> d) => PetDoc(
    id: d.id,
    data: {
      for (final MapEntry<String, Object?> e in (d.data() ?? {}).entries)
        e.key: _plain(e.value),
    },
    hasPendingWrites: d.metadata.hasPendingWrites,
  );

  static ServiceException _mapped(FirebaseException e) =>
      ServiceException(ServiceSource.firestore, e.code);

  @override
  Future<List<PetDoc>> byGeohashPrefix(String prefix) async {
    try {
      final QuerySnapshot<Map<String, Object?>> snap = await _clinics
          .orderBy('geo.geohash')
          .startAt([prefix])
          .endAt(['$prefix'])
          .limit(clinicsPerQuery)
          .get();
      return [for (final d in snap.docs) _doc(d)];
    } on FirebaseException catch (e) {
      throw _mapped(e);
    }
  }

  @override
  Future<PetDoc?> get(String clinicId) async {
    try {
      final DocumentSnapshot<Map<String, Object?>> d = await _clinics
          .doc(clinicId)
          .get();
      return d.exists ? _doc(d) : null;
    } on FirebaseException catch (e) {
      throw _mapped(e);
    }
  }

  @override
  Future<void> addFlag({
    required String clinicId,
    required String uid,
    required String reason,
    String? note,
  }) async {
    try {
      await _clinics.doc(clinicId).collection('flags').doc(uid).set({
        'reason': reason,
        'note': ?note,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw _mapped(e);
    }
  }
}
