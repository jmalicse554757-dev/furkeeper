import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';

/// One change saved on this phone that the server hasn't confirmed yet
/// (BR-38), or one the server refused later (a sync error).
class PendingWrite {
  const PendingWrite({required this.id, required this.label, this.failedCode});

  final int id;

  /// What the owner sees, like "Mingming · Anti-rabies record". Shown on
  /// this phone only; never logged.
  final String label;

  /// Set when the server refused the change (e.g. `permission-denied`).
  final String? failedCode;

  bool get failed => failedCode != null;

  /// Short words for a refused change.
  String get reason => switch (failedCode) {
    'permission-denied' =>
      "The server didn't accept it (the pet limit, or it changed on another "
          'phone). It was undone.',
    null => '',
    _ => "It couldn't be saved. Please try again.",
  };
}

/// M11 (BR-38): the changes waiting to sync, and the ones that failed after
/// they were saved on this phone. Fed by offlineFirstWrite; nothing here is
/// stored or sent anywhere.
class PendingWrites extends ChangeNotifier {
  /// With [users] (the signed-in user), the list is cleared on sign-out
  /// and on every account switch: labels have pet names, and the next
  /// person on this phone must never see them (RA 10173).
  PendingWrites({Stream<AppUser?>? users}) {
    _userSub = users?.listen((AppUser? user) {
      if (_uidKnown && user?.uid != _uid) clear();
      _uid = user?.uid;
      _uidKnown = true;
    });
  }

  StreamSubscription<AppUser?>? _userSub;
  String? _uid;
  bool _uidKnown = false;

  final List<PendingWrite> _items = [];
  int _next = 1;

  List<PendingWrite> get waiting => [
    for (final PendingWrite w in _items)
      if (!w.failed) w,
  ];

  List<PendingWrite> get failed => [
    for (final PendingWrite w in _items)
      if (w.failed) w,
  ];

  int get waitingCount => waiting.length;

  /// A change was saved on this phone and waits for the server.
  int add(String label) {
    final int id = _next++;
    _items.add(PendingWrite(id: id, label: label));
    notifyListeners();
    return id;
  }

  /// The server confirmed it.
  void done(int id) {
    final int before = _items.length;
    _items.removeWhere((w) => w.id == id);
    if (_items.length != before) notifyListeners();
  }

  /// The server refused it after it was saved on this phone.
  void fail(int id, String code) {
    final int i = _items.indexWhere((w) => w.id == id);
    if (i == -1) return;
    _items[i] = PendingWrite(id: id, label: _items[i].label, failedCode: code);
    notifyListeners();
  }

  /// The owner closed a sync error.
  void dismiss(int id) => done(id);

  /// Sign-out or another account: nothing from the last one stays.
  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _userSub?.cancel();
    super.dispose();
  }
}
