import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

enum SplashDestination { welcome, logIn, consent, home }

/// Decides where the app goes after Splash (M1).
///
/// Waits for both the minimum display and a known session, then picks the
/// screen. Never touches the network itself; the session's reads decide
/// how long "known" takes.
class SplashViewModel extends ChangeNotifier {
  SplashViewModel({
    required this._session,
    this.minDisplay = defaultMinDisplay,
  }) {
    start = Command0<SplashDestination>(_start);
  }

  /// Long enough to see the logo and Mochi.
  static const Duration defaultMinDisplay = Duration(seconds: 2);

  final SessionState _session;
  final Duration minDisplay;
  VoidCallback? _pendingListener;

  late final Command0<SplashDestination> start;

  /// Welcome until [start] says otherwise.
  SplashDestination get destination => switch (start.result) {
    Ok(:final value) => value,
    _ => SplashDestination.welcome,
  };

  static SplashDestination destinationFor(SessionState session) =>
      switch (session.status) {
        SessionStatus.ready => SplashDestination.home,
        SessionStatus.needsConsent => SplashDestination.consent,
        SessionStatus.signedOut =>
          session.onboardingSeen
              ? SplashDestination.logIn
              : SplashDestination.welcome,
        // Not reached: _start waits until the session is known.
        SessionStatus.loading => SplashDestination.welcome,
      };

  Future<Result<SplashDestination>> _start() async {
    await (Future<void>.delayed(minDisplay), _sessionKnown()).wait;
    return Result.ok(destinationFor(_session));
  }

  Future<void> _sessionKnown() {
    if (_session.status != SessionStatus.loading) return Future.value();
    final Completer<void> known = Completer<void>();
    void listener() {
      if (_session.status == SessionStatus.loading) return;
      _session.removeListener(listener);
      _pendingListener = null;
      known.complete();
    }

    _pendingListener = listener;
    _session.addListener(listener);
    return known.future;
  }

  @override
  void dispose() {
    final VoidCallback? listener = _pendingListener;
    if (listener != null) _session.removeListener(listener);
    start.dispose();
    super.dispose();
  }
}
