import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/export/data_export_repository.dart';
import 'package:furkeeper/data/repositories/user/user_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/ui/profile/relogin_viewmodel.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

/// Placeholder until Joshua sends the real privacy officer address
/// (M10_screens.md: "Contact our privacy officer" → mailto).
const String privacyOfficerEmail = 'privacy@furkeeper.example';

/// "Nov 16, 2026".
String formatAgreedDate(DateTime d) {
  const List<String> months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
  ];
  final DateTime l = d.toLocal();
  return '${months[l.month - 1]} ${l.day}, ${l.year}';
}

/// Privacy and your data (28): the required consent (no switch), the two
/// optional switches (BR-34) and Download my data (BR-35). Screen 28
/// builds only from this class (Codex C12).
class PrivacyDataViewModel extends ChangeNotifier {
  PrivacyDataViewModel({
    required this._auth,
    required this._users,
    required this._export,
  }) {
    setCrash = Command1<void, bool>(
      (bool v) => _setConsent(OptionalConsent.crash, v),
    )..addListener(notifyListeners);
    setTips = Command1<void, bool>(
      (bool v) => _setConsent(OptionalConsent.tips, v),
    )..addListener(notifyListeners);
    download = Command0<void>(_download)..addListener(notifyListeners);
    _start();
  }

  final AuthRepository _auth;
  final UserRepository _users;
  final DataExportRepository _export;

  StreamSubscription<ProfileState>? _sub;
  UserProfile? _profile;
  DateTime? _agreedAt;
  bool _disposed = false;

  // ---------- Commands ----------

  /// "Crash reports" switch (settings.crash + consent log, one batch).
  late final Command1<void, bool> setCrash;

  /// "Tips and news by email" switch (settings.tips + consent log).
  late final Command1<void, bool> setTips;

  /// "Prepare my file": BR-04 verified email → re-login within 5 min (on
  /// `needsRelogin(download.result)` open the sheet, then run it again) →
  /// once a day → share sheet.
  late final Command0<void> download;

  // ---------- What the screen shows ----------

  bool get loading => _profile == null;

  /// Switch values (default off).
  bool get crash => _profile?.settings.crash ?? false;
  bool get tips => _profile?.settings.tips ?? false;

  /// "Needed for the app to work. Agreed {date}." — the date part, or ''
  /// while unknown.
  String get agreedLabel =>
      _agreedAt == null ? '' : 'Agreed ${formatAgreedDate(_agreedAt!)}.';

  /// BR-04: Prepare my file needs a verified email first.
  bool get emailVerified => _auth.currentUser?.emailVerified ?? false;

  /// True after the file went to the share sheet.
  bool get downloaded => download.completed;

  /// The privacy officer mailto link.
  Uri get privacyOfficerMailto =>
      Uri(scheme: 'mailto', path: privacyOfficerEmail);

  /// The last failed action's message (offline, once a day, not
  /// verified…), or null.
  String? get error =>
      messageFor(download.result ?? setCrash.result ?? setTips.result);

  // ---------- Loading ----------

  void _start() {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null) return;
    _sub = _users.watchProfile(uid).listen((ProfileState state) {
      if (state is! ProfilePresent) return;
      final bool first = _profile == null;
      _profile = state.profile;
      if (first) unawaited(_loadAgreed(uid, state.profile.policyVersion));
      _notify();
    });
  }

  Future<void> _loadAgreed(String uid, String version) async {
    _agreedAt = await _users.consentAcceptedAt(
      uid: uid,
      version: version.isEmpty ? currentPolicyVersion : version,
    );
    _notify();
  }

  // ---------- Actions ----------

  Future<Result<void>> _setConsent(OptionalConsent consent, bool value) {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null) return Future.value(const Result.ok(null));
    return _users.setOptionalConsent(uid: uid, consent: consent, value: value);
  }

  Future<Result<void>> _download() => _export.downloadMyData();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    setCrash.dispose();
    setTips.dispose();
    download.dispose();
    super.dispose();
  }
}
