import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/sync/connection_status.dart';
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
    this._connection,
    this.offlineAfter = defaultOfflineAfter,
  }) {
    start = Command0<SplashDestination>(_start);
    _connection?.addListener(_onConnection);
  }

  /// M11: how long Splash waits for the session before showing No internet
  /// (29) when the phone is offline.
  static const Duration defaultOfflineAfter = Duration(seconds: 8);

  final ConnectionStatus? _connection;
  final Duration offlineAfter;
  Timer? _offlineTimer;
  bool _waitedLong = false;

  /// True: show No internet (29) instead of the logo (offline, and the
  /// session still unknown after [offlineAfter], e.g. first launch with no
  /// cache). Back online → false, and Splash keeps waiting.
  bool get showOffline =>
      _waitedLong &&
      _session.status == SessionStatus.loading &&
      !(_connection?.online ?? true);

  void _onConnection() => notifyListeners();

  /// Try again on No internet.
  Future<void> retry() async {
    await _connection?.recheck();
    notifyListeners();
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
    _offlineTimer = Timer(offlineAfter, () {
      _waitedLong = true;
      notifyListeners();
    });
    await (Future<void>.delayed(minDisplay), _sessionKnown()).wait;
    _offlineTimer?.cancel();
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
    _offlineTimer?.cancel();
    _connection?.removeListener(_onConnection);
    start.dispose();
    super.dispose();
  }
}
