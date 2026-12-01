import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/reminders/allow_notifications_screen.dart';
import 'package:furkeeper/ui/reminders/notifications_screen.dart';

import '../helpers/pump_app.dart';

/// F25: the M5 steps of docs/handoff/Final_phone_check.md that do not need a
/// real phone. "A reminder arrives" steps need a real phone (see
/// fk-freebuff-notes/phone_check_split.md).

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  createdAt: DateTime(2026, 1, 1),
);

NotificationRepositoryFake _oneUnread() => NotificationRepositoryFake(
  updates: [
    AppUpdate(
      id: 'u1',
      title: 'Your report is in review',
      body: 'FK-0001 · In review',
      read: false,
      createdAt: DateTime.now(),
    ),
  ],
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<ReminderRepositoryFake> _openAllow(
  WidgetTester tester, {
  bool shown = false,
}) async {
  final ReminderRepositoryFake reminders = ReminderRepositoryFake(
    shown: shown,
  );
  final GoRouter router = await pumpApp(
    tester,
    petRepository: PetRepositoryFake(),
    reminderRepository: reminders,
  );
  router.pushNamed(AppRouteNames.allowNotifications);
  await tester.pumpAndSettle();
  return reminders;
}

void main() {
  // ---------- A) Allow notifications (page 17) ----------

  testWidgets('M5-A1 the prompt shows the bell, samples and both buttons', (
    tester,
  ) async {
    await _openAllow(tester);

    expect(find.text(AllowNotificationsScreen.title), findsOneWidget);
    expect(find.text(AllowNotificationsScreen.body), findsOneWidget);
    expect(
      find.text(AllowNotificationsScreen.turnOnLabel),
      findsOneWidget,
    );
    expect(find.text(AllowNotificationsScreen.laterLabel), findsOneWidget);
  });

  testWidgets('M5-A2 Turn on reminders asks Android for permission', (
    tester,
  ) async {
    final ReminderRepositoryFake reminders = await _openAllow(tester);

    await _tap(tester, find.byType(PrimaryButton));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(reminders.calls['requestPermission'], 1);
    expect(find.text('SOS'), findsWidgets);
  });

  testWidgets('M5-A3 Maybe later goes Home without asking Android', (
    tester,
  ) async {
    final ReminderRepositoryFake reminders = await _openAllow(tester);

    await _tap(tester, find.text(AllowNotificationsScreen.laterLabel));

    expect(reminders.calls['requestPermission'], isNull);
    expect(find.text('SOS'), findsWidgets);
  });

  // ---------- D) Notifications list (page 24) ----------

  testWidgets('M5-D1 the bell opens the notifications page', (tester) async {
    final GoRouter router = await pumpApp(
      tester,
      petRepository: PetRepositoryFake(pets: [_bantay]),
      notificationRepository: _oneUnread(),
      reminderRepository: ReminderRepositoryFake(isAllowed: true, shown: true),
    );

    expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
    await _tap(tester, find.byIcon(Icons.notifications_none_rounded));

    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      AppPaths.notifications,
    );
    expect(find.text(NotificationsScreen.markAllLabel), findsOneWidget);
  });

  testWidgets('M5-D2 the page has Mark all read, the chips and the sections', (
    tester,
  ) async {
    final GoRouter router = await pumpApp(
      tester,
      petRepository: PetRepositoryFake(pets: [_bantay]),
      notificationRepository: _oneUnread(),
      reminderRepository: ReminderRepositoryFake(isAllowed: true, shown: true),
    );
    router.go(AppPaths.notifications);
    await tester.pumpAndSettle();

    expect(find.text(NotificationsScreen.markAllLabel), findsOneWidget);
    for (final String chip in ['All', 'Reminders', 'Updates']) {
      expect(find.bySemanticsLabel(chip), findsWidgets, reason: chip);
    }
    expect(find.textContaining('Mochi checked your list'), findsWidgets);
  });

  testWidgets('M5-D3 Mark all read is done in one tap', (tester) async {
    final GoRouter router = await pumpApp(
      tester,
      petRepository: PetRepositoryFake(pets: [_bantay]),
      notificationRepository: _oneUnread(),
      reminderRepository: ReminderRepositoryFake(isAllowed: true, shown: true),
    );
    router.go(AppPaths.notifications);
    await tester.pumpAndSettle();

    await _tap(tester, find.text(NotificationsScreen.markAllLabel));

    // Nothing is unread any more, so the button goes away.
    expect(find.text(NotificationsScreen.markAllLabel), findsNothing);
  });

  testWidgets('M5-D5 with reminders off the list offers Turn on', (
    tester,
  ) async {
    final GoRouter router = await pumpApp(
      tester,
      petRepository: PetRepositoryFake(pets: [_bantay]),
      reminderRepository: ReminderRepositoryFake(isAllowed: false, shown: true),
    );
    router.go(AppPaths.notifications);
    await tester.pumpAndSettle();

    expect(find.text(NotificationsScreen.offTitle), findsOneWidget);
    expect(find.text('Turn on'), findsOneWidget);
  });

  testWidgets('M5-D4 tapping Turn on asks Android once', (tester) async {
    final ReminderRepositoryFake reminders = ReminderRepositoryFake(
      isAllowed: false,
      shown: true,
    );
    final GoRouter router = await pumpApp(
      tester,
      petRepository: PetRepositoryFake(pets: [_bantay]),
      reminderRepository: reminders,
    );
    router.go(AppPaths.notifications);
    await tester.pumpAndSettle();

    await _tap(tester, find.text('Turn on'));

    expect(reminders.calls['requestPermission'], 1);
  });
}
