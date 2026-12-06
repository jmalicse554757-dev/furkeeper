import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_tips_repository.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/utils/buddy_mood.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

/// Choose your Buddy (screen 20, BR-27): Mochi or None in Phase 1, and the
/// "Tips for new users" switch (BR-28, kept on this phone).
class ChooseBuddyViewModel extends ChangeNotifier {
  ChooseBuddyViewModel({
    required this._users,
    required this._auth,
    required this._session,
    required this._tips,
    this._voice,
  }) {
    _session.addListener(notifyListeners);
    choose = Command1<void, String>(_choose)..addListener(notifyListeners);
    unawaited(_loadTips());
    unawaited(_loadVoice());
  }

  // ---------- P1d: Buddy speaks my reminders (this phone, off by default) ----------

  final BuddyVoiceRepository? _voice;
  bool _voiceOn = false;

  /// The switch shows only with a Buddy chosen (no voice for "None").
  bool get showVoiceSwitch => _voice != null && !BuddyChoice.isHidden(selected);
  bool get voiceOn => _voiceOn;

  Future<void> _loadVoice() async {
    final BuddyVoiceRepository? voice = _voice;
    if (voice == null) return;
    _voiceOn = await voice.voiceOn();
    if (!_disposed) notifyListeners();
  }

  Future<void> setVoiceOn(bool on) async {
    _voiceOn = on;
    notifyListeners();
    await _voice?.setVoiceOn(on);
  }

  final UserRepository _users;
  final AuthRepository _auth;
  final SessionState _session;
  final BuddyTipsRepository _tips;

  /// The Buddies drawn in Phase 1's art; the others say "Coming soon".
  static const List<String> comingSoon = ['Kiki', 'Bun', 'Pip', 'Shelly'];

  /// "mochi" or "none" (missing = Mochi). Shows the tapped one at once.
  String get selected =>
      _pending ?? _session.settings?.buddy ?? BuddyChoice.mochi;
  String? _pending;

  bool _tipsOn = true;
  bool get tipsOn => _tipsOn;

  late final Command1<void, String> choose;

  /// The last error's words, or null.
  String? get errorText {
    final Result<void>? r = choose.result;
    if (r is Error<void>) {
      final Object e = r.error;
      return (e is AuthException ? e.error.message : null) ??
          'Something went wrong. Please try again.';
    }
    return null;
  }

  Future<Result<void>> _choose(String buddy) async {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const Result.error(AuthException(AuthError.unknown));
    }
    _pending = buddy;
    notifyListeners();
    final Result<void> r = await _users.setBuddy(uid: uid, buddy: buddy);
    _pending = null;
    return r;
  }

  Future<void> _loadTips() async {
    _tipsOn = await _tips.tipsOn();
    if (!_disposed) notifyListeners();
  }

  Future<void> setTipsOn(bool on) async {
    _tipsOn = on;
    notifyListeners();
    await _tips.setTipsOn(on);
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _session.removeListener(notifyListeners);
    choose
      ..removeListener(notifyListeners)
      ..dispose();
    super.dispose();
  }
}
