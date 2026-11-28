import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';

/// Firestore access for M9: `reports`, `feedback` and the daily
/// `counters/{uid}_{day}` (BR-32). No logic: the repositories decide what to
/// write; this class adds the server timestamps and the counter +1 the Rules
/// require in the same batch.
abstract interface class ReportFirestoreService {
  String newReportId();

  String newFeedbackId();

  /// One batch: `reports/{reportId}` (+ createdAt) and
  /// `counters/{counterId}.reports` +1.
  Future<void> addReport({
    required String reportId,
    required String counterId,
    required Map<String, Object?> report,
  });

  /// One batch: `feedback/{feedbackId}` (+ createdAt) and
  /// `counters/{counterId}.feedback` +1.
  Future<void> addFeedback({
    required String feedbackId,
    required String counterId,
    required Map<String, Object?> feedback,
  });

  /// True when this phone holds the write but the server hasn't confirmed
  /// it yet (M11 "waiting to sync").
  Future<bool> reportPendingLocally(String reportId);

  Future<bool> feedbackPendingLocally(String feedbackId);

  /// `counters/{counterId}.{field}`, 0 when missing.
  Future<int> counterValue(String counterId, String field);

  /// The user's own reports, newest first (max 50).
  Stream<List<PetDoc>> watchReports(String uid);
}

class FirestoreReportService implements ReportFirestoreService {
  FirestoreReportService(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, Object?>> get _reports =>
      _db.collection('reports');

  CollectionReference<Map<String, Object?>> get _feedback =>
      _db.collection('feedback');

  CollectionReference<Map<String, Object?>> get _counters =>
      _db.collection('counters');

  static Object? _plain(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is Map) {
      return {
        for (final MapEntry<Object?, Object?> e in value.entries)
          e.key.toString(): _plain(e.value),
      };
    }
    if (value is List) return [for (final Object? v in value) _plain(v)];
    return value;
  }

  static ServiceException _mapped(FirebaseException error) =>
      ServiceException(ServiceSource.firestore, error.code);

  @override
  String newReportId() => _reports.doc().id;

  @override
  String newFeedbackId() => _feedback.doc().id;

  Future<void> _commit(WriteBatch batch) async {
    try {
      await batch.commit();
    } on FirebaseException catch (error) {
      throw _mapped(error);
    }
  }

  WriteBatch _withCounter(String counterId, String field) => _db.batch()
    ..set(_counters.doc(counterId), {
      field: FieldValue.increment(1),
    }, SetOptions(merge: true));

  @override
  Future<void> addReport({
    required String reportId,
    required String counterId,
    required Map<String, Object?> report,
  }) => _commit(
    _withCounter(counterId, 'reports')..set(_reports.doc(reportId), {
      ...report,
      'createdAt': FieldValue.serverTimestamp(),
    }),
  );

  @override
  Future<void> addFeedback({
    required String feedbackId,
    required String counterId,
    required Map<String, Object?> feedback,
  }) => _commit(
    _withCounter(counterId, 'feedback')..set(_feedback.doc(feedbackId), {
      ...feedback,
      'createdAt': FieldValue.serverTimestamp(),
    }),
  );

  Future<bool> _pending(DocumentReference<Map<String, Object?>> ref) async {
    try {
      final snapshot = await ref.get(const GetOptions(source: Source.cache));
      return snapshot.exists && snapshot.metadata.hasPendingWrites;
    } on FirebaseException {
      return false;
    }
  }

  @override
  Future<bool> reportPendingLocally(String reportId) =>
      _pending(_reports.doc(reportId));

  @override
  Future<bool> feedbackPendingLocally(String feedbackId) =>
      _pending(_feedback.doc(feedbackId));

  @override
  Future<int> counterValue(String counterId, String field) async {
    try {
      final snapshot = await _counters.doc(counterId).get();
      final Object? v = snapshot.data()?[field];
      return v is int ? v : 0;
    } on FirebaseException catch (error) {
      throw _mapped(error);
    }
  }

  @override
  Stream<List<PetDoc>> watchReports(String uid) => _reports
      .where('uid', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots(includeMetadataChanges: true)
      .map(
        (snapshot) => [
          for (final doc in snapshot.docs)
            PetDoc(
              id: doc.id,
              // A pending serverTimestamp reads as null (offline).
              data: {
                for (final MapEntry<String, Object?> e in doc.data().entries)
                  e.key: _plain(e.value),
              },
              hasPendingWrites: doc.metadata.hasPendingWrites,
            ),
        ],
      )
      .transform(
        StreamTransformer.fromHandlers(
          handleError: (Object error, StackTrace stack, EventSink sink) {
            sink.addError(
              error is FirebaseException ? _mapped(error) : error,
              stack,
            );
          },
        ),
      );
}
