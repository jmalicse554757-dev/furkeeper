import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

/// Crash reports to Firebase Crashlytics (F2, Master Plan 15.9). No logic
/// here: [CrashReportingRepository] decides when sending is on (the user's
/// `settings.crash` consent). Never sets a user id, name or email.
abstract interface class CrashReportingService {
  /// Turns sending on or off. Off also deletes reports kept on the phone,
  /// so nothing recorded while off is ever sent later.
  Future<void> setEnabled(bool enabled);

  Future<void> recordFlutterError(FlutterErrorDetails details);

  Future<void> recordError(Object error, StackTrace stack);

  /// A caught error the app recovered from (Crashlytics "non-fatal"): it
  /// shows up separately from crashes and never ends the app.
  Future<void> recordNonFatalError(Object error, StackTrace stack);
}

class FirebaseCrashReportingService implements CrashReportingService {
  FirebaseCrashReportingService(this._crashlytics);

  final FirebaseCrashlytics _crashlytics;

  @override
  Future<void> setEnabled(bool enabled) async {
    await _crashlytics.setCrashlyticsCollectionEnabled(enabled);
    if (!enabled) await _crashlytics.deleteUnsentReports();
  }

  @override
  Future<void> recordFlutterError(FlutterErrorDetails details) =>
      _crashlytics.recordFlutterFatalError(details);

  @override
  Future<void> recordError(Object error, StackTrace stack) =>
      _crashlytics.recordError(error, stack, fatal: true);

  @override
  Future<void> recordNonFatalError(Object error, StackTrace stack) =>
      _crashlytics.recordError(error, stack, fatal: false);
}
