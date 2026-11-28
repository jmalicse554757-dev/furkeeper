import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';

/// Master Plan 15.7: the Firestore offline cache is cleared after a
/// sign-out. Firestore can only clear it when it isn't running, so
/// sign-out sets [clearFirestoreCacheKey] and the cache is cleared at the
/// first safe moment, whichever comes first:
/// - the next app start, before any read ([clearFirestoreCacheIfAsked]);
/// - right before the next sign-in ([clearFirestoreCacheBeforeSignIn]):
///   Log in / Sign up have no open streams, so terminate + clear is safe.
/// The flag is removed only after a successful clear.
Future<void> clearFirestoreCacheIfAsked({
  required LocalPrefsService prefs,
  required Future<void> Function() clearPersistence,
}) => _clearIfAsked(prefs, clearPersistence, 'start');

/// See [clearFirestoreCacheIfAsked]. [terminateAndClear] stops Firestore
/// first (the app already used it in this run); the next Firestore call
/// starts it again.
Future<void> clearFirestoreCacheBeforeSignIn({
  required LocalPrefsService prefs,
  required Future<void> Function() terminateAndClear,
}) => _clearIfAsked(prefs, terminateAndClear, 'sign-in');

Future<void> _clearIfAsked(
  LocalPrefsService prefs,
  Future<void> Function() clear,
  String when,
) async {
  try {
    if (await prefs.getBool(clearFirestoreCacheKey) != true) return;
    await clear();
    await prefs.remove(clearFirestoreCacheKey);
  } on Object catch (error) {
    // Kept for the next chance. Code only (15.7).
    debugPrint('Firestore cache not cleared at $when (${error.runtimeType})');
  }
}

/// At app start: Firestore hasn't run yet.
Future<void> clearFirestorePersistence() =>
    FirebaseFirestore.instance.clearPersistence();

/// Before a sign-in: Firestore ran in this app run (no open streams now).
Future<void> terminateAndClearFirestore() async {
  await FirebaseFirestore.instance.terminate();
  await FirebaseFirestore.instance.clearPersistence();
}
