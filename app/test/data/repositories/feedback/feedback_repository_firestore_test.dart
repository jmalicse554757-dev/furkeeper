import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_feedback.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/feedback/feedback_repository_firestore.dart';
import 'package:furkeeper/data/repositories/report/report_error.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/fake_report_service.dart';

const AppUser _alice = AppUser(uid: 'alice', email: 'alice@example.com');

/// 2026-11-28 in Manila.
final DateTime _now = DateTime.utc(2026, 11, 28, 3);
const String _counter = 'alice_2026-11-28';
const String _dog = '🐶';

class _Setup {
  _Setup({AppUser? signedIn = _alice}) {
    repo = FeedbackRepositoryFirestore(
      service: service,
      auth: AuthRepositoryFake(users: UserRepositoryFake(), signedIn: signedIn),
      now: () => _now,
      log: logs.add,
      pendingAfter: const Duration(milliseconds: 50),
    );
  }

  final FakeReportFirestoreService service = FakeReportFirestoreService();
  final List<String> logs = [];
  late final FeedbackRepositoryFirestore repo;
}

ReportError? _errorOf(Result<SentWrite> r) => switch (r) {
  Error(error: ReportException(:final error)) => error,
  _ => null,
};

void main() {
  test('writes the Rules shape; likes in chip order; counter +1', () async {
    final _Setup s = _Setup();
    final Result<SentWrite> r = await s.repo.send(
      const UserFeedback(
        rating: 4,
        likes: {FeedbackLike.cleanDesign, FeedbackLike.reminders},
        text: '  Nice app  ',
        canEmail: true,
      ),
    );
    final String id = (r as Ok<SentWrite>).value.id;
    final Map<String, Object?> doc = Map.of(s.service.feedback[id]!)
      ..remove('createdAt');
    expect(doc, {
      'uid': 'alice',
      'rating': 4,
      'likes': ['reminders', 'clean_design'],
      'text': 'Nice app',
      'canEmail': true,
    });
    expect(s.service.counters[_counter], {'feedback': 1});
  });

  test('empty text and no likes are fine', () async {
    final _Setup s = _Setup();
    final Result<SentWrite> r = await s.repo.send(
      const UserFeedback(rating: 1),
    );
    final String id = (r as Ok<SentWrite>).value.id;
    expect(s.service.feedback[id]!['text'], '');
    expect(s.service.feedback[id]!['likes'], isEmpty);
  });

  test('text over 500 units is cut at a whole emoji', () async {
    final _Setup s = _Setup();
    final Result<SentWrite> r = await s.repo.send(
      UserFeedback(rating: 5, text: '${'a' * 499}$_dog'),
    );
    expect(
      s.service.feedback[(r as Ok<SentWrite>).value.id]!['text'],
      'a' * 499,
    );
    final Result<SentWrite> r2 = await s.repo.send(
      UserFeedback(rating: 5, text: _dog * 250),
    );
    expect(
      (s.service.feedback[(r2 as Ok<SentWrite>).value.id]!['text']! as String)
          .length,
      500,
    );
  });

  test('rating outside 1–5 → badRating', () async {
    final _Setup s = _Setup();
    for (final int rating in [0, 6, -1]) {
      expect(
        _errorOf(await s.repo.send(UserFeedback(rating: rating))),
        ReportError.badRating,
      );
    }
    expect(s.service.feedback, isEmpty);
  });

  test('BR-32: the 6th feedback today → feedbackLimit', () async {
    final _Setup s = _Setup();
    for (int i = 0; i < 5; i++) {
      expect(
        await s.repo.send(const UserFeedback(rating: 5)),
        isA<Ok<SentWrite>>(),
      );
    }
    expect(
      _errorOf(await s.repo.send(const UserFeedback(rating: 5))),
      ReportError.feedbackLimit,
    );
    expect(s.service.feedback, hasLength(5));
  });

  test('signed out → notSignedIn; denied → notAllowed', () async {
    expect(
      _errorOf(
        await _Setup(signedIn: null).repo.send(const UserFeedback(rating: 5)),
      ),
      ReportError.notSignedIn,
    );
    final _Setup s = _Setup()..service.failNextCode = 'permission-denied';
    expect(
      _errorOf(
        await s.repo.send(const UserFeedback(rating: 5, text: 'secret')),
      ),
      ReportError.notAllowed,
    );
    expect(s.logs.join('\n'), isNot(contains('secret')));
  });
}
