import 'package:flutter/foundation.dart';

/// What the user typed on Sign up, kept until Consent's Create account.
///
/// Memory only: never in route params, prefs or logs (Master Plan 15.7).
/// Dart can't wipe a String, so [clear] drops the references; the screens
/// call it after sign-up succeeds and when the user leaves the flow.
class SignUpDraft extends ChangeNotifier {
  String? _name;
  String? _email;
  String? _password;
  bool _finishing = false;

  /// The guards allow /consent for signed-out users only while this is true.
  bool get hasDraft => _email != null && _password != null;

  /// True while Consent's Create account runs. The guards then keep a user
  /// who just became ready on /consent, so Consent can go to Add pet
  /// without Home flashing first. Always reset (success, error, leaving).
  bool get finishing => _finishing;

  set finishing(bool value) {
    if (value == _finishing) return;
    _finishing = value;
    notifyListeners();
  }

  String? get name => _name;
  String? get email => _email;
  String? get password => _password;

  void set({
    required String name,
    required String email,
    required String password,
  }) {
    _name = name;
    _email = email;
    _password = password;
    notifyListeners();
  }

  /// Drops the typed values and ends [finishing].
  void clear() {
    if (_name == null && _email == null && _password == null && !_finishing) {
      return;
    }
    _name = null;
    _email = null;
    _password = null;
    _finishing = false;
    notifyListeners();
  }

  @override
  String toString() => 'SignUpDraft(hasDraft: $hasDraft)';
}
