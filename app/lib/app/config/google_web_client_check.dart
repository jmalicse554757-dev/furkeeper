import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Channel answered by MainActivity.kt.
const MethodChannel appConfigChannel = MethodChannel('furkeeper/app_config');

/// What to tell the developer when the Google Web client ID is missing.
const String missingWebClientIdMessage =
    'Google sign-in setup: the Android string resource default_web_client_id '
    'is missing. It is generated from the OAuth client with client_type 3 in '
    'android/app/src/<flavor>/google-services.json. In the Firebase console, '
    'make sure Google sign-in is on, download a new google-services.json for '
    'this flavor, then rebuild.';

/// Checks at startup that google_sign_in can find the Web client ID
/// (we leave serverClientId null; Decisions Log 2026-11-13).
///
/// Debug builds stop with [missingWebClientIdMessage]. Release builds go on;
/// Google sign-in will then fail with a googleFailed error.
Future<void> checkGoogleWebClientId({
  MethodChannel channel = appConfigChannel,
  bool failHard = kDebugMode,
}) async {
  bool found;
  try {
    found = await channel.invokeMethod<bool>('hasDefaultWebClientId') ?? false;
  } on MissingPluginException {
    found = false;
  } on PlatformException {
    found = false;
  }
  if (found) return;

  if (failHard) throw StateError(missingWebClientIdMessage);
  debugPrint('Google sign-in setup problem: default_web_client_id missing.');
}
