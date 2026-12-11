import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/services/local_notification_service.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';
import 'package:furkeeper/utils/non_fatal.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

/// F11 (A1 audit, planner pick A): the phone notification never names the
/// pet or the record, because it shows on a locked screen. The in-app
/// Notifications list (behind sign-in) keeps the full text from the plan.
const String reminderNoticeTitle = 'Care reminder';
const String reminderNoticeBody =
    'A care item is due for your pet. Open FurKeeper to see it.';

class ReminderRepositoryLocal implements ReminderRepository {
  ReminderRepositoryLocal({
    required this._auth,
    required this._pets,
    required this._records,
    required this._users,
    required this._notifications,
    required this._prefs,
    DateTime Function()? now,
    this.debounce = const Duration(milliseconds: 300),
    void Function(String message)? log,
    this.reportError,
  }) : _now = now ?? DateTime.now,
       _log = log ?? _debugLog;

  static void _debugLog(String message) => debugPrint(message);

  static const String explainerKey = 'reminders.explainerShown';

  final AuthRepository _auth;
  final PetRepository _pets;
  final RecordRepository _records;
  final UserRepository _users;
  final LocalNotificationService _notifications;
  final LocalPrefsService _prefs;
  final DateTime Function() _now;

  /// Changes closer together than this are scheduled once.
  final Duration debounce;

  /// Counts and error types only, never titles or names (15.7).
  final void Function(String message) _log;

  /// Reports a caught background error as non-fatal (null in tests and when
  /// crash reporting is off). Given a PII-free error only.
  final void Function(Object error, StackTrace stack)? reportError;

  final StreamController<ReminderTap> _taps = StreamController.broadcast();
  StreamSubscription<AppUser?>? _userSub;
  StreamSubscription<PetsState>? _petsSub;
  StreamSubscription<RecordsState>? _recordsSub;
  StreamSubscription<ProfileState>? _profileSub;
  Timer? _timer;

  String? _uid;
  List<Pet>? _living;
  Set<String>? _recordIds;
  Map<String, List<PetRecord>>? _byPet;
  UserSettings? _settings;

  /// The last plan sent to the phone (to skip identical ones).
  String? _applied;
  bool _started = false;

  @override
  Stream<ReminderTap> get taps => _taps.stream;

  void _onTap(String payload) {
    final ReminderTap? tap = ReminderTap.parse(payload);
    if (tap != null) _taps.add(tap);
  }

  /// Logs a caught background error and, when wired, reports it as non-fatal
  /// (BR: reminders keep working either way). The report carries only the
  /// [operation] label and the error type, never names or record text.
  void _swallow(String operation, Object error, StackTrace stack) {
    _log('Reminders $operation failed (${error.runtimeType})');
    reportError?.call(NonFatalReport(operation, error), stack);
  }

  @override
  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      await _notifications.init(onTap: _onTap);
      final String? launch = await _notifications.launchPayload();
      if (launch != null) {
        // Sent after the first frame has a listener.
        scheduleMicrotask(() => _onTap(launch));
      }
    } on Object catch (error, stack) {
      _swallow('init', error, stack);
    }
    _userSub = _auth.watchUser().listen(
      (AppUser? user) => _follow(user?.uid),
      onError: (Object _) => _follow(null),
    );
  }

  void _follow(String? uid) {
    if (uid == _uid && _petsSub != null) return;
    _uid = uid;
    _petsSub?.cancel();
    _recordsSub?.cancel();
    _profileSub?.cancel();
    _petsSub = _recordsSub = _profileSub = null;
    _living = null;
    _recordIds = null;
    _byPet = null;
    _settings = null;
    _timer?.cancel();
    if (uid == null) {
      // Sign-out: nothing may fire for the old account.
      _applied = null;
      unawaited(_cancelAll());
      return;
    }
    _petsSub = _pets.watchPets().listen((PetsState state) {
      if (state is! PetsReady) return;
      _living = [
        for (final Pet p in state.pets)
          if (!p.passedAway) p,
      ];
      _followRecords();
      _changed();
    });
    _profileSub = _users.watchProfile(uid).listen((ProfileState state) {
      if (state is ProfilePresent) {
        _settings = state.profile.settings;
        _changed();
      }
    });
  }

  void _followRecords() {
    final Set<String> ids = {for (final Pet p in _living!) p.id};
    if (_recordIds != null && setEquals(ids, _recordIds)) return;
    _recordIds = ids;
    _recordsSub?.cancel();
    _byPet = null;
    _recordsSub = _records.watchRecords(ids).listen((RecordsState state) {
      if (state is! RecordsReady) return;
      _byPet = state.byPet;
      _changed();
    });
  }

  void _changed() {
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(_apply()));
  }

  Future<void> _apply({bool force = false}) async {
    final List<Pet>? living = _living;
    final Map<String, List<PetRecord>>? byPet = _byPet;
    if (_uid == null || living == null || byPet == null) return;
    final ReminderTimes times = ReminderTimes.from(_settings);
    final List<PlannedReminder> plan = ReminderPlanner.plan(
      living,
      byPet,
      times,
      _now(),
    );
    // D8: birthday mornings (living pets only; neutral text).
    final List<PlannedBirthday> birthdays = ReminderPlanner.birthdays(
      living,
      times,
      _now(),
    );
    final String signature = [
      for (final PlannedReminder p in plan)
        '${p.id}@${p.at.toIso8601String()}|${p.title}|${p.body}',
      for (final PlannedBirthday b in birthdays)
        '${b.id}@${b.at.toIso8601String()}|birthday',
    ].join('\n');
    if (!force && signature == _applied) return;
    try {
      await _notifications.replaceAll([
        for (final PlannedReminder p in plan)
          ScheduledNotice(
            id: p.id,
            title: reminderNoticeTitle,
            body: reminderNoticeBody,
            at: p.at,
            payload: ReminderTap(petId: p.petId, recordId: p.recordId).payload,
          ),
        for (final PlannedBirthday b in birthdays)
          ScheduledNotice(
            id: b.id,
            title: birthdayNoticeTitle,
            body: birthdayNoticeBody,
            at: b.at,
            payload: ReminderTap.birthday(b.petId).payload,
          ),
      ]);
      _applied = signature;
      _log('Reminders scheduled: ${plan.length} + ${birthdays.length}');
    } on Object catch (error, stack) {
      _swallow('schedule', error, stack);
    }
  }

  Future<void> _cancelAll() async {
    try {
      await _notifications.cancelAll();
    } on Object catch (error, stack) {
      _swallow('cancel', error, stack);
    }
  }

  @override
  Future<void> onResume() async {
    bool zoneChanged = false;
    try {
      zoneChanged = await _notifications.syncTimeZone();
    } on Object {
      zoneChanged = false;
    }
    // A new day or a new zone: past reminders drop out, new ones come in.
    await _apply(force: zoneChanged);
  }

  @override
  Future<bool> allowed() async {
    try {
      return await _notifications.enabled();
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    await markExplainerShown();
    try {
      final bool granted = await _notifications.requestPermission();
      if (granted) await _apply(force: true);
      return granted;
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> explainerShown() async =>
      await _prefs.getBool(explainerKey) ?? false;

  @override
  Future<void> markExplainerShown() => _prefs.setBool(explainerKey, true);

  /// Asks for permission when the phone doesn't allow notifications yet.
  Future<bool> _ensureAllowed() async {
    if (await allowed()) return true;
    return requestPermission();
  }

  Future<int> _waiting() async {
    try {
      return await _notifications.pendingCount();
    } on Object {
      return 0;
    }
  }

  @override
  Future<TestNotice> sendTestReminder(Duration delay) async {
    final bool ok = await _ensureAllowed();
    // Reserved id 1: the plan never cancels it (a re-plan used to wipe it).
    await _notifications.schedule(
      ScheduledNotice(
        id: 1,
        title: 'Test reminder',
        body: 'FurKeeper reminders work on this phone.',
        at: _now().add(delay),
        payload: 'test',
      ),
    );
    _log('Test reminder scheduled (allowed: $ok)');
    return TestNotice(allowed: ok, waiting: await _waiting());
  }

  @override
  Future<TestNotice> showTestNow() async {
    final bool ok = await _ensureAllowed();
    await _notifications.showNow(
      id: 2,
      title: 'Test notification',
      body: 'FurKeeper can show notifications on this phone.',
    );
    _log('Test notification shown (allowed: $ok)');
    return TestNotice(allowed: ok, waiting: await _waiting());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _userSub?.cancel();
    _petsSub?.cancel();
    _recordsSub?.cancel();
    _profileSub?.cancel();
    _taps.close();
  }
}
