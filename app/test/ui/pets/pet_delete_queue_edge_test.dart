import 'dart:async';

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

// BR-09 edge cases for the 10 s pet delete queue.
//
// Already covered by pet_delete_queue_test.dart, not repeated here: hidden at
// once and nothing before 10 s, Undo inside the window, one delete after 10 s
// with Undo too late, two deletes together running in order, delete 2 / undo 1,
// app closed, sign-out, a failed delete, and the snackbar (countdown, line,
// reduce motion, TalkBack).

const Pet _kaido = Pet(id: 'Pet1', name: 'Kaido', species: Species.dog);
const Pet _muning = Pet(id: 'Pet2', name: 'Muning', species: Species.cat);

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
  testWidgets('9.9 s is still the window; at 10.0 s the delete runs', (
    tester,
  ) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();

    s.queue.delete(_kaido);
    await tester.pump(const Duration(milliseconds: 9900));
    expect(s.repo.calls['deletePet'], isNull);
    expect(s.queue.isHidden(_kaido.id), isTrue);

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(s.repo.calls['deletePet'], 1);
    expect(s.queue.isHidden(_kaido.id), isFalse);
  });

  testWidgets('Undo at 9.9 s still saves the pet', (tester) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();

    s.queue.delete(_kaido);
    await tester.pump(const Duration(milliseconds: 9900));
    expect(s.queue.undo(_kaido.id), isTrue);
    await tester.pump(const Duration(seconds: 20));
    expect(s.repo.calls['deletePet'], isNull);
    expect(s.repo.pets.map((Pet p) => p.name), contains('Kaido'));
  });

  testWidgets('deleted 1 s apart, undo the first: the second still goes', (
    tester,
  ) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();

    s.queue.delete(_kaido);
    await tester.pump(const Duration(seconds: 1));
    s.queue.delete(_muning);
    expect(s.queue.undo(_kaido.id), isTrue);

    await tester.pump(const Duration(seconds: 9)); // 10 s: Kaido's window
    await tester.pump();
    expect(s.repo.log, isEmpty, reason: 'Kaido was undone');
    expect(s.queue.isHidden(_muning.id), isTrue);

    await tester.pump(const Duration(seconds: 1)); // 11 s: Muning's window
    await tester.pump();
    expect(s.repo.log, ['start Muning', 'end Muning']);
    expect(s.repo.calls['deletePet'], 1);
    expect(s.repo.pets.map((Pet p) => p.name), ['Kaido']);
  });

  testWidgets('sign-out at 9 s: nothing is deleted, both pets come back', (
    tester,
  ) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();

    s.queue
      ..delete(_kaido)
      ..delete(_muning);
    await tester.pump(const Duration(seconds: 9));
    await s.auth.signOut();
    await tester.pump();

    expect(s.queue.hiddenIds, isEmpty);
    await tester.pump(const Duration(seconds: 10));
    expect(s.repo.calls['deletePet'], isNull);
    expect(s.repo.pets, hasLength(2));
  });

  testWidgets('another account signs in: waiting deletes are dropped', (
    tester,
  ) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();

    s.queue.delete(_kaido);
    s.auth.googleAccount = const AppUser(uid: 'ben');
    await s.auth.signInWithGoogle();
    await tester.pump();
    expect(s.queue.isHidden(_kaido.id), isFalse);

    await tester.pump(const Duration(seconds: 15));
    expect(s.repo.calls['deletePet'], isNull);
  });

  testWidgets('Undo after the window, while the batch runs: false, stays '
      'hidden until it finishes', (tester) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();
    s.repo.hold = Completer<void>();

    s.queue.delete(_kaido);
    await tester.pump(const Duration(seconds: 10));
    expect(s.repo.log, ['start Kaido']);
    expect(s.queue.isHidden(_kaido.id), isTrue, reason: 'still deleting');
    expect(s.queue.undo(_kaido.id), isFalse);

    s.repo.hold!.complete();
    s.repo.hold = null;
    await tester.pump();
    await tester.pump();
    expect(s.queue.isHidden(_kaido.id), isFalse);
    expect(s.repo.log, ['start Kaido', 'end Kaido']);
  });

  testWidgets('asking to delete again while it deletes is ignored', (
    tester,
  ) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();
    s.repo.hold = Completer<void>();

    s.queue.delete(_kaido);
    await tester.pump(const Duration(seconds: 10));
    s.queue.delete(_kaido);
    expect(s.queue.hiddenIds, {_kaido.id});

    s.repo.hold!.complete();
    s.repo.hold = null;
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 12));
    expect(s.repo.calls['deletePet'], 1);
  });

  testWidgets('a failed batch does not block the next delete', (
    tester,
  ) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();
    s.repo.failNext = PetError.offline;

    s.queue.delete(_kaido);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(s.queue.isHidden(_kaido.id), isFalse);

    s.queue.delete(_muning);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(s.repo.pets.map((Pet p) => p.name), isNot(contains('Muning')));
  });

  testWidgets('undo of an unknown id is false and changes nothing', (
    tester,
  ) async {
    final _Setup s = _Setup();
    addTearDown(s.queue.dispose);
    await tester.pump();

    s.queue.delete(_kaido);
    expect(s.queue.undo('not-a-pet'), isFalse);
    expect(s.queue.isHidden(_kaido.id), isTrue);
    s.queue.undo(_kaido.id);
  });
}
