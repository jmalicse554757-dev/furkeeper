import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/reminders/notification_feed.dart';
import 'package:furkeeper/ui/reminders/notifications_viewmodel.dart';

const Pet _bantay = Pet(id: 'p1', name: 'Bantay', species: Species.dog);
final DateTime _now = DateTime(2026, 11, 21, 9);

Future<void> _settle() async {
  for (int i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late NotificationRepositoryFake notifications;
  late ReminderRepositoryFake reminders;

  Future<NotificationsViewModel> make() async {
    final UserRepositoryFake users = UserRepositoryFake();
    final NotificationsViewModel vm = NotificationsViewModel(
      feed: NotificationFeed(
        pets: PetRepositoryFake(pets: [_bantay]),
        records: RecordRepositoryFake(
          records: [
            PetRecord(
              id: 'r',
              petId: 'p1',
              type: RecordType.deworming,
              title: 'Deworming',
              dateGiven: DateTime(2026, 9, 1),
              nextDue: DateTime(2026, 11, 20),
              createdAt: DateTime(2026, 9, 1),
            ),
          ],
        ),
        users: users,
        auth: AuthRepositoryFake(
          users: users,
          signedIn: const AppUser(uid: 'u'),
        ),
        notifications: notifications,
        now: () => _now,
      ),
      reminders: reminders,
    );
    addTearDown(vm.dispose);
    await _settle();
    return vm;
  }

  setUp(() {
    notifications = NotificationRepositoryFake(
      updates: [
        AppUpdate(
          id: 'u1',
          title: 'New clinic near you',
          body: 'Sample Animal Hospital was added.',
          read: false,
          createdAt: DateTime(2026, 11, 18, 10),
        ),
      ],
    );
    reminders = ReminderRepositoryFake();
  });

  test('today / earlier; filters; Mochi line counts BR-15 too', () async {
    final NotificationsViewModel vm = await make();
    expect(vm.loading, isFalse);
    expect(vm.today.map((e) => e.title), ['Deworming is overdue']);
    expect(vm.earlier.first.title, 'Deworming is due today');
    vm.setFilter(FeedFilter.updates);
    expect(vm.today, isEmpty);
    expect(vm.earlier.single.title, 'New clinic near you');
    // Overdue deworming + the missing anti-rabies prompt.
    expect(vm.mochiLine, '2 care reminders need you');
    expect(vm.remindersAllowed, isFalse);
  });

  test('open marks one read; Mark all read marks the rest', () async {
    final NotificationsViewModel vm = await make();
    await vm.open(vm.today.first);
    await _settle();
    expect(vm.today.first.read, isTrue);
    expect(vm.hasUnread, isTrue);
    await vm.markAllRead.execute();
    await _settle();
    expect(vm.hasUnread, isFalse);
    expect(notifications.updates.single.read, isTrue);
  });

  test('Turn on asks the phone', () async {
    final NotificationsViewModel vm = await make();
    await vm.turnOn.execute();
    expect(vm.remindersAllowed, isTrue);
  });
}
