import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';
import 'package:furkeeper/data/services/notification_firestore_service.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/utils/streams.dart';

/// One "Update" in the Notifications list (report status, later push).
class AppUpdate {
  const AppUpdate({
    required this.id,
    required this.title,
    required this.body,
    required this.read,
    required this.createdAt,
    this.link,
  });

  final String id;
  final String title;
  final String body;
  final bool read;
  final DateTime createdAt;

  /// An in-app path to open (e.g. "/my-reports"), or null.
  final String? link;

  static AppUpdate? fromMap(String id, Map<String, Object?> data) {
    final Object? title = data['title'];
    final Object? body = data['body'];
    final Object? created = data['createdAt'];
    if (title is! String || body is! String || created is! DateTime) {
      return null;
    }
    final Object? link = data['link'];
    return AppUpdate(
      id: id,
      title: title,
      body: body,
      read: data['read'] == true,
      createdAt: created,
      link: link is String && link.startsWith('/') ? link : null,
    );
  }
}

/// Notifications list data (M5): Firestore "Updates" and, on this phone,
/// which reminder entries were read.
abstract class NotificationRepository {
  /// The signed-in user's updates, newest first (none signed out or on a
  /// read error: the list still shows reminders).
  Stream<List<AppUpdate>> watchUpdates();

  Future<void> markUpdateRead(String id);

  /// Reminder entry keys read on this phone.
  Future<Set<String>> readReminderKeys();

  /// The read keys now, then after every change (Home's bell dot follows
  /// what the Notifications screen marks read).
  Stream<Set<String>> watchReadReminderKeys();

  Future<void> markRemindersRead(Iterable<String> keys);
}

class NotificationRepositoryFirestore implements NotificationRepository {
  NotificationRepositoryFirestore({
    required this._service,
    required this._auth,
    required this._prefs,
    void Function(String message)? log,
  }) : _log = log ?? _debugLog;

  static void _debugLog(String message) => debugPrint(message);

  static const String readKey = 'notifications.readReminders';

  /// The most read keys kept (older ones drop off; the list shows 30 days).
  static const int maxReadKeys = 400;

  final NotificationFirestoreService _service;
  final AuthRepository _auth;
  final LocalPrefsService _prefs;
  final void Function(String message) _log;
  final StreamController<void> _readChanges = StreamController.broadcast();

  @override
  Stream<Set<String>> watchReadReminderKeys() => currentThenChanges(
    readReminderKeys,
    _readChanges.stream.asyncMap((_) => readReminderKeys()),
  );

  @override
  Stream<List<AppUpdate>> watchUpdates() {
    late final StreamController<List<AppUpdate>> controller;
    StreamSubscription<AppUser?>? userSub;
    StreamSubscription<List<PetDoc>>? docsSub;
    String? uid;
    bool started = false;

    void follow(String? next) {
      if (started && next == uid) return;
      started = true;
      uid = next;
      docsSub?.cancel();
      docsSub = null;
      if (next == null) {
        controller.add(const []);
        return;
      }
      docsSub = _service
          .watch(next)
          .listen(
            (List<PetDoc> docs) {
              if (uid != next) return;
              controller.add([
                for (final PetDoc d in docs) ?AppUpdate.fromMap(d.id, d.data),
              ]);
            },
            onError: (Object error, StackTrace stack) {
              _log('Updates read failed (${error.runtimeType})');
              if (uid == next) controller.add(const []);
            },
          );
    }

    controller = StreamController<List<AppUpdate>>(
      onListen: () {
        userSub = _auth.watchUser().listen(
          (AppUser? user) => follow(user?.uid),
          onError: (Object _) => follow(null),
        );
      },
      onCancel: () async {
        await docsSub?.cancel();
        await userSub?.cancel();
      },
    );
    return controller.stream;
  }

  @override
  Future<void> markUpdateRead(String id) async {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null) return;
    try {
      await _service.setRead(uid: uid, id: id, read: true);
    } on Object catch (error) {
      _log('Mark read failed (${error.runtimeType})');
    }
  }

  @override
  Future<Set<String>> readReminderKeys() async {
    try {
      return {...?await _prefs.getStringList(readKey)};
    } on Object {
      return {};
    }
  }

  @override
  Future<void> markRemindersRead(Iterable<String> keys) async {
    try {
      final List<String> all = [
        ...?await _prefs.getStringList(readKey),
        for (final String k in keys) k,
      ];
      final List<String> unique = all.toSet().toList();
      await _prefs.setStringList(
        readKey,
        unique.length > maxReadKeys
            ? unique.sublist(unique.length - maxReadKeys)
            : unique,
      );
      _readChanges.add(null);
    } on Object {
      _log('Saving read reminders failed');
    }
  }
}

/// In-memory notifications for tests. Not wired into the app.
class NotificationRepositoryFake implements NotificationRepository {
  NotificationRepositoryFake({List<AppUpdate> updates = const []})
    : _updates = List.of(updates);

  final List<AppUpdate> _updates;
  final Set<String> readKeys = {};
  final StreamController<void> _changes = StreamController.broadcast();

  List<AppUpdate> get updates => List.unmodifiable(_updates);

  @override
  Stream<List<AppUpdate>> watchUpdates() =>
      currentThenChanges(() => updates, _changes.stream.map((_) => updates));

  @override
  Future<void> markUpdateRead(String id) async {
    final int i = _updates.indexWhere((u) => u.id == id);
    if (i == -1) return;
    final AppUpdate u = _updates[i];
    _updates[i] = AppUpdate(
      id: u.id,
      title: u.title,
      body: u.body,
      read: true,
      createdAt: u.createdAt,
      link: u.link,
    );
    _changes.add(null);
  }

  @override
  Future<Set<String>> readReminderKeys() async => {...readKeys};

  @override
  Stream<Set<String>> watchReadReminderKeys() => currentThenChanges(
    () => {...readKeys},
    _changes.stream.map((_) => {...readKeys}),
  );

  @override
  Future<void> markRemindersRead(Iterable<String> keys) async {
    readKeys.addAll(keys);
    _changes.add(null);
  }
}
