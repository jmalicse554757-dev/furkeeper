import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/pets/my_pets_screen.dart';
import 'package:furkeeper/ui/pets/my_pets_viewmodel.dart';
import 'package:furkeeper/utils/result.dart';

import 'my_pets_test_helpers.dart';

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
  testWidgets('shows the pets', (tester) async {
    await _pumpScreen(tester, PetRepositoryFake());
    await tester.pumpAndSettle();

    expect(find.text('Bantay'), findsOneWidget);
    expect(find.text('Muning'), findsOneWidget);
  });

  testWidgets('shows the loading state, then the pets', (tester) async {
    final repository = PendingPetRepository();
    await _pumpScreen(tester, repository);

    expect(find.text('Screen 19'), findsOneWidget);

    repository.completer.complete(const Result.ok([]));
    await tester.pumpAndSettle();

    expect(find.text('Screen 19'), findsNothing);
  });

  testWidgets('shows the empty state with no pets', (tester) async {
    await _pumpScreen(tester, PetRepositoryFake(pets: const []));
    await tester.pumpAndSettle();

    expect(find.text('Screen 17'), findsOneWidget);
  });

  testWidgets('shows an error with Retry when loading fails', (tester) async {
    await _pumpScreen(tester, FailingPetRepository());
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);
  });
}
