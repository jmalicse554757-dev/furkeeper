import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

void main() {
  group('Command0', () {
    test('is idle before it runs', () {
      final command = Command0<int>(() async => const Result.ok(1));
      addTearDown(command.dispose);

      expect(command.running, isFalse);
      expect(command.completed, isFalse);
      expect(command.error, isFalse);
      expect(command.result, isNull);
    });

    test('is running until the action finishes, then completed', () async {
      final completer = Completer<Result<int>>();
      final command = Command0<int>(() => completer.future);
      addTearDown(command.dispose);

      final Future<void> run = command.execute();
      expect(command.running, isTrue);
      expect(command.completed, isFalse);

      completer.complete(const Result.ok(1));
      await run;

      expect(command.running, isFalse);
      expect(command.completed, isTrue);
      expect(command.error, isFalse);
      expect(command.result, isA<Ok<int>>());
    });

    test('reports an error result', () async {
      final command = Command0<int>(
        () async => Result.error(Exception('failed')),
      );
      addTearDown(command.dispose);

      await command.execute();

      expect(command.error, isTrue);
      expect(command.completed, isFalse);
      expect(command.result, isA<Error<int>>());
    });

    test("can't run twice at once", () async {
      final completer = Completer<Result<int>>();
      var calls = 0;
      final command = Command0<int>(() {
        calls++;
        return completer.future;
      });
      addTearDown(command.dispose);

      final Future<void> first = command.execute();
      final Future<void> second = command.execute();
      expect(calls, 1);

      completer.complete(const Result.ok(1));
      await Future.wait([first, second]);
      expect(calls, 1);
    });

    test('can run again after finishing', () async {
      var calls = 0;
      final command = Command0<int>(() async {
        calls++;
        return Result.ok(calls);
      });
      addTearDown(command.dispose);

      await command.execute();
      await command.execute();

      expect(calls, 2);
    });

    test('notifies when it starts and when it finishes', () async {
      final command = Command0<int>(() async => const Result.ok(1));
      addTearDown(command.dispose);
      var notifications = 0;
      command.addListener(() => notifications++);

      await command.execute();

      expect(notifications, 2);
    });

    test('clearResult removes the last result', () async {
      final command = Command0<int>(() async => const Result.ok(1));
      addTearDown(command.dispose);

      await command.execute();
      command.clearResult();

      expect(command.completed, isFalse);
      expect(command.result, isNull);
    });

    test('closing the screen during a run does not throw', () async {
      final completer = Completer<Result<int>>();
      final command = Command0<int>(() => completer.future);

      final Future<void> run = command.execute();
      command.dispose();
      completer.complete(const Result.ok(1));

      await expectLater(run, completes);
    });
  });

  group('Command1', () {
    test('passes its argument to the action', () async {
      final command = Command1<String, int>(
        (value) async => Result.ok('got $value'),
      );
      addTearDown(command.dispose);

      await command.execute(5);

      expect(command.completed, isTrue);
      expect((command.result! as Ok<String>).value, 'got 5');
    });

    test("can't run twice at once", () async {
      final completer = Completer<Result<int>>();
      final arguments = <int>[];
      final command = Command1<int, int>((value) {
        arguments.add(value);
        return completer.future;
      });
      addTearDown(command.dispose);

      final Future<void> first = command.execute(1);
      final Future<void> second = command.execute(2);
      completer.complete(const Result.ok(1));
      await Future.wait([first, second]);

      expect(arguments, [1]);
    });
  });
}
