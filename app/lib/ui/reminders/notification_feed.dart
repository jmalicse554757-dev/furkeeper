import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/ui/records/care_watcher.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/date_text.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

/// Which filter chip an entry belongs to (prototype v2 page 24).
enum FeedKind { reminder, update }

/// One row of the Notifications list.
class FeedEntry {
  const FeedEntry({
    required this.key,
    required this.kind,
    required this.title,
    required this.body,
    required this.at,
    required this.read,
    this.overdue = false,
    this.recordType,
    this.petId,
    this.recordId,
    this.updateId,
    this.link,
  });

  /// Reminders: the plan key or "done|recordId" (read state on the
  /// phone). Updates: "update|id".
  final String key;
  final FeedKind kind;
  final String title;
  final String body;
  final DateTime at;
  final bool read;
  final bool overdue;
  final RecordType? recordType;

  /// What a tap opens (reminders: Record details).
  final String? petId;
  final String? recordId;
  final String? updateId;
  final String? link;
}

/// The Notifications list as a pure function: reminders that went out in
/// the last 30 days, "X done" in the last 30 days, and Updates; newest
/// first.
List<FeedEntry> buildFeed({
  required Iterable<Pet> pets,
  required Map<String, List<PetRecord>> byPet,
  required ReminderTimes times,
  required DateTime now,
  required List<AppUpdate> updates,
  required Set<String> readKeys,
}) {
  final List<Pet> living = [
    for (final Pet p in pets)
      if (!p.passedAway) p,
  ];
  final Map<String, PetRecord> recordsById = {
    for (final List<PetRecord> list in byPet.values)
      for (final PetRecord r in list) r.id: r,
  };
  final List<FeedEntry> out = [
    for (final PlannedReminder p in ReminderPlanner.history(
      living,
      byPet,
      times,
      now,
    ))
      FeedEntry(
        key: p.key,
        kind: FeedKind.reminder,
        title: p.title,
        body: p.body,
        at: p.at,
        read: readKeys.contains(p.key),
        overdue: p.kind == ReminderKind.overdue,
        recordType: recordsById[p.recordId]?.type,
        petId: p.petId,
        recordId: p.recordId,
      ),
  ];

  final DateTime since = now.subtract(const Duration(days: 30));
  for (final Pet pet in living) {
    final List<PetRecord> records = byPet[pet.id] ?? const [];
    for (final PetRecord r in records) {
      final DateTime? done = r.doneAt;
      if (done == null || done.isBefore(since) || done.isAfter(now)) continue;
      final PetRecord? next = records
          .where(
            (n) => !n.isDone && careKey(n) == careKey(r) && n.nextDue != null,
          )
          .firstOrNull;
      final String key = 'done|${r.id}';
      out.add(
        FeedEntry(
          key: key,
          kind: FeedKind.reminder,
          title: '${r.title} done',
          body: next == null
              ? "${pet.name}'s record was saved."
              : "${pet.name}'s record was saved. Next one is due "
                    '${monthYear(next.nextDue!)}.',
          at: done,
          read: readKeys.contains(key),
          recordType: r.type,
          petId: pet.id,
          recordId: next?.id ?? r.id,
        ),
      );
    }
  }

  for (final AppUpdate u in updates) {
    out.add(
      FeedEntry(
        key: 'update|${u.id}',
        kind: FeedKind.update,
        title: u.title,
        body: u.body,
        at: u.createdAt,
        read: u.read,
        updateId: u.id,
        link: u.link,
      ),
    );
  }
  out.sort((a, b) => b.at.compareTo(a.at));
  return out;
}

/// Live Notifications data for one screen (the list, or Home's bell dot).
class NotificationFeed extends ChangeNotifier {
  NotificationFeed({
    required this._pets,
    required RecordRepository records,
    required this._users,
    required this._auth,
    required this._notifications,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       _care = CareWatcher(records, now: now) {
    _care.addListener(_rebuild);
    _petSub = _pets.watchPets().listen((PetsState state) {
      if (state is PetsReady) {
        _petList = state.pets;
        _care.follow(state.pets);
        _rebuild();
      }
    });
    final String? uid = _auth.currentUser?.uid;
    if (uid != null) {
      _profileSub = _users.watchProfile(uid).listen((ProfileState state) {
        if (state is ProfilePresent) {
          _settings = state.profile.settings;
          _rebuild();
        }
      });
    }
    _updatesSub = _notifications.watchUpdates().listen((List<AppUpdate> u) {
      _updates = u;
      _rebuild();
    });
    _readSub = _notifications.watchReadReminderKeys().listen((Set<String> k) {
      _readKeys = k;
      _readLoaded = true;
      _rebuild();
    });
  }

  final PetRepository _pets;
  final UserRepository _users;
  final AuthRepository _auth;
  final NotificationRepository _notifications;
  final DateTime Function() _now;
  final CareWatcher _care;

  StreamSubscription<PetsState>? _petSub;
  StreamSubscription<ProfileState>? _profileSub;
  StreamSubscription<List<AppUpdate>>? _updatesSub;
  StreamSubscription<Set<String>>? _readSub;

  List<Pet>? _petList;
  UserSettings? _settings;
  List<AppUpdate> _updates = const [];
  Set<String> _readKeys = {};
  bool _readLoaded = false;
  List<FeedEntry> _entries = const [];
  bool _disposed = false;

  void _rebuild() {
    if (_disposed) return;
    final List<Pet>? pets = _petList;
    if (pets != null && !_care.loading && _readLoaded) {
      _entries = buildFeed(
        pets: pets,
        byPet: _care.byPet,
        times: ReminderTimes.from(_settings),
        now: _now(),
        updates: _updates,
        readKeys: _readKeys,
      );
    }
    notifyListeners();
  }

  bool get loading => _petList == null || _care.loading || !_readLoaded;

  List<FeedEntry> get entries => _entries;

  int get unreadCount => _entries.where((e) => !e.read).length;

  /// "n care reminders need you": records overdue or due within 7 days,
  /// plus BR-15 prompts.
  int get needYouCount =>
      _care.allItems.where((i) => i.needsCare || i.isRabiesPrompt).length;

  DateTime get now => _now();

  Future<void> markRead(FeedEntry entry) async {
    if (entry.read) return;
    final String? updateId = entry.updateId;
    if (updateId != null) {
      await _notifications.markUpdateRead(updateId);
    } else {
      await _notifications.markRemindersRead([entry.key]);
      _readKeys = {..._readKeys, entry.key};
      _rebuild();
    }
  }

  Future<void> markAllRead() async {
    final List<FeedEntry> unread = [
      for (final FeedEntry e in _entries)
        if (!e.read) e,
    ];
    final List<String> keys = [
      for (final FeedEntry e in unread)
        if (e.updateId == null) e.key,
    ];
    if (keys.isNotEmpty) {
      await _notifications.markRemindersRead(keys);
      _readKeys = {..._readKeys, ...keys};
    }
    for (final FeedEntry e in unread) {
      if (e.updateId != null) await _notifications.markUpdateRead(e.updateId!);
    }
    _rebuild();
  }

  @override
  void dispose() {
    _disposed = true;
    _petSub?.cancel();
    _profileSub?.cancel();
    _updatesSub?.cancel();
    _readSub?.cancel();
    _care
      ..removeListener(_rebuild)
      ..dispose();
    super.dispose();
  }
}
