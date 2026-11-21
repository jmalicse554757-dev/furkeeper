import 'package:furkeeper/data/services/local_notification_service.dart';

/// In-memory [LocalNotificationService]: what's scheduled right now.
class FakeLocalNotificationService implements LocalNotificationService {
  /// Scheduled reminders by id.
  final Map<int, ScheduledNotice> scheduled = {};

  /// How many times each method ran.
  final Map<String, int> calls = {};

  bool isEnabled = false;
  bool grant = true;
  String? launch;
  bool zoneChanges = false;
  void Function(String payload)? onTap;

  void _call(String name) =>
      calls.update(name, (n) => n + 1, ifAbsent: () => 1);

  List<ScheduledNotice> get sorted =>
      scheduled.values.toList()..sort((a, b) => a.at.compareTo(b.at));

  @override
  Future<void> init({required void Function(String payload) onTap}) async {
    _call('init');
    this.onTap = onTap;
  }

  @override
  Future<String?> launchPayload() async => launch;

  @override
  Future<bool> enabled() async => isEnabled;

  @override
  Future<bool> requestPermission() async {
    _call('requestPermission');
    isEnabled = grant;
    return grant;
  }

  @override
  Future<void> replaceAll(List<ScheduledNotice> notices) async {
    _call('replaceAll');
    scheduled
      ..clear()
      ..addEntries(notices.map((n) => MapEntry(n.id, n)));
  }

  @override
  Future<void> cancelAll() async {
    _call('cancelAll');
    scheduled.clear();
  }

  @override
  Future<bool> syncTimeZone() async {
    _call('syncTimeZone');
    final bool changed = zoneChanges;
    zoneChanges = false;
    return changed;
  }
}
