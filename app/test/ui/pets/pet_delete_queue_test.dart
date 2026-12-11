import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/utils/result.dart';

const Pet _kaido = Pet(id: 'Pet1', name: 'Kaido', species: Species.dog);
const Pet _muning = Pet(id: 'Pet2', name: 'Muning', species: Species.cat);

/// Logs when each delete batch starts and ends; [hold] keeps one running.
class _OrderedRepo extends PetRepositoryFake {
  _OrderedRepo() : super(pets: const [_kaido, _muning]);

  final List<String> log = [];
  Completer<void>? hold;

  @override
  Future<Result<PetWrite>> deletePet(Pet pet) async {
    log.add('start ${pet.name}');
    final Completer<void>? wait = hold;
    if (wait != null) await wait.future;
    final Result<PetWrite> result = await super.deletePet(pet);
    log.add('end ${pet.name}');
    return result;
  }
}

class _Setup {
  _Setup() {
    queue = PetDeleteQueue(repository: repo, auth: auth);
  }

  final _OrderedRepo repo = _OrderedRepo();
  final AuthRepositoryFake auth = AuthRepositoryFake(
    users: UserRepositoryFake(),
    signedIn: const AppUser(uid: 'alice'),
  );
  late final PetDeleteQueue queue;
}

void main() {
  testWidgets('hides at once; nothing deleted before 10 s', (tester) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();

    s.queue.delete(_kaido);
    expect(s.queue.isHidden(_kaido.id), isTrue);

    await tester.pump(const Duration(seconds: 9));
    expect(s.repo.calls['deletePet'], isNull);
    s.queue.undo(_kaido.id); // end the 10 s timer before the test ends
  });

  testWidgets('Undo inside 10 s: back, never deleted', (tester) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();

    s.queue.delete(_kaido);
    await tester.pump(const Duration(seconds: 8));
    expect(s.queue.undo(_kaido.id), isTrue);
    expect(s.queue.isHidden(_kaido.id), isFalse);

    await tester.pump(const Duration(seconds: 30));
    expect(s.repo.calls['deletePet'], isNull);
    expect(s.repo.pets.map((p) => p.name), contains('Kaido'));
  });

  testWidgets('after 10 s: exactly one delete; Undo is too late', (
    tester,
  ) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();

    s.queue.delete(_kaido);
    s.queue.delete(_kaido); // a double tap doesn't queue it twice
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();

    expect(s.repo.calls['deletePet'], 1);
    expect(s.repo.pets.map((p) => p.name), isNot(contains('Kaido')));
    expect(s.queue.isHidden(_kaido.id), isFalse);
    expect(s.queue.undo(_kaido.id), isFalse);
  });

  testWidgets('two deletes inside 10 s run as two batches, in order', (
    tester,
  ) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();
    s.repo.hold = Completer<void>();

    s.queue.delete(_kaido);
    await tester.pump(const Duration(seconds: 2));
    s.queue.delete(_muning);
    expect(s.queue.hiddenIds, {_kaido.id, _muning.id});

    await tester.pump(const Duration(seconds: 8)); // Kaido's window ends
    await tester.pump(const Duration(seconds: 2)); // Muning's window ends
    expect(s.repo.log, ['start Kaido']); // Muning waits for Kaido's batch
    expect(s.queue.isHidden(_muning.id), isTrue);

    s.repo.hold!.complete();
    s.repo.hold = null;
    await tester.pump();
    await tester.pump();

    expect(s.repo.log, [
      'start Kaido',
      'end Kaido',
      'start Muning',
      'end Muning',
    ]);
    expect(s.repo.calls['deletePet'], 2);
  });

  testWidgets('delete 2, undo one: only the other is deleted', (tester) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();

    s.queue
      ..delete(_kaido)
      ..delete(_muning);
    s.queue.undo(_muning.id);
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();

    expect(s.repo.log, ['start Kaido', 'end Kaido']);
    expect(s.repo.pets.map((p) => p.name), ['Muning']);
  });

  testWidgets('app closed inside 10 s: nothing deleted', (tester) async {
    final _Setup s = _Setup();
    await tester.pump();

    s.queue.delete(_kaido);
    s.queue.dispose();
    await tester.pump(const Duration(seconds: 30));

    expect(s.repo.calls['deletePet'], isNull);
  });

  testWidgets('sign-out inside 10 s: nothing deleted, pet back', (
    tester,
  ) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();

    s.queue.delete(_kaido);
    await s.auth.signOut();
    await tester.pump();
    expect(s.queue.isHidden(_kaido.id), isFalse);

    await tester.pump(const Duration(seconds: 30));
    expect(s.repo.calls['deletePet'], isNull);
  });

  testWidgets('a failed delete brings the pet back and reports it', (
    tester,
  ) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    final List<PetDeleteFailure> failures = [];
    final StreamSubscription<PetDeleteFailure> sub = s.queue.failures.listen(
      failures.add,
    );
    addTearDown(sub.cancel);
    await tester.pump();
    s.repo.failNext = PetError.offline;

    s.queue.delete(_kaido);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();

    expect(s.queue.isHidden(_kaido.id), isFalse);
    expect(failures.single.message, "Couldn't delete Kaido. Please try again.");
    expect(s.repo.pets.map((p) => p.name), contains('Kaido'));
  });

  group('snackbar', () {
    Future<PetDeleteQueue> show(
      WidgetTester tester, {
      bool talkBack = false,
    }) async {
      final _Setup s = _Setup();
      addTearDown(s.queue.dispose);
      if (talkBack) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  s.queue.delete(_kaido);
                  showPetDeletedSnackBar(
                    ScaffoldMessenger.of(context),
                    s.queue,
                    _kaido,
                  );
                },
                child: const Text('delete'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('delete'));
      await tester.pump();
      // Let the snackbar finish coming in (its 10 s count starts then).
      await tester.pump(const Duration(milliseconds: 500));
      return s.queue;
    }

    double lineWidth(WidgetTester tester) =>
        tester.getSize(find.byKey(const ValueKey('undoTimeLine'))).width;

    testWidgets('"Kaido deleted." with Undo for 10 s; Undo works', (
      tester,
    ) async {
      final PetDeleteQueue queue = await show(tester);
      final SnackBar bar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(find.text('Kaido deleted.'), findsOneWidget);
      expect(bar.duration, const Duration(seconds: 10));
      expect(bar.persist, isFalse);

      await tester.tap(find.textContaining('Undo ('));
      await tester.pump();
      expect(queue.isHidden(_kaido.id), isFalse);
      await tester.pumpAndSettle();
      expect(find.text('Kaido deleted.'), findsNothing);
    });

    testWidgets('the number counts down: 10 at 0 s, 5 at 5 s, 1 at 9 s', (
      tester,
    ) async {
      await show(tester);
      // show() already let 0.5 s pass; the count started with the bar.
      expect(find.text('Undo (10)'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 4500)); // 5 s in
      expect(find.text('Undo (5)'), findsOneWidget);

      await tester.pump(const Duration(seconds: 4)); // 9 s in
      expect(find.text('Undo (1)'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2)); // let the delete run
    });

    testWidgets('the Teal line shrinks from full width to nothing', (
      tester,
    ) async {
      await show(tester);
      final double full = tester.getSize(find.byType(SnackBar)).width;
      expect(lineWidth(tester), closeTo(full * 0.95, full * 0.02));
      expect(
        tester.getSize(find.byKey(const ValueKey('undoTimeLine'))).height,
        3,
      );

      await tester.pump(const Duration(milliseconds: 4500));
      expect(lineWidth(tester), closeTo(full / 2, full * 0.02));
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('reduce motion: the line stays full; the number still counts', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await show(tester);
      final double full = tester.getSize(find.byType(SnackBar)).width;

      await tester.pump(const Duration(milliseconds: 4500));
      expect(lineWidth(tester), full);
      expect(find.text('Undo (5)'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('TalkBack hears the message once, with "10 seconds"', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final PetDeleteQueue queue = await show(tester);
      // The snackbar merges its content into one node: the message, then
      // the Undo button (double-tap = Undo).
      const String label =
          'Kaido deleted. Undo available for 10 seconds.\nUndo';
      expect(find.semantics.byLabel(label), findsOne);

      await tester.pump(const Duration(seconds: 3));
      // The same text 3 s later: read once, the countdown isn't re-read.
      expect(find.semantics.byLabel(label), findsOne);
      expect(
        find.semantics.byPredicate((n) => n.label.contains(RegExp(r'\(\d+\)'))),
        findsNothing,
      );

      tester.semantics.tap(find.semantics.byLabel(label));
      await tester.pump();
      expect(queue.isHidden(_kaido.id), isFalse);
      await tester.pumpAndSettle();
      semantics.dispose();
    });

    testWidgets('with TalkBack it still leaves after 10 s', (tester) async {
      await show(tester, talkBack: true);
      await tester.pump(const Duration(seconds: 9));
      expect(find.text('Kaido deleted.'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Kaido deleted.'), findsNothing);
    });
  });

  group('UndoCountdown at big text', () {
    const String longMessage = 'Anti-rabies vaccine done for Bantay the dog.';

    testWidgets('message stays within two lines and never overflows', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(360, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UndoCountdown(
                  message: longMessage,
                  window: Duration(seconds: 5),
                  onUndo: _noop,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      final Text message = tester.widget(find.text(longMessage));
      expect(message.maxLines, 2);
      expect(message.overflow, TextOverflow.ellipsis);

      // Dispose the countdown's ticker cleanly.
      await tester.pumpWidget(const SizedBox());
    });
  });
}

void _noop() {}
