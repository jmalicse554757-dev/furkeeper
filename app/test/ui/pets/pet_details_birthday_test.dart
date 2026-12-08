import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/pets/pet_details_screen.dart';

import '../../helpers/pump_app.dart';

// The exact words come from birthdayLine (pinned-clock tests in
// test/utils/birthday_test.dart); this checks where it shows.
Pet _pet({DateTime? birthday, bool passed = false}) => Pet(
  id: 'p1',
  name: 'Mochi',
  species: Species.dog,
  birthday: birthday,
  passedAway: passed,
  createdAt: DateTime(2020, 7, 1),
);

Future<void> _details(WidgetTester tester, Pet pet) async {
  final GoRouter router = await pumpApp(
    tester,
    petRepository: PetRepositoryFake(pets: [pet]),
  );
  router.goNamed(
    AppRouteNames.petDetails,
    pathParameters: {AppRouteParams.petId: pet.id},
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('D8: a birthday line under the age', (tester) async {
    await _details(tester, _pet(birthday: DateTime(2020, 6, 15)));
    final Text line = tester.widget<Text>(
      find.byKey(PetDetailsScreen.birthdayKey),
    );
    expect(line.data, matches(RegExp(r'^Birthday (today 🎉|in \d+ days?)$')));
  });

  testWidgets('hidden for memorial pets and unknown birthdays', (tester) async {
    await _details(tester, _pet(birthday: DateTime(2020, 6, 15), passed: true));
    expect(find.byKey(PetDetailsScreen.birthdayKey), findsNothing);
    await _details(tester, _pet());
    expect(find.byKey(PetDetailsScreen.birthdayKey), findsNothing);
  });
}
