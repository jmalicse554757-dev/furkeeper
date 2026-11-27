import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';

/// A session whose status the test sets by hand.
class FakeSession extends ChangeNotifier implements SessionState {
  FakeSession({
    this._status = SessionStatus.ready,
    this._onboardingSeen = true,
    this.hasProfile = false,
    this.petCount,
    this.profileName,
    this.settings,
  });

  @override
  UserSettings? settings;

  @override
  bool hasProfile;

  @override
  int? petCount;

  @override
  String? profileName;

  SessionStatus _status;
  bool _onboardingSeen;

  /// For tests that check a ViewModel stopped listening.
  bool get isListenedTo => hasListeners;

  @override
  SessionStatus get status => _status;

  set status(SessionStatus value) {
    _status = value;
    notifyListeners();
  }

  @override
  bool get onboardingSeen => _onboardingSeen;

  set onboardingSeen(bool value) {
    _onboardingSeen = value;
    notifyListeners();
  }
}
