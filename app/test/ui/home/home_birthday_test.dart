import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/birthday/birthday_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/birthday/birthday_screen.dart';
import 'package:furkeeper/ui/home/home_screen.dart';

import '../../helpers/pump_app.dart';

// Pinned clock, far from the real today.
final DateTime _now = DateTime(2033, 6, 15, 9);

Pet _pet(String id, String name, {DateTime? birthday, bool passed = false}) =>
    Pet(
      id: id,
      name: name,
      species: Species.dog,
      birthday: birthday,
      passedAway: passed,
      createdAt: DateTime(2030, 7, 1),
    );

Future<void> _app(
  WidgetTester tester,
  List<Pet> pets,
  BirthdayRepositoryFake seen, {
  DateTime? now,
}) => pumpApp(
  tester,
  petRepository: PetRepositoryFake(pets: pets),
  birthdayRepository: seen,
  clock: () => now ?? _now,
);

void main() {
  testWidgets('D8: first open on the birthday shows the card once', (
    tester,
  ) async {
    final BirthdayRepositoryFake seen = BirthdayRepositoryFake();
    final List<Pet> pets = [
      _pet('p1', 'Mochi', birthday: DateTime(2030, 6, 15)),
    ];
    await _app(tester, pets, seen);
    expect(find.text('Mochi turns 3 today 🎉'), findsOneWidget);
    expect(seen.marked, {'p1|2033'});
    await tester.tap(find.text(BirthdayScreen.closeLabel));
    await tester.pumpAndSettle();
    expect(find.byType(BirthdayScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);

    // The next open the same day: nothing.
    await _app(tester, pets, seen);
    expect(find.byType(BirthdayScreen), findsNothing);
  });

  testWidgets('next year shows again (once per pet per birthday)', (
    tester,
  ) async {
    final BirthdayRepositoryFake seen = BirthdayRepositoryFake()
      ..marked.add('p1|2033');
    await _app(
      tester,
      [_pet('p1', 'Mochi', birthday: DateTime(2030, 6, 15))],
      seen,
      now: DateTime(2034, 6, 15, 9),
    );
    expect(find.text('Mochi turns 4 today 🎉'), findsOneWidget);
  });

  testWidgets('two pets with the same birthday: one after another', (
    tester,
  ) async {
    final BirthdayRepositoryFake seen = BirthdayRepositoryFake();
    await _app(tester, [
      _pet('p1', 'Mochi', birthday: DateTime(2030, 6, 15)),
      _pet('p2', 'Bantay', birthday: DateTime(2031, 6, 15)),
    ], seen);
    expect(find.text('Mochi turns 3 today 🎉'), findsOneWidget);
    expect(find.textContaining('Bantay turns'), findsNothing);
    await tester.tap(find.text(BirthdayScreen.closeLabel));
    await tester.pumpAndSettle();
    expect(find.text('Bantay turns 2 today 🎉'), findsOneWidget);
    await tester.tap(find.text(BirthdayScreen.closeLabel));
    await tester.pumpAndSettle();
    expect(find.byType(BirthdayScreen), findsNothing);
    expect(seen.marked, {'p1|2033', 'p2|2033'});
  });

  testWidgets('memorial and no-birthday pets: no card', (tester) async {
    final BirthdayRepositoryFake seen = BirthdayRepositoryFake();
    await _app(tester, [
      _pet('p1', 'Mochi', birthday: DateTime(2030, 6, 15), passed: true),
      _pet('p2', 'Bantay'),
    ], seen);
    expect(find.byType(BirthdayScreen), findsNothing);
    expect(seen.marked, isEmpty);
  });

  testWidgets('monthly: Home shows it once per pet per month', (tester) async {
    final BirthdayRepositoryFake seen = BirthdayRepositoryFake();
    final List<Pet> pets = [
      _pet('p1', 'Mochi', birthday: DateTime(2033, 1, 15)),
    ];
    await _app(tester, pets, seen);
    expect(find.text('🎉 Mochi is 5 months old today!'), findsOneWidget);
    expect(seen.marked, {'p1|2033|6'});
    await tester.tap(find.text(BirthdayScreen.closeLabel));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    // Same day again: nothing.
    await _app(tester, pets, seen);
    expect(find.byType(BirthdayScreen), findsNothing);

    // Next month: shows again.
    await _app(tester, pets, seen, now: DateTime(2033, 7, 15, 9));
    expect(find.text('🎉 Mochi is 6 months old today!'), findsOneWidget);
    expect(seen.marked, {'p1|2033|6', 'p1|2033|7'});
  });

  testWidgets('a pet born on the 31st: on the 30th in June', (tester) async {
    final BirthdayRepositoryFake seen = BirthdayRepositoryFake();
    await _app(
      tester,
      [_pet('p1', 'Mochi', birthday: DateTime(2033, 3, 31))],
      seen,
      now: DateTime(2033, 6, 30, 9),
    );
    expect(find.text('🎉 Mochi is 3 months old today!'), findsOneWidget);
  });

  testWidgets('month 12 = the birthday card only (no monthly)', (tester) async {
    final BirthdayRepositoryFake seen = BirthdayRepositoryFake();
    await _app(tester, [
      _pet('p1', 'Mochi', birthday: DateTime(2032, 6, 15)),
    ], seen);
    expect(find.text('Mochi turns 1 today 🎉'), findsOneWidget);
    expect(find.textContaining('months old'), findsNothing);
    expect(seen.marked, {'p1|2033'});
    await tester.tap(find.text(BirthdayScreen.closeLabel));
    await tester.pumpAndSettle();
    expect(find.byType(BirthdayScreen), findsNothing);
  });

  testWidgets('a birthday and a monthly pet the same day: one after another', (
    tester,
  ) async {
    final BirthdayRepositoryFake seen = BirthdayRepositoryFake();
    await _app(tester, [
      _pet('p1', 'Mochi', birthday: DateTime(2030, 6, 15)),
      _pet('p2', 'Bantay', birthday: DateTime(2033, 2, 15)),
    ], seen);
    expect(find.text('Mochi turns 3 today 🎉'), findsOneWidget);
    await tester.tap(find.text(BirthdayScreen.closeLabel));
    await tester.pumpAndSettle();
    expect(find.text('🎉 Bantay is 4 months old today!'), findsOneWidget);
    await tester.tap(find.text(BirthdayScreen.closeLabel));
    await tester.pumpAndSettle();
    expect(seen.marked, {'p1|2033', 'p2|2033|6'});
  });

  testWidgets('monthly: memorial and no-birthday pets get nothing', (
    tester,
  ) async {
    final BirthdayRepositoryFake seen = BirthdayRepositoryFake();
    await _app(tester, [
      _pet('p1', 'Mochi', birthday: DateTime(2033, 1, 15), passed: true),
      _pet('p2', 'Bantay'),
    ], seen);
    expect(find.byType(BirthdayScreen), findsNothing);
    expect(seen.marked, isEmpty);
  });

  testWidgets('not the birthday: no card', (tester) async {
    final BirthdayRepositoryFake seen = BirthdayRepositoryFake();
    await _app(tester, [
      _pet('p1', 'Mochi', birthday: DateTime(2030, 6, 16)),
    ], seen);
    expect(find.byType(BirthdayScreen), findsNothing);
  });
}
