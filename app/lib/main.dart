import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:furkeeper/app/router/app_router.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository.dart';
import 'package:furkeeper/data/services/firestore_cache_cleaner.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/offline/offline_banner.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/ui/records/record_details_screen.dart';

/// Shared Firebase start for every flavor entry (F10, Master Plan 15.7):
/// Firebase first, then the Firestore cache a sign-out asked to clear,
/// before anything reads Firestore. Every entry (main_dev.dart, a later
/// prod entry) calls this instead of Firebase.initializeApp.
Future<void> startFirebase({
  required Future<void> Function() initializeApp,
  LocalPrefsService? prefs,
  Future<void> Function() clearPersistence = clearFirestorePersistence,
}) async {
  await initializeApp();
  await clearFirestoreCacheIfAsked(
    prefs: prefs ?? LocalPrefsService(),
    clearPersistence: clearPersistence,
  );
}

/// Shared startup. Each flavor has its own entry file, such as main_dev.dart,
/// that does its setup and then calls this with its providers.
void bootstrap(List<SingleChildWidget> providers) {
  runApp(MultiProvider(providers: providers, child: const FurKeeperApp()));
}

class FurKeeperApp extends StatefulWidget {
  const FurKeeperApp({super.key});

  @override
  State<FurKeeperApp> createState() => _FurKeeperAppState();
}

class _FurKeeperAppState extends State<FurKeeperApp>
    with WidgetsBindingObserver {
  // Created once, not on every build: it listens to the session and draft.
  late final GoRouter _router = createAppRouter(
    session: context.read<SessionViewModel>(),
    signUpDraft: context.read<SignUpDraft>(),
    logRoutes: kDebugMode,
  );

  String? _loggedPath;

  /// The root messenger: messages that outlive a page (a pet delete that
  /// failed after its undo window).
  final GlobalKey<ScaffoldMessengerState> _messenger =
      GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<PetDeleteFailure>? _deleteFailures;
  late final AccountNotices _notices = context.read<AccountNotices>();
  late final SessionViewModel _session = context.read<SessionViewModel>();
  StreamSubscription<ReminderTap>? _reminderTaps;
  late final ReminderRepository _reminders = context.read<ReminderRepository>();

  @override
  void initState() {
    super.initState();
    // go_router's own diagnostics go to DevTools; this puts the path in the
    // `flutter run` console too. Paths hold no user data (debug only).
    if (kDebugMode) _router.routerDelegate.addListener(_logRoute);
    _deleteFailures = context.read<PetDeleteQueue>().failures.listen(
      (PetDeleteFailure failure) => _messenger.currentState?.showSnackBar(
        SnackBar(content: Text(failure.message)),
      ),
    );
    // A reminder tap opens its record, or (D8) the pet's birthday
    // celebration (ids only in the payload).
    _reminderTaps = _reminders.taps.listen(
      (ReminderTap tap) => tap.birthday
          ? _router.pushNamed(
              AppRouteNames.petBirthday,
              pathParameters: {AppRouteParams.petId: tap.petId},
            )
          : _router.pushNamed(
              AppRouteNames.recordDetails,
              pathParameters: {
                AppRouteParams.petId: tap.petId,
                AppRouteParams.recordId: tap.recordId,
              },
              // P1d: the Buddy may read the reminder out (in front only).
              extra: const RecordDetailsArgs(fromReminder: true),
            ),
    );
    // M10: one-time account messages (Welcome back, signed out on a 4th
    // device, deletion scheduled…), each when the session allows it.
    _notices.addListener(_showNotice);
    _session.addListener(_showNotice);
    WidgetsBinding.instance.addObserver(this);
  }

  void _showNotice() {
    if (noticeToShow(_notices, _session.status) == null) return;
    // After this frame: the new page (e.g. Welcome) has its Scaffold.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || noticeToShow(_notices, _session.status) == null) return;
      final AccountNotice? notice = _notices.take();
      if (notice == null) return;
      _messenger.currentState?.showSnackBar(
        SnackBar(
          content: Text(notice.message),
          duration: const Duration(seconds: 6),
        ),
      );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A new day or a new time zone: plan the reminders again.
    if (state == AppLifecycleState.resumed) unawaited(_reminders.onResume());
  }

  void _logRoute() {
    // The top page, including pushed ones (uri keeps the base page).
    final RouteMatchList routes = _router.routerDelegate.currentConfiguration;
    if (routes.isEmpty) return;
    final String path = routes.last.matchedLocation;
    if (path == _loggedPath) return;
    _loggedPath = path;
    debugPrint('Route: $path');
  }

  @override
  void dispose() {
    if (kDebugMode) _router.routerDelegate.removeListener(_logRoute);
    _deleteFailures?.cancel();
    _notices.removeListener(_showNotice);
    _session.removeListener(_showNotice);
    _reminderTaps?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'FurKeeper',
      theme: AppTheme.light,
      routerConfig: _router,
      scaffoldMessengerKey: _messenger,
      // M8: the Buddy choice ("None" hides Mochi, BR-27) for every screen.
      builder: (context, child) => buddyScopeFor(
        context.read<SessionViewModel>(),
        // M11: offline / waiting to sync / sync errors above every screen.
        OfflineFrame(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}
