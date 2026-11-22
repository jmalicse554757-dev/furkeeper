import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/reminder/reminder_repository.dart';
import 'package:furkeeper/ui/reminders/notification_feed.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

/// The filter chips (prototype v2 page 24).
enum FeedFilter {
  all('All'),
  reminders('Reminders'),
  updates('Updates');

  const FeedFilter(this.label);

  final String label;
}

/// Notifications (screen 22): the feed, filters, Mark all read, and the
/// "Reminders are off" card while the phone doesn't allow them.
class NotificationsViewModel extends ChangeNotifier {
  NotificationsViewModel({required this.feed, required this._reminders}) {
    feed.addListener(notifyListeners);
    markAllRead = Command0<void>(_markAllRead);
    turnOn = Command0<bool>(_turnOn);
    unawaited(_checkAllowed());
  }

  /// Owned by this ViewModel (disposed with it).
  final NotificationFeed feed;
  final ReminderRepository _reminders;

  late final Command0<void> markAllRead;
  late final Command0<bool> turnOn;

  FeedFilter _filter = FeedFilter.all;
  bool? _allowed;
  bool _disposed = false;

  FeedFilter get filter => _filter;

  void setFilter(FeedFilter value) {
    _filter = value;
    notifyListeners();
  }

  bool get loading => feed.loading;

  /// Null until known; false shows the "Reminders are off" card.
  bool? get remindersAllowed => _allowed;

  Future<void> _checkAllowed() async {
    final bool allowed = await _reminders.allowed();
    if (_disposed) return;
    _allowed = allowed;
    notifyListeners();
  }

  /// Re-check after the user comes back from system settings.
  Future<void> refreshAllowed() => _checkAllowed();

  List<FeedEntry> get _filtered => [
    for (final FeedEntry e in feed.entries)
      if (_filter == FeedFilter.all ||
          (_filter == FeedFilter.reminders && e.kind == FeedKind.reminder) ||
          (_filter == FeedFilter.updates && e.kind == FeedKind.update))
        e,
  ];

  bool _isToday(FeedEntry e) {
    final DateTime now = feed.now;
    return e.at.year == now.year &&
        e.at.month == now.month &&
        e.at.day == now.day;
  }

  List<FeedEntry> get today => [
    for (final FeedEntry e in _filtered)
      if (_isToday(e)) e,
  ];

  List<FeedEntry> get earlier => [
    for (final FeedEntry e in _filtered)
      if (!_isToday(e)) e,
  ];

  bool get isEmpty => _filtered.isEmpty;

  bool get hasUnread => feed.unreadCount > 0;

  /// "3 care reminders need you" / "Nothing needs you right now".
  String get mochiLine {
    final int n = feed.needYouCount;
    if (n == 0) return 'Nothing needs you right now';
    return n == 1 ? '1 care reminder needs you' : '$n care reminders need you';
  }

  int get needYouCount => feed.needYouCount;

  /// Marks [entry] read; the screen then opens what it points to.
  Future<void> open(FeedEntry entry) => feed.markRead(entry);

  Future<Result<void>> _markAllRead() async {
    await feed.markAllRead();
    return const Result.ok(null);
  }

  Future<Result<bool>> _turnOn() async {
    final bool granted = await _reminders.requestPermission();
    _allowed = granted;
    notifyListeners();
    return Result.ok(granted);
  }

  @override
  void dispose() {
    _disposed = true;
    feed
      ..removeListener(notifyListeners)
      ..dispose();
    markAllRead.dispose();
    turnOn.dispose();
    super.dispose();
  }
}
