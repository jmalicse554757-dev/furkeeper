import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/data/repositories/offline_write.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/data/services/report_firestore_service.dart';
import 'package:furkeeper/utils/result.dart';

class _FakeFirestore extends Fake implements FirebaseFirestore {
  final _FakeBatch capturedBatch = _FakeBatch();

  @override
  WriteBatch batch() => capturedBatch;

  @override
  CollectionReference<Map<String, Object?>> collection(String path) =>
      _FakeCollection(path);
}

class _FakeCollection extends Fake
    implements CollectionReference<Map<String, Object?>> {
  _FakeCollection(this.path);

  final String path;

  @override
  DocumentReference<Map<String, Object?>> doc([String? id]) =>
      _FakeDocument('$path/${id ?? 'generated'}');
}

class _FakeDocument extends Fake
    implements DocumentReference<Map<String, Object?>> {
  _FakeDocument(this.path);

  @override
  final String path;

  @override
  String get id => path.split('/').last;
}

class _BatchWrite {
  _BatchWrite(this.path, this.data, this.options);

  final String path;
  final Object? data;
  final SetOptions? options;
}

class _FakeBatch extends Fake implements WriteBatch {
  final List<_BatchWrite> writes = [];
  int commitCalls = 0;

  @override
  WriteBatch set<T>(
    DocumentReference<T> document,
    T data, [
    SetOptions? options,
  ]) {
    writes.add(_BatchWrite(document.path, data, options));
    return this;
  }

  @override
  Future<void> commit() async {
    commitCalls++;
  }
}

void main() {
  test(
    'report write has exact fields and counter in one committed batch',
    () async {
      final _FakeFirestore db = _FakeFirestore();
      final FirestoreReportService service = FirestoreReportService(db);

      await service.addReport(
        reportId: 'r-1',
        counterId: 'alice_2026-12-05',
        report: const {
          'uid': 'alice',
          'category': 'other',
          'text': 'A report',
          'device': {
            'appVersion': '1',
            'androidVersion': '14',
            'model': 'Phone',
          },
          'status': 'new',
          'history': <Object?>[],
        },
      );

      expect(db.capturedBatch.commitCalls, 1);
      expect(db.capturedBatch.writes, hasLength(2));
      final _BatchWrite counter = db.capturedBatch.writes[0];
      expect(counter.path, 'counters/alice_2026-12-05');
      expect(
        (counter.data! as Map<String, Object?>)['reports'],
        isA<FieldValue>(),
      );
      expect((counter.options as SetOptions).merge, isTrue);

      final _BatchWrite report = db.capturedBatch.writes[1];
      expect(report.path, 'reports/r-1');
      expect(report.data, {
        'uid': 'alice',
        'category': 'other',
        'text': 'A report',
        'device': {'appVersion': '1', 'androidVersion': '14', 'model': 'Phone'},
        'status': 'new',
        'history': <Object?>[],
        'createdAt': isA<FieldValue>(),
      });
    },
  );

  test(
    'feedback write has exact fields and counter in one committed batch',
    () async {
      final _FakeFirestore db = _FakeFirestore();
      final FirestoreReportService service = FirestoreReportService(db);

      await service.addFeedback(
        feedbackId: 'f-1',
        counterId: 'alice_2026-12-05',
        feedback: const {
          'uid': 'alice',
          'rating': 5,
          'likes': ['reminders'],
          'text': 'Great',
          'canEmail': false,
        },
      );

      expect(db.capturedBatch.commitCalls, 1);
      expect(db.capturedBatch.writes, hasLength(2));
      expect(db.capturedBatch.writes[0].path, 'counters/alice_2026-12-05');
      expect(
        (db.capturedBatch.writes[0].data! as Map<String, Object?>)['feedback'],
        isA<FieldValue>(),
      );
      expect(db.capturedBatch.writes[1].path, 'feedback/f-1');
      expect(db.capturedBatch.writes[1].data, {
        'uid': 'alice',
        'rating': 5,
        'likes': ['reminders'],
        'text': 'Great',
        'canEmail': false,
        'createdAt': isA<FieldValue>(),
      });
    },
  );

  test('offline report uses pending-local and PendingWrites path', () async {
    final Completer<void> commit = Completer<void>();
    final PendingWrites pending = PendingWrites();
    int pendingChecks = 0;

    final Result<bool> result = await offlineFirstWrite<bool>(
      label: 'Report send',
      commit: commit.future,
      pendingLocally: () async {
        pendingChecks++;
        return true;
      },
      value: (bool pendingSync) => pendingSync,
      pendingAfter: Duration.zero,
      log: (_) {},
      pendingWrites: pending,
      display: 'Report · r-1',
    );

    // The supplied local-pending callback reports the document as locally
    // present; no network or Firestore queue is simulated by this test.
    expect(pendingChecks, 1);
    expect(result, isA<Ok<bool>>());
    expect((result as Ok<bool>).value, isTrue);
    expect(pending.waiting.single.label, 'Report · r-1');

    commit.complete();
    await Future<void>.delayed(Duration.zero);
    expect(pending.waiting, isEmpty);
  });
}
