import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/ui/reminders/allow_notifications_screen.dart';
import 'package:furkeeper/ui/reminders/allow_notifications_viewmodel.dart';

import '../../helpers/pump_app.dart';

Future<GoRouter> _open(
  WidgetTester tester,
  ReminderRepositoryFake reminders,
) async {
  final GoRouter router = await pumpApp(
    tester,
    reminderRepository: reminders,
    petRepository: PetRepositoryFake(
      pets: [
        Pet(
          id: 'Pet1aaaaaaaaaaaaaaaa',
          name: 'Bantay',
          species: Species.dog,
          createdAt: DateTime(2026, 1, 1),
        ),
      ],
    ),
  );
  router.goNamed(AppRouteNames.allowNotifications);
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('page 17: preview, title, text, both buttons', (tester) async {
    await _open(tester, ReminderRepositoryFake());
    expect(find.text(AllowNotificationsScreen.title(null)), findsOneWidget);
    expect(find.text(AllowNotificationsScreen.body), findsOneWidget);
    expect(find.text('FurKeeper · in 3 days'), findsOneWidget);
    expect(find.text(AllowNotificationsScreen.turnOnLabel), findsOneWidget);
    expect(find.text(AllowNotificationsScreen.laterLabel), findsOneWidget);
  });

  testWidgets('Turn on reminders → system dialog → Home', (tester) async {
    final ReminderRepositoryFake reminders = ReminderRepositoryFake();
    await _open(tester, reminders);
    await tester.tap(find.text(AllowNotificationsScreen.turnOnLabel));
    await tester.pumpAndSettle();
    expect(reminders.calls['requestPermission'], 1);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('denied → Home with a gentle note', (tester) async {
    final ReminderRepositoryFake reminders = ReminderRepositoryFake()
      ..grant = false;
    await _open(tester, reminders);
    await tester.tap(find.text(AllowNotificationsScreen.turnOnLabel));
    await tester.pumpAndSettle();
    expect(
      find.text(AllowNotificationsViewModel.deniedMessage),
      findsOneWidget,
    );
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('Maybe later → Home, no system dialog', (tester) async {
    final ReminderRepositoryFake reminders = ReminderRepositoryFake();
    await _open(tester, reminders);
    await tester.tap(find.text(AllowNotificationsScreen.laterLabel));
    await tester.pumpAndSettle();
    expect(reminders.shown, isTrue);
    expect(reminders.calls['requestPermission'], isNull);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('first pet saved → screen 15 (once)', (tester) async {
    final ReminderRepositoryFake reminders = ReminderRepositoryFake();
    final GoRouter router = await pumpApp(
      tester,
      reminderRepository: reminders,
      petRepository: PetRepositoryFake(),
    );
    router.goNamed(AppRouteNames.addPet);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(AppTextField, 'Name'),
        matching: find.byType(TextField),
      ),
      'Bantay',
    );
    await tester.tap(find.bySemanticsLabel('Dog'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save pet'));
    await tester.tap(find.text('Save pet'));
    await tester.pumpAndSettle();
    expect(find.byType(AllowNotificationsScreen), findsOneWidget);

    await tester.tap(find.text(AllowNotificationsScreen.laterLabel));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('smoke fix: an existing user with pets sees it once on Home', (
    tester,
  ) async {
    final ReminderRepositoryFake reminders = ReminderRepositoryFake();
    await pumpApp(
      tester,
      reminderRepository: reminders,
      petRepository: PetRepositoryFake(
        pets: [
          Pet(
            id: 'Pet1aaaaaaaaaaaaaaaa',
            name: 'Bantay',
            species: Species.dog,
            createdAt: DateTime(2026, 1, 1),
          ),
        ],
      ),
    );
    expect(find.byType(AllowNotificationsScreen), findsOneWidget);
    await tester.tap(find.text(AllowNotificationsScreen.laterLabel));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(AllowNotificationsScreen), findsNothing);
  });

  testWidgets('already shown, or no living pets: Home only', (tester) async {
    await pumpApp(
      tester,
      reminderRepository: ReminderRepositoryFake(),
      petRepository: PetRepositoryFake(),
    );
    expect(find.byType(AllowNotificationsScreen), findsNothing);
  });
}
