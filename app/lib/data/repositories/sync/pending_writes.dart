import 'package:flutter/foundation.dart';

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

  /// Sign-out: nothing from the last account stays on screen.
  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }
}
