import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'package:furkeeper/app/config/google_web_client_check.dart';
import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/app/di/providers.dart';
import 'package:furkeeper/data/services/firestore_cache_cleaner.dart';
import 'package:furkeeper/data/services/google_sign_in_service.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';
import 'package:furkeeper/firebase_options_dev.dart';
import 'package:furkeeper/main.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Fail fast on a bad POLICY_VERSION_OVERRIDE (debug-only BR-05 test hook).
  if (currentPolicyVersion != kBasePolicyVersion) {
    debugPrint('Policy version override is on (debug build).');
  }

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // 15.7: a sign-out asked for the Firestore cache to be cleared; do it
  // now, before anything reads Firestore.
  await clearFirestoreCacheIfAsked(
    prefs: LocalPrefsService(),
    clearPersistence: clearFirestorePersistence,
  );

  // Not enforced until Phase 1.5. Never put the debug token in code or logs;
  // it stays on the device and is registered by hand in the Firebase console.
  await FirebaseAppCheck.instance.activate(
    providerAndroid: const AndroidDebugProvider(),
  );

  // Google sign-in: initialize once, with no serverClientId. Android reads
  // default_web_client_id from google-services.json; debug builds stop here
  // with a clear message if it's missing.
  await checkGoogleWebClientId();
  final GoogleSignInService googleSignIn = GoogleSignInPluginService(
    GoogleSignIn.instance,
  );
  await googleSignIn.initialize();

  // Plan B: debug dev builds show the unreviewed guide drafts with a banner.
  bootstrap(appProviders(googleSignIn: googleSignIn, draftGuides: true));
}
