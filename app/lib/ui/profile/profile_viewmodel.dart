import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/ui/profile/relogin_viewmodel.dart';
import 'package:furkeeper/ui/records/care_watcher.dart';
import 'package:furkeeper/ui/reminders/notification_feed.dart';
import 'package:furkeeper/utils/buddy_mood.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/resend_cooldown.dart';
import 'package:furkeeper/utils/result.dart';

/// New reminder and quiet-hours times ("HH:MM"); null = unchanged.
typedef ReminderTimes = ({
  String? remindAt,
  String? quietFrom,
  String? quietTo,
});

/// "08:00" → "8:00 AM", "22:30" → "10:30 PM". Bad input is returned as is.
String formatClockTime(String hhmm) {
  final List<String> parts = hhmm.split(':');
  if (parts.length != 2) return hhmm;
  final int? h = int.tryParse(parts[0]);
  final int? m = int.tryParse(parts[1]);
  if (h == null || m == null) return hhmm;
  final int hour12 = h % 12 == 0 ? 12 : h % 12;
  return '$hour12:${m.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
}

/// Profile (11). Everything the tab shows, plus its actions. Screen 11
/// builds only from this class (Codex C12).
class ProfileViewModel extends ChangeNotifier {
  ProfileViewModel({
    required this._auth,
    required this._users,
    required this._pets,
    required RecordRepository records,
    required this._reports,
    required this._photos,
    required this._account,
    required this._notices,
    this.feed,
    Duration resendCooldown = ResendCooldown.defaultLength,
    DateTime Function()? now,
  }) : _care = CareWatcher(records, now: now),
       _cooldown = ResendCooldown(length: resendCooldown) {
    resendVerification = Command0<void>(_resend)..addListener(notifyListeners);
    setReminderTimes = Command1<void, ReminderTimes>(_setReminderTimes)
      ..addListener(notifyListeners);
    signOut = Command0<void>(_signOut)..addListener(notifyListeners);
    signOutAllDevices = Command0<void>(_signOutAll)
      ..addListener(notifyListeners);
    _cooldown.addListener(notifyListeners);
    _care.addListener(notifyListeners);
    feed?.addListener(notifyListeners);
    _start();
  }

  final AuthRepository _auth;
  final UserRepository _users;
  final PetRepository _pets;
  final ReportRepository _reports;
  final ProfilePhotoService _photos;
  final AccountRepository _account;
  final AccountNotices _notices;
  final CareWatcher _care;
  final ResendCooldown _cooldown;

  /// Notifications feed for the bell dot (owned, disposed here), like Home.
  final NotificationFeed? feed;

  StreamSubscription<ProfileState>? _profileSub;
  StreamSubscription<PetsState>? _petsSub;
  StreamSubscription<ReportsState>? _reportsSub;
  UserProfile? _profile;
  List<Pet> _petList = const [];
  int _inReview = 0;
  File? _photo;
  File? _cover;
  bool _disposed = false;

  // ---------- Commands ----------

  /// "Resend link" on the not-verified card (BR-04), 60 s cooldown.
  late final Command0<void> resendVerification;

  /// Reminders row: the reminder time and quiet hours (BR-17, BR-18).
  late final Command1<void, ReminderTimes> setReminderTimes;

  /// "Log out" (after its confirm dialog). The session then shows Welcome.
  late final Command0<void> signOut;

  /// "Sign out of all devices" (after its confirm dialog). Needs online.
  late final Command0<void> signOutAllDevices;

  // ---------- What the screen shows ----------

  /// True until the profile has loaded (skeleton in the card).
  bool get loading => _profile == null;

  String get name => _profile?.name ?? '';

  String get email => _auth.currentUser?.email ?? _profile?.email ?? '';

  /// BR-04: false → the "Verify your email…" card with Resend link.
  bool get emailVerified => _auth.currentUser?.emailVerified ?? false;

  /// "Fur parent of 2 · Davao City", "Fur parent of 1", or "Welcome to
  /// FurKeeper" with no pets.
  String get subtitle {
    final int n = petCount;
    if (n == 0) return 'Welcome to FurKeeper';
    final String? city = _profile?.city;
    return city == null ? 'Fur parent of $n' : 'Fur parent of $n · $city';
  }

  /// The phone-only photos (null → default avatar / plain header).
  File? get photo => _photo;
  File? get cover => _cover;

  /// Goes up on every [reloadPhotos]: the screen keys its images with it,
  /// so a photo saved over the same file shows at once (B7).
  int get photosVersion => _photosVersion;
  int _photosVersion = 0;

  /// Stats: "86%" or "—" (same rule as Home and Pet details).
  String get upToDateLabel {
    final int? p = upToDatePercent(_care.allItems);
    return p == null ? '—' : '$p%';
  }

  /// Stats: records marked done (BR-14), all time, living pets.
  int get tasksDone => [
    for (final List<PetRecord> list in _care.byPet.values)
      ...list.where((PetRecord r) => r.isDone),
  ].length;

  /// Stats: `users/{uid}.petCount`.
  int get petCount => _profile?.petCount ?? 0;

  /// Reminders row value pill, like "8:00 AM".
  String get reminderTimeLabel =>
      formatClockTime(_profile?.settings.remindAt ?? '08:00');

  String get remindAt => _profile?.settings.remindAt ?? '08:00';
  String get quietFrom => _profile?.settings.quietFrom ?? '22:00';
  String get quietTo => _profile?.settings.quietTo ?? '07:00';

  /// Your Buddy row value: the Buddy's name or "None" (BR-27).
  String get buddyLabel {
    final String? buddy = _profile?.settings.buddy;
    return BuddyChoice.isHidden(buddy) ? 'None' : BuddyChoice.nameOf(buddy);
  }

  /// My reports row: amber pill "{n} in review" when n > 0.
  int get reportsInReview => _inReview;

  /// Bell dot, as on Home.
  bool get hasUnreadNotifications => (feed?.unreadCount ?? 0) > 0;

  /// Seconds until Resend link works again; 0 when it does.
  int get resendSecondsLeft => _cooldown.secondsLeft;

  /// "Resend in 59 s", "Sent again · Resend in 59 s", or ''.
  String get resendStatus => _cooldown.status;

  /// The last failed action's message (offline, timeout…), or null.
  String? get error => messageFor(
    signOutAllDevices.result ??
        signOut.result ??
        setReminderTimes.result ??
        resendVerification.result,
  );

  // ---------- Loading ----------

  void _start() {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null) return;
    _profileSub = _users.watchProfile(uid).listen((ProfileState state) {
      if (state is ProfilePresent) {
        _profile = state.profile;
        _notify();
      }
    });
    _petsSub = _pets.watchPets().listen((PetsState state) {
      if (state is PetsReady) {
        _petList = state.pets;
        _care.follow(_petList);
        _notify();
      }
    });
    _reportsSub = _reports.watchMine().listen((ReportsState state) {
      if (state is ReportsReady) {
        _inReview = state.reports
            .where((Report r) => r.status == ReportStatus.inReview)
            .length;
        _notify();
      }
    });
    unawaited(reloadPhotos());
    // BR-04: the email may have been verified in the browser meanwhile.
    unawaited(_auth.reloadUser().then((_) => _notify()));
  }

  /// Reads the photos again (call when coming back from Edit profile).
  Future<void> reloadPhotos() async {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null) return;
    try {
      _photo = await _photos.profilePhotoFor(uid, ProfilePhotoKind.profile);
      _cover = await _photos.profilePhotoFor(uid, ProfilePhotoKind.cover);
    } on Object {
      _photo = _cover = null;
    }
    _photosVersion++;
    _notify();
  }

  // ---------- Actions ----------

  Future<Result<void>> _resend() async {
    if (_cooldown.active) return const Result.ok(null);
    final Result<void> result = await _auth.resendVerificationEmail();
    if (result is Ok<void>) _cooldown.start(again: true);
    return result;
  }

  Future<Result<void>> _setReminderTimes(ReminderTimes times) {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null) return Future.value(const Result.ok(null));
    return _users.setReminderTimes(
      uid: uid,
      remindAt: times.remindAt,
      quietFrom: times.quietFrom,
      quietTo: times.quietTo,
    );
  }

  Future<Result<void>> _signOut() => _account.signOut();

  Future<Result<void>> _signOutAll() async {
    _notices.show(AccountNotice.signedOutEverywhere);
    final Result<void> result = await _account.signOut(allDevices: true);
    if (result is Error<void>) {
      _notices.withdraw(AccountNotice.signedOutEverywhere);
    }
    return result;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _profileSub?.cancel();
    _petsSub?.cancel();
    _reportsSub?.cancel();
    _care
      ..removeListener(notifyListeners)
      ..dispose();
    _cooldown
      ..removeListener(notifyListeners)
      ..dispose();
    feed
      ?..removeListener(notifyListeners)
      ..dispose();
    resendVerification.dispose();
    setReminderTimes.dispose();
    signOut.dispose();
    signOutAllDevices.dispose();
    super.dispose();
  }
}
