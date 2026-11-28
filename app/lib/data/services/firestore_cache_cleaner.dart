import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';

/// Master Plan 15.7: the Firestore offline cache is cleared after a
/// sign-out. Firestore can only clear it before it's used (or after
/// terminate, which is unsafe while streams are open), so sign-out sets
/// [clearFirestoreCacheKey] and the next app start clears it here, before
/// any read. Call from the entry file after Firebase.initializeApp and
/// before runApp.
Future<void> clearFirestoreCacheIfAsked({
  required LocalPrefsService prefs,
  required Future<void> Function() clearPersistence,
}) async {
  try {
    if (await prefs.getBool(clearFirestoreCacheKey) != true) return;
    await clearPersistence();
    await prefs.remove(clearFirestoreCacheKey);
  } on Object catch (error) {
    // Kept for the next start. Code only (15.7).
    debugPrint('Firestore cache not cleared (${error.runtimeType})');
  }
}

/// The real call.
Future<void> clearFirestorePersistence() =>
    FirebaseFirestore.instance.clearPersistence();
