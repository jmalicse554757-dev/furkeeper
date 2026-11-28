import 'dart:async';

import 'package:flutter/foundation.dart';

/// The wait before an email can be sent again (Forgot password, Verify
/// your email): counts down once a second and says whether the last send
/// was a resend.
class ResendCooldown extends ChangeNotifier {
  ResendCooldown({this.length = defaultLength});

  static const Duration defaultLength = Duration(seconds: 60);

  final Duration length;

  int _secondsLeft = 0;
  bool _sentAgain = false;
  Timer? _timer;

  /// Seconds until Resend works again; 0 when it does.
  int get secondsLeft => _secondsLeft;

  bool get active => _secondsLeft > 0;

  /// True after a resend (not the first send).
  bool get sentAgain => _sentAgain;

  /// "Resend in 59 s", "Sent again · Resend in 59 s", or '' when done.
  String get status => active
      ? '${_sentAgain ? 'Sent again · ' : ''}Resend in $_secondsLeft s'
      : '';

  /// Starts (or restarts) the wait. [again] marks a resend; a plain start
  /// (a first send, e.g. to another address) clears it (Freebuff F11).
  void start({bool again = false}) {
    _timer?.cancel();
    _sentAgain = again;
    _secondsLeft = length.inSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      _secondsLeft--;
      if (_secondsLeft <= 0) {
        _secondsLeft = 0;
        timer.cancel();
      }
      notifyListeners();
    });
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
