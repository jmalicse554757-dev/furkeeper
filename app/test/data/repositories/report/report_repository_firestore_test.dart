import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/report/report_error.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/data/repositories/report/report_repository_firestore.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/fake_report_service.dart';

const AppUser _alice = AppUser(uid: 'alice', email: 'alice@example.com');

/// 2026-11-28 07:30 in Manila = 2026-11-27 23:30 UTC.
final DateTime _now = DateTime.utc(2026, 11, 27, 23, 30);
const String _counter = 'alice_2026-11-28';
const String _dog = '🐶';

Future<void> _settle() => Future<void>.delayed(Duration.zero);

class _Setup {
  _Setup({AppUser? signedIn = _alice}) {
    auth = AuthRepositoryFake(users: UserRepositoryFake(), signedIn: signedIn);
    repo = ReportRepositoryFirestore(
      service: service,
      device: device,
      auth: auth,
      now: () => _now,
      log: logs.add,
      pendingAfter: const Duration(milliseconds: 50),
    );
  }

  final FakeReportFirestoreService service = FakeReportFirestoreService();
  final FakeDeviceInfoService device = FakeDeviceInfoService();
  final List<String> logs = [];
  late final AuthRepositoryFake auth;
  late final ReportRepositoryFirestore repo;
}

ReportError? _errorOf(Result<SentWrite> r) => switch (r) {
  Error(error: ReportException(:final error)) => error,
  _ => null,
};

void main() {
  group('send', () {
    test('writes exactly the C1 shape and bumps today\'s counter', () async {
      final _Setup s = _Setup();
      final Result<SentWrite> r = await s.repo.send(
        category: ReportCategory.reminders,
        text: '  The 8:00 reminder did not ring.  ',
      );
      expect(r, isA<Ok<SentWrite>>());
      final String id = (r as Ok<SentWrite>).value.id;
      final Map<String, Object?> doc = Map.of(s.service.reports[id]!)
        ..remove('createdAt');
      expect(doc, {
        'uid': 'alice',
        'category': 'reminders',
        'text': 'The 8:00 reminder did not ring.',
        'device': {
          'appVersion': '1.0.0 (1)',
          'androidVersion': '14',
          'model': 'Pixel 8',
        },
        'status': 'new',
        'history': <Object?>[],
      });
      expect(s.service.counters[_counter], {'reports': 1});
    });

    test('text over 1000 units is cut at a whole emoji', () async {
      final _Setup s = _Setup();
      // 999 units of "a" + one 🐶 (2 units) = 1001 → the emoji is dropped.
      final Result<SentWrite> r = await s.repo.send(
        category: ReportCategory.other,
        text: '${'a' * 999}$_dog',
      );
      final String id = (r as Ok<SentWrite>).value.id;
      expect(s.service.reports[id]!['text'], 'a' * 999);
      // 500 emoji = exactly 1000 units: kept whole.
      final Result<SentWrite> r2 = await s.repo.send(
        category: ReportCategory.other,
        text: _dog * 500,
      );
      final String id2 = (r2 as Ok<SentWrite>).value.id;
      expect((s.service.reports[id2]!['text']! as String).length, 1000);
    });

    test('empty or only spaces → emptyText, nothing written', () async {
      final _Setup s = _Setup();
      for (final String text in ['', '   ', '\n\t']) {
        expect(
          _errorOf(
            await s.repo.send(category: ReportCategory.crash, text: text),
          ),
          ReportError.emptyText,
        );
      }
      expect(s.service.reports, isEmpty);
    });

    test('signed out → notSignedIn', () async {
      final _Setup s = _Setup(signedIn: null);
      expect(
        _errorOf(await s.repo.send(category: ReportCategory.crash, text: 'x')),
        ReportError.notSignedIn,
      );
    });

    test('BR-32: the 6th report today → reportLimit before writing', () async {
      final _Setup s = _Setup();
      for (int i = 0; i < 5; i++) {
        expect(
          await s.repo.send(category: ReportCategory.crash, text: 'r$i'),
          isA<Ok<SentWrite>>(),
        );
      }
      expect(
        _errorOf(await s.repo.send(category: ReportCategory.crash, text: 'r6')),
        ReportError.reportLimit,
      );
      expect(s.service.reports, hasLength(5));
      expect(s.service.counters[_counter], {'reports': 5});
    });

    test(
      'a counter that cannot be read does not block (Rules decide)',
      () async {
        final _Setup s = _Setup()..service.counterFails = true;
        expect(
          await s.repo.send(category: ReportCategory.crash, text: 'x'),
          isA<Ok<SentWrite>>(),
        );
      },
    );

    test('permission-denied → notAllowed; unavailable → offline', () async {
      final _Setup s = _Setup()..service.failNextCode = 'permission-denied';
      expect(
        _errorOf(await s.repo.send(category: ReportCategory.crash, text: 'x')),
        ReportError.notAllowed,
      );
      s.service.failNextCode = 'unavailable';
      expect(
        _errorOf(await s.repo.send(category: ReportCategory.crash, text: 'x')),
        ReportError.offline,
      );
    });

    test('offline but saved on the phone → ok, pendingSync', () async {
      final _Setup s = _Setup();
      s.service
        ..gate = Completer<void>()
        ..pendingLocally.add('report1');
      final Result<SentWrite> r = await s.repo.send(
        category: ReportCategory.crash,
        text: 'x',
      );
      expect(r, isA<Ok<SentWrite>>());
      expect((r as Ok<SentWrite>).value.pendingSync, isTrue);
      s.service.gate!.complete();
    });

    test('not confirmed and not on the phone → timeout', () async {
      final _Setup s = _Setup()..service.gate = Completer<void>();
      expect(
        _errorOf(await s.repo.send(category: ReportCategory.crash, text: 'x')),
        ReportError.timeout,
      );
    });

    test('logs never hold the report text', () async {
      final _Setup s = _Setup()..service.failNextCode = 'permission-denied';
      await s.repo.send(category: ReportCategory.crash, text: 'secret words');
      expect(s.logs.join('\n'), isNot(contains('secret')));
      expect(s.logs, isNotEmpty);
    });
  });

  group('watchMine', () {
    PetDoc doc(String id, {DateTime? at, String? ref, bool pending = false}) =>
        PetDoc(
          id: id,
          data: {
            'uid': 'alice',
            'category': 'crash',
            'text': 'It closed',
            'device': {
              'appVersion': '1.0.0 (1)',
              'androidVersion': '14',
              'model': 'Pixel 8',
            },
            'status': 'new',
            'history': <Object?>[],
            'createdAt': ?at,
            'ref': ?ref,
          },
          hasPendingWrites: pending,
        );

    test('loading, then own reports newest first (pending on top)', () async {
      final _Setup s = _Setup();
      final List<ReportsState> states = [];
      final StreamSubscription<ReportsState> sub = s.repo.watchMine().listen(
        states.add,
      );
      await _settle();
      expect(states.single, isA<ReportsLoading>());
      s.service.emit('alice', [
        doc('old', at: DateTime(2026, 11, 1), ref: 'FK-0001'),
        doc('new', at: DateTime(2026, 11, 20)),
        doc('waiting', pending: true),
        PetDoc(id: 'bad', data: const {'text': 1}, hasPendingWrites: false),
      ]);
      await _settle();
      final ReportsReady ready = states.last as ReportsReady;
      expect(ready.reports.map((r) => r.id), ['waiting', 'new', 'old']);
      expect(ready.reports.first.pendingSync, isTrue);
      expect(ready.reports.last.ref, 'FK-0001');
      expect(ready.reports[1].ref, isNull);
      expect(s.logs.single, contains('bad'));
      await sub.cancel();
    });

    test('signed out → empty list, no query', () async {
      final _Setup s = _Setup(signedIn: null);
      final ReportsState first = await s.repo.watchMine().first;
      expect((first as ReportsReady).reports, isEmpty);
      expect(s.service.watchCalls, isEmpty);
    });

    test('a read error → ReportsFailed(notAllowed)', () async {
      final _Setup s = _Setup();
      final List<ReportsState> states = [];
      final StreamSubscription<ReportsState> sub = s.repo.watchMine().listen(
        states.add,
      );
      await _settle();
      s.service.emitError('alice', 'permission-denied');
      await _settle();
      expect(
        (states.last as ReportsFailed).error.error,
        ReportError.notAllowed,
      );
      await sub.cancel();
    });
  });

  test('deviceInfo is what a report attaches (BR-33)', () async {
    final _Setup s = _Setup();
    expect(await s.repo.deviceInfo(), s.device.info);
  });
}
