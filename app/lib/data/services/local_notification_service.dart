import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// One reminder for the phone to show at [at] (local time).
class ScheduledNotice {
  const ScheduledNotice({
    required this.id,
    required this.title,
    required this.body,
    required this.at,
    required this.payload,
  });

  final int id;
  final String title;
  final String body;
  final DateTime at;

  /// What a tap opens ("record|petId|recordId"); ids only, never names.
  final String payload;
}

/// Reminders on this phone (flutter_local_notifications; no server in
/// Phase 1). No logic: ReminderRepository decides what to schedule.
abstract interface class LocalNotificationService {
  /// Sets up time zones, the channel and tap handling. Call once.
  Future<void> init({required void Function(String payload) onTap});

  /// The payload of the reminder that opened the app, if any.
  Future<String?> launchPayload();

  /// True when the phone lets the app show notifications.
  Future<bool> enabled();

  /// Android 13+: the system "Allow notifications?" dialog. True = allowed.
  Future<bool> requestPermission();

  /// Makes the scheduled reminders equal to [notices]: schedules them and
  /// cancels other pending ones, except the [reservedIds] (debug tests), so
  /// a re-plan never wipes a test reminder.
  Future<void> replaceAll(List<ScheduledNotice> notices);

  /// Schedules one reminder and leaves the others alone.
  Future<void> schedule(ScheduledNotice notice);

  /// Shows a notification right now (debug: "can it show at all?").
  Future<void> showNow({
    required int id,
    required String title,
    required String body,
  });

  /// How many reminders are waiting on this phone.
  Future<int> pendingCount();

  Future<void> cancelAll();

  /// Reads the phone's time zone; true when it changed since the last call
  /// (the plan must be scheduled again).
  Future<bool> syncTimeZone();
}

/// Ids the plan never uses or cancels (debug test reminders).
const Set<int> reservedIds = {1, 2};

class FlutterLocalNotificationService implements LocalNotificationService {
  FlutterLocalNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  String? _zone;

  /// The Android channel the user sees in system settings.
  static const AndroidNotificationDetails _android = AndroidNotificationDetails(
    'care_reminders',
    'Care reminders',
    channelDescription:
        'Due dates of your pets: 3 days before, 1 day '
        'before, on the day, and when overdue.',
    importance: Importance.high,
    priority: Priority.high,
  );

  AndroidFlutterLocalNotificationsPlugin? get _androidPlugin => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> init({required void Function(String payload) onTap}) async {
    tzdata.initializeTimeZones();
    await syncTimeZone();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        final String? payload = response.payload;
        if (payload != null) onTap(payload);
      },
    );
  }

  @override
  Future<String?> launchPayload() async {
    final NotificationAppLaunchDetails? details = await _plugin
        .getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    return details.notificationResponse?.payload;
  }

  @override
  Future<bool> enabled() async =>
      await _androidPlugin?.areNotificationsEnabled() ?? false;

  @override
  Future<bool> requestPermission() async =>
      await _androidPlugin?.requestNotificationsPermission() ?? false;

  @override
  Future<void> replaceAll(List<ScheduledNotice> notices) async {
    final Set<int> keep = {for (final ScheduledNotice n in notices) n.id};
    for (final PendingNotificationRequest p
        in await _plugin.pendingNotificationRequests()) {
      if (!keep.contains(p.id) && !reservedIds.contains(p.id)) {
        await _plugin.cancel(id: p.id);
      }
    }
    // The same id replaces the old one.
    for (final ScheduledNotice n in notices) {
      await schedule(n);
    }
  }

  @override
  Future<void> schedule(ScheduledNotice n) => _plugin.zonedSchedule(
    id: n.id,
    title: n.title,
    body: n.body,
    payload: n.payload,
    scheduledDate: tz.TZDateTime.from(n.at, tz.local),
    notificationDetails: const NotificationDetails(android: _android),
    // Inexact: no exact-alarm permission needed (M5 plan); Android may
    // deliver it some minutes late, mostly on an idle phone or emulator.
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
  );

  @override
  Future<void> showNow({
    required int id,
    required String title,
    required String body,
  }) => _plugin.show(
    id: id,
    title: title,
    body: body,
    notificationDetails: const NotificationDetails(android: _android),
  );

  @override
  Future<int> pendingCount() async =>
      (await _plugin.pendingNotificationRequests()).length;

  @override
  Future<void> cancelAll() => _plugin.cancelAll();

  @override
  Future<bool> syncTimeZone() async {
    String zone;
    try {
      zone = (await FlutterTimezone.getLocalTimezone()).identifier;
      tz.setLocalLocation(tz.getLocation(zone));
    } on Object {
      // Unknown name: the Philippines (FurKeeper's users).
      zone = 'Asia/Manila';
      tz.setLocalLocation(tz.getLocation(zone));
      debugPrint('Time zone not found; using Asia/Manila');
    }
    final bool changed = _zone != null && _zone != zone;
    _zone = zone;
    return changed;
  }
}
