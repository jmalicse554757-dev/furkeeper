import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/pets/my_pets_screen.dart';
import 'package:furkeeper/ui/pets/my_pets_viewmodel.dart';

Future<void> _pumpScreen(WidgetTester tester, PetRepository repository) {
  return tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: ChangeNotifierProvider(
        create: (_) => MyPetsViewModel(petRepository: repository),
        child: const MyPetsScreen(),
      ),
    ),
  );
}

void main() {
  testWidgets('shows the pets with their species', (tester) async {
    await _pumpScreen(
      tester,
      PetRepositoryFake(
        pets: [
          Pet(
            id: 'p1',
            name: 'Bantay',
            species: Species.dog,
            createdAt: DateTime(2026, 1, 1),
          ),
          Pet(
            id: 'p2',
            name: 'Muning',
            species: Species.cat,
            createdAt: DateTime(2026, 2, 1),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bantay'), findsOneWidget);
    expect(find.text('Dog'), findsOneWidget);
    expect(find.text('Muning'), findsOneWidget);
    expect(find.text('Cat'), findsOneWidget);
  });

  testWidgets('shows the loading state, then the list', (tester) async {
    final PetRepositoryFake repository = PetRepositoryFake(
      state: const PetsLoading(),
    );
    await _pumpScreen(tester, repository);
    await tester.pump();

    expect(find.text('Screen 19'), findsOneWidget);

    repository.setState(null);
    await tester.pumpAndSettle();

    expect(find.text('Screen 19'), findsNothing);
  });

  testWidgets('shows the empty state with no pets', (tester) async {
    await _pumpScreen(tester, PetRepositoryFake());
    await tester.pumpAndSettle();

    expect(find.text('Screen 17'), findsOneWidget);
  });

  testWidgets('shows an error with Retry when loading fails', (tester) async {
    await _pumpScreen(
      tester,
      PetRepositoryFake(
        state: const PetsFailed(PetException(PetError.offline)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);
  });
}
