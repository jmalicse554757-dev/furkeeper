import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_local_notifications/src/platform_flutter_local_notifications.dart'
    show AndroidFlutterLocalNotificationsPlugin;
import 'package:furkeeper/data/services/local_notification_service.dart';
import 'package:timezone/timezone.dart' as tz;

const MethodChannel _notifications = MethodChannel(
  'dexterous.com/flutter/local_notifications',
);
const MethodChannel _timezone = MethodChannel('flutter_timezone');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<MethodCall> notificationCalls = [];
  final List<int> pendingIds = [1, 2, 3, 4];
  String zone = 'Asia/Manila';
  bool permission = false;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    notificationCalls.clear();
    pendingIds
      ..clear()
      ..addAll([1, 2, 3, 4]);
    zone = 'Asia/Manila';
    permission = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(_timezone, (MethodCall call) async {
        if (call.method == 'getLocalTimezone') {
          return {'identifier': zone, 'name': 'Test zone'};
        }
        return null;
      })
      ..setMockMethodCallHandler(_notifications, (MethodCall call) async {
        notificationCalls.add(call);
        switch (call.method) {
          case 'getPendingNotificationRequests':
          case 'pendingNotificationRequests':
            return [
              for (final int id in pendingIds)
                {'id': id, 'title': 'pending-$id', 'body': '', 'payload': ''},
            ];
          case 'areNotificationsEnabled':
            return permission;
          case 'requestNotificationsPermission':
            return permission;
          case 'initialize':
          case 'zonedSchedule':
          case 'show':
          case 'cancel':
          case 'cancelAll':
            return true;
          default:
            return null;
        }
      });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(_timezone, null)
      ..setMockMethodCallHandler(_notifications, null);
  });

  test(
    'replaceAll preserves debug IDs 1–2 and cancels stale ordinary IDs',
    () async {
      final FlutterLocalNotificationService service =
          FlutterLocalNotificationService();
      await service.init(onTap: (_) {});

      await service.replaceAll([
        ScheduledNotice(
          id: 8,
          title: 'Due soon',
          body: 'A record is due',
          // Far future: the plugin refuses a time in the past.
          at: tz.TZDateTime(tz.getLocation('Asia/Manila'), 2099, 12, 6, 0, 15),
          payload: 'record|pet-1|record-1',
        ),
      ]);

      final List<int> cancelled = [
        for (final MethodCall call in notificationCalls)
          if (call.method == 'cancel')
            (call.arguments as Map<Object?, Object?>)['id']! as int,
      ];
      expect(cancelled, [3, 4]);
      expect(cancelled, isNot(contains(1)));
      expect(cancelled, isNot(contains(2)));

      final MethodCall scheduled = notificationCalls.singleWhere(
        (call) => call.method == 'zonedSchedule',
      );
      final Map<Object?, Object?> args =
          scheduled.arguments as Map<Object?, Object?>;
      expect(args['id'], 8);
      expect(args['title'], 'Due soon');
      final String scheduledAt = args['scheduledDateTime'] as String;
      expect(scheduledAt, startsWith('2099-12-06T00:15:00'));
    },
  );

  test(
    'same id schedules as replacement; cancellation never touches reserved ids',
    () async {
      final FlutterLocalNotificationService service =
          FlutterLocalNotificationService();
      await service.init(onTap: (_) {});
      final tz.TZDateTime at = tz.TZDateTime(
        tz.getLocation('Asia/Manila'),
        2099,
        12,
        7,
        8,
      );

      await service.schedule(
        ScheduledNotice(
          id: 55,
          title: 'Old title',
          body: 'Old body',
          at: at,
          payload: 'record|p|r',
        ),
      );
      await service.schedule(
        ScheduledNotice(
          id: 55,
          title: 'Replacement',
          body: 'New body',
          at: at,
          payload: 'record|p|r',
        ),
      );

      final List<MethodCall> scheduled = notificationCalls
          .where((call) => call.method == 'zonedSchedule')
          .toList();
      expect(scheduled, hasLength(2));
      expect(scheduled.map((call) => (call.arguments as Map)['id']), [55, 55]);
      expect((scheduled.last.arguments as Map)['title'], 'Replacement');
      expect(reservedIds, {1, 2});
    },
  );

  test(
    'timezone changes are detected and denied permission stays denied',
    () async {
      final FlutterLocalNotificationService service =
          FlutterLocalNotificationService();
      await service.init(onTap: (_) {});
      expect(await service.syncTimeZone(), isFalse);
      zone = 'UTC';
      expect(await service.syncTimeZone(), isTrue);
      expect(await service.syncTimeZone(), isFalse);

      permission = false;
      expect(await service.enabled(), isFalse);
      expect(await service.requestPermission(), isFalse);
      expect(
        notificationCalls.map((call) => call.method),
        contains('requestNotificationsPermission'),
      );
    },
  );

  test('cancelAll and pendingCount use the fake channel only', () async {
    final FlutterLocalNotificationService service =
        FlutterLocalNotificationService();
    await service.init(onTap: (_) {});
    expect(await service.pendingCount(), 4);
    await service.cancelAll();
    expect(notificationCalls.map((call) => call.method), contains('cancelAll'));
  });
}
