import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/result.dart';

void main() {
  test('Result.ok holds its value', () {
    const Result<int> result = Result.ok(7);

    expect(result, isA<Ok<int>>());
    expect((result as Ok<int>).value, 7);
  });

  test('Result.error holds its exception', () {
    final Exception exception = Exception('failed');
    final Result<int> result = Result.error(exception);

    expect(result, isA<Error<int>>());
    expect((result as Error<int>).error, same(exception));
  });

  test('a switch covers both cases', () {
    String describe(Result<int> result) {
      return switch (result) {
        Ok(:final value) => 'ok $value',
        Error() => 'error',
      };
    }

    expect(describe(const Result.ok(1)), 'ok 1');
    expect(describe(Result.error(Exception('failed'))), 'error');
  });
}
