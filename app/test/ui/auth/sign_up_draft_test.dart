import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/ui/auth/sign_up_draft.dart';

void main() {
  test('starts empty', () {
    final SignUpDraft draft = SignUpDraft();
    expect(draft.hasDraft, isFalse);
    expect(draft.password, isNull);
  });

  test('set and clear notify listeners', () {
    final SignUpDraft draft = SignUpDraft();
    int notified = 0;
    draft.addListener(() => notified++);

    draft.set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
    expect(draft.hasDraft, isTrue);
    expect(draft.email, 'ana@example.com');

    draft.clear();
    expect(draft.hasDraft, isFalse);
    expect(draft.name, isNull);
    expect(draft.email, isNull);
    expect(draft.password, isNull);
    expect(notified, 2);

    draft.clear(); // already empty: no extra notification
    expect(notified, 2);
  });

  test('toString never shows the email or password', () {
    final SignUpDraft draft = SignUpDraft()
      ..set(name: 'Ana', email: 'ana@example.com', password: 'secret123');

    final String text = draft.toString();
    expect(text, isNot(contains('ana@example.com')));
    expect(text, isNot(contains('secret123')));
    expect(text, isNot(contains('Ana')));
  });
}
