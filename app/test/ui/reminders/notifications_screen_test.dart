import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/records/record_details_screen.dart';
import 'package:furkeeper/ui/reminders/notifications_screen.dart';

import '../../helpers/pump_app.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  createdAt: DateTime(2026, 1, 1),
);

DateTime _today() {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// Due 2 days ago: overdue reminders went out; also an anti-rabies record
/// so there's no BR-15 prompt.
List<PetRecord> _records() {
  final DateTime t = _today();
  return [
    PetRecord(
      id: 'Rec1aaaaaaaaaaaaaaaa',
      petId: _bantay.id,
      type: RecordType.heartworm,
      title: 'Heartworm prevention',
      dateGiven: t.subtract(const Duration(days: 40)),
      nextDue: t.subtract(const Duration(days: 2)),
      createdAt: t.subtract(const Duration(days: 40)),
    ),
    PetRecord(
      id: 'Rec2bbbbbbbbbbbbbbbb',
      petId: _bantay.id,
      type: RecordType.vaccine,
      title: 'Anti-rabies',
      dateGiven: t.subtract(const Duration(days: 40)),
      nextDue: t.add(const Duration(days: 300)),
      createdAt: t.subtract(const Duration(days: 40)),
    ),
  ];
}

Future<GoRouter> _open(
  WidgetTester tester, {
  ReminderRepositoryFake? reminders,
  NotificationRepositoryFake? notifications,
  List<PetRecord>? records,
}) async {
  tester.view
    ..physicalSize = const Size(1170, 2532)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final GoRouter router = await pumpApp(
    tester,
    petRepository: PetRepositoryFake(pets: [_bantay]),
    recordRepository: RecordRepositoryFake(records: records ?? _records()),
    reminderRepository: reminders ?? ReminderRepositoryFake(isAllowed: true),
    notificationRepository: notifications ?? NotificationRepositoryFake(),
  );
  router.pushNamed(AppRouteNames.notifications);
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('page 24: header, Mochi card, filters, rows with dots', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text(NotificationsScreen.markAllLabel), findsOneWidget);
    expect(find.text('Mochi checked your list'), findsOneWidget);
    expect(find.text('1 care reminder needs you'), findsOneWidget);
    for (final String f in ['All', 'Reminders', 'Updates']) {
      expect(find.bySemanticsLabel(f), findsOneWidget);
    }
    // Due 2 days ago: yesterday's overdue reminder is always under
    // EARLIER (today's 8:00 AM one may not have gone out yet).
    await tester.scrollUntilVisible(find.text('EARLIER'), 200);
    expect(find.text('EARLIER'), findsOneWidget);
    expect(find.text('Heartworm prevention is overdue'), findsWidgets);
    expect(find.text(NotificationsScreen.offTitle), findsNothing);
  });

  testWidgets('Updates filter shows updates only; Mark all read clears', (
    tester,
  ) async {
    final NotificationRepositoryFake notifications = NotificationRepositoryFake(
      updates: [
        AppUpdate(
          id: 'u1',
          title: 'Your report FK-0042 is in review',
          body: 'Thanks! The team is checking it.',
          read: false,
          createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
      ],
    );
    await _open(tester, notifications: notifications);
    await tester.tap(find.bySemanticsLabel('Updates'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Your report FK-0042 is in review'),
      200,
    );
    expect(find.text('Your report FK-0042 is in review'), findsOneWidget);
    expect(find.text('Heartworm prevention is overdue'), findsNothing);

    await tester.tap(find.text(NotificationsScreen.markAllLabel));
    await tester.pumpAndSettle();
    expect(notifications.updates.single.read, isTrue);
    expect(notifications.readKeys, isNotEmpty);
    expect(find.text(NotificationsScreen.markAllLabel), findsNothing);
  });

  testWidgets('a reminder row marks read and opens Record details', (
    tester,
  ) async {
    final NotificationRepositoryFake notifications =
        NotificationRepositoryFake();
    await _open(tester, notifications: notifications);
    // The overdue heartworm reminder shows in both Today and Earlier, so the
    // text matches more than once; scroll to (and tap) the first match.
    await tester.scrollUntilVisible(
      find.text('Heartworm prevention is overdue').first,
      200,
    );
    await tester.tap(find.text('Heartworm prevention is overdue').first);
    await tester.pumpAndSettle();
    expect(find.byType(RecordDetailsScreen), findsOneWidget);
    expect(notifications.readKeys, hasLength(1));
  });

  testWidgets('reminders off: the card turns them on', (tester) async {
    final ReminderRepositoryFake reminders = ReminderRepositoryFake();
    await _open(tester, reminders: reminders);
    expect(find.text(NotificationsScreen.offTitle), findsOneWidget);
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(reminders.calls['requestPermission'], 1);
    expect(find.text(NotificationsScreen.offTitle), findsNothing);
  });

  testWidgets('all caught up: the friendly empty state with one Buddy', (
    tester,
  ) async {
    await _open(tester, records: const []);
    expect(find.text(NotificationsScreen.emptyTitle), findsOneWidget);
    // The status card is hidden when empty, so the only Buddy is the empty
    // state's.
    expect(find.byType(BuddyImage), findsOneWidget);
    expect(find.text(NotificationsScreen.checkedTitle(null)), findsNothing);
  });

  testWidgets(
    'Home: the bell shows an unread count, cleared by Mark all read',
    (tester) async {
      tester.view
        ..physicalSize = const Size(1170, 2532)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final NotificationRepositoryFake notifications =
          NotificationRepositoryFake();
      final GoRouter router = await pumpApp(
        tester,
        petRepository: PetRepositoryFake(pets: [_bantay]),
        recordRepository: RecordRepositoryFake(records: _records()),
        notificationRepository: notifications,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'^Notifications, \d+ unread$')),
        findsOneWidget,
      );

      router.pushNamed(AppRouteNames.notifications);
      await tester.pumpAndSettle();
      await tester.tap(find.text(NotificationsScreen.markAllLabel));
      await tester.pumpAndSettle();
      router.pop();
      await tester.pumpAndSettle();
      // Home builds a fresh feed: everything is read now.
      router.goNamed(AppRouteNames.pets);
      await tester.pumpAndSettle();
      router.goNamed(AppRouteNames.home);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Notifications'), findsOneWidget);
    },
  );
}
