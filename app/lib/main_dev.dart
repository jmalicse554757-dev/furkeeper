import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';

import 'package:furkeeper/firebase_options_dev.dart';
import 'package:furkeeper/main.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Not enforced until Phase 1.5. Never put the debug token in code or logs;
  // it stays on the device and is registered by hand in the Firebase console.
  await FirebaseAppCheck.instance.activate(
    providerAndroid: const AndroidDebugProvider(),
  );

  bootstrap();
}
