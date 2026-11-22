import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/reminder/reminder_repository_fake.dart';
import 'package:furkeeper/ui/reminders/allow_notifications_viewmodel.dart';

void main() {
  group('AllowNotificationsViewModel', () {
    test('Turn on asks the phone; Maybe later only marks it shown', () async {
      final ReminderRepositoryFake reminders = ReminderRepositoryFake();
      final AllowNotificationsViewModel vm = AllowNotificationsViewModel(
        reminders: reminders,
      );
      addTearDown(vm.dispose);
      await vm.later.execute();
      expect(reminders.shown, isTrue);
      expect(reminders.calls['requestPermission'], isNull);
      await vm.turnOn.execute();
      expect(reminders.calls['requestPermission'], 1);
      expect(reminders.isAllowed, isTrue);
    });
  });
}
