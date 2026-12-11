import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/repositories/birthday/birthday_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/ui/records/care_watcher.dart';
import 'package:furkeeper/ui/reminders/notification_feed.dart';
import 'package:furkeeper/utils/birthday.dart';
import 'package:furkeeper/utils/buddy_mood.dart';
import 'package:furkeeper/utils/care_schedule.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

/// Home (screen 6) and its No pets yet (17) and Loading (19) states.
///
/// Next up, Today (up to 5) and the monthly progress come from the living
/// pets' records (M4); memorial pets never get tasks (BR-10).
class HomeViewModel extends ChangeNotifier {
  HomeViewModel({
    required this._petRepository,
    required RecordRepository recordRepository,
    required this._deleteQueue,
    required this._session,
    this.feed,
    this._reminders,
    this._birthdays,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _recordRepository = recordRepository {
    _care = CareWatcher(recordRepository, now: _clock)
      ..addListener(notifyListeners);
    _deleteQueue.addListener(_onPetsChanged);
    _session.addListener(notifyListeners);
    feed?.addListener(notifyListeners);
    _listen();
    _scheduleGreetingChange();
    _watchMood();
    markDone = Command1<RecordWrite, CareItem>(_markDone)
      ..addListener(notifyListeners);
    undoDone = Command1<RecordWrite, DoneUndo>(_undoDone);
  }

  void _listen() {
    _sub?.cancel();
    _sub = _petRepository.watchPets().listen((PetsState state) {
      _state = state;
      _onPetsChanged();
    });
  }

  void _onPetsChanged() {
    if (_state is PetsReady) {
      _care.follow(pets);
      unawaited(_checkReminderPrompt());
      unawaited(_checkBirthdays());
    }
    notifyListeners();
  }

  /// M5 smoke fix: people who had pets before M5 never saw Allow
  /// notifications (15), and Android 13+ keeps notifications off until
  /// asked. Home shows it once when there's a living pet.
  final ReminderRepository? _reminders;
  bool _promptChecked = false;
  bool _askReminders = false;

  Future<void> _checkReminderPrompt() async {
    final ReminderRepository? reminders = _reminders;
    if (_promptChecked || reminders == null) return;
    if (!pets.any((p) => !p.passedAway)) return;
    _promptChecked = true;
    bool shown = true;
    try {
      shown = await reminders.explainerShown();
    } on Object {
      shown = true;
    }
    if (shown || _disposed) return;
    _askReminders = true;
    notifyListeners();
  }

  // ---------- D8 birthdays ----------

  /// Birthday celebrations already shown (on this phone).
  final BirthdayRepository? _birthdays;

  /// Waiting cards: [month] null = a birthday, else a monthly card; [year]
  /// and [month] are from the check, so the seen key matches the card.
  final List<({String petId, int year, int? month})> _birthdayQueue = [];
  final Set<String> _birthdayChecked = {};
  bool _birthdayOpen = false;

  /// Living pets with a birthday (once per pet per year) or a monthly
  /// milestone (months 1-11, once per pet per month) today join the queue
  /// unless their card already showed.
  Future<void> _checkBirthdays() async {
    final BirthdayRepository? birthdays = _birthdays;
    if (birthdays == null) return;
    final DateTime now = _clock();
    for (final Pet pet in pets) {
      final Milestone? m = milestoneToday(pet, now);
      if (m == null) continue;
      final int? month = m.monthly ? now.month : null;
      final String key = birthdaySeenEntry(pet.id, now.year, month: month);
      if (!_birthdayChecked.add(key)) continue;
      bool seen = true;
      try {
        seen = await birthdays.seen(pet.id, now.year, month: month);
      } on Object {
        seen = true;
      }
      if (seen || _disposed) continue;
      _birthdayQueue.add((petId: pet.id, year: now.year, month: month));
      notifyListeners();
    }
  }

  /// The pet whose celebration the screen should open now, or null. One at
  /// a time: the next waits for [birthdayClosed]. Not over the Allow
  /// notifications prompt.
  String? takeBirthday() {
    if (_birthdayOpen || _askReminders || _birthdayQueue.isEmpty) return null;
    _birthdayOpen = true;
    final (:String petId, :int year, :int? month) = _birthdayQueue.removeAt(0);
    unawaited(
      _birthdays?.markSeen(petId, year, month: month).catchError((Object _) {}),
    );
    return petId;
  }

  /// The celebration page was closed: the next one may open.
  void birthdayClosed() {
    if (_disposed) return;
    _birthdayOpen = false;
    if (_birthdayQueue.isNotEmpty) notifyListeners();
  }

  /// True once: the screen should open Allow notifications now.
  bool takeReminderPrompt() {
    if (!_askReminders) return false;
    _askReminders = false;
    return true;
  }

  bool _disposed = false;

  /// Reads the pets again after an error.
  void retry() {
    _state = const PetsLoading();
    notifyListeners();
    _listen();
  }

  final PetRepository _petRepository;
  final RecordRepository _recordRepository;
  late final CareWatcher _care;
  final PetDeleteQueue _deleteQueue;

  /// M5: Notifications feed for the bell dot (owned, disposed here).
  final NotificationFeed? feed;

  /// The coral dot on the bell: something unread.
  bool get hasUnreadNotifications => unreadNotificationCount > 0;

  /// B8: the unread count on the bell (reminders + updates).
  int get unreadNotificationCount => feed?.unreadCount ?? 0;
  final SessionState _session;
  final DateTime Function() _clock;
  StreamSubscription<PetsState>? _sub;
  Timer? _hourTimer;
  PetsState _state = const PetsLoading();

  static const String nothingDueTitle = 'Nothing due yet';
  static const String nothingDueBody =
      'Add a vaccine or deworming record to get reminders.';

  /// Same rule as My pets: an empty cached list waits for the server unless
  /// the cached profile counter says 0 (no endless skeleton offline).
  bool get loading => switch (_state) {
    PetsLoading() => true,
    PetsReady(:final pets, :final fromCache) =>
      pets.isEmpty && fromCache && (_session.petCount ?? 1) > 0,
    PetsFailed() => false,
  };

  PetException? get error => switch (_state) {
    PetsFailed(:final error) => error,
    _ => null,
  };

  /// Living pets first, then memorial pets; none inside an undo window.
  List<Pet> get pets => switch (_state) {
    PetsReady(:final pets) => [
      for (final Pet pet in pets)
        if (!_deleteQueue.isHidden(pet.id)) pet,
    ],
    _ => const [],
  };

  bool get hasPets => pets.isNotEmpty;

  /// BR-07.
  bool get canAdd => pets.length < maxPets;

  // ---------- Care tasks (M4) ----------

  /// BR-14: the Done button and the Today circles.
  late final Command1<RecordWrite, CareItem> markDone;

  /// The 5 s "Undo" after Done.
  late final Command1<RecordWrite, DoneUndo> undoDone;

  /// How long Undo shows after Done.
  static const Duration undoWindow = Duration(seconds: 5);

  /// Waiting for the records (Next up shows a short "checking" line).
  bool get recordsLoading => _care.loading;

  PetException? get recordsError => _care.error;

  DateTime get today => _care.today;

  /// The most urgent record of the living pets (prototype v2 page 6: the
  /// overdue heartworm, not the BR-15 prompt); the prompt only when
  /// nothing else is open.
  CareItem? get nextUp {
    final List<CareItem> items = _care.allItems;
    return items.where((i) => !i.isRabiesPrompt).firstOrNull ??
        items.firstOrNull;
  }

  /// Today: the first 5 open items, BR-15 prompts first (Next up included,
  /// like the prototype).
  List<CareItem> get todayItems => _care.allItems.take(5).toList();

  /// "x of y care tasks done this month"; y == 0 hides the bar.
  ({int done, int total}) get progress => _care.progress;

  Future<Result<RecordWrite>> _markDone(CareItem item) async {
    final PetRecord? record = item.record;
    final RecordDraft? next = record == null
        ? null
        : CareSchedule.nextAfterDone(item.pet, record, today);
    if (record == null || next == null) {
      return const Result.error(PetException(PetError.unknown));
    }
    final Result<RecordWrite> result = await _recordRepository.markDone(
      item.pet,
      record,
      next,
    );
    if (result is Ok<RecordWrite>) _celebrate();
    return result;
  }

  /// M8 (BR-29): Mochi's state from the app's state only.
  BuddyState get buddyState => BuddyMood.pick(
    now: _clock(),
    items: _care.allItems,
    settings: _session.settings,
    lastDoneAt: _lastDoneAt,
  );

  DateTime? _lastDoneAt;
  Timer? _partyTimer;
  Timer? _moodTimer;
  BuddyState? _shownMood;

  /// Party for [BuddyMood.partyFor] after Done (only if nothing is overdue:
  /// [BuddyMood.pick] decides).
  void _celebrate() {
    _lastDoneAt = _clock();
    _partyTimer?.cancel();
    _partyTimer = Timer(BuddyMood.partyFor, () {
      if (!_disposed) notifyListeners();
    });
  }

  /// Quiet hours can start at any minute: check once a minute and rebuild
  /// only when Mochi's state changes.
  void _watchMood() {
    _shownMood = buddyState;
    _moodTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      final BuddyState now = buddyState;
      if (now == _shownMood) return;
      _shownMood = now;
      notifyListeners();
    });
  }

  /// What Undo needs after a successful [markDone]; null otherwise.
  DoneUndo? undoFor(CareItem item) {
    final PetRecord? record = item.record;
    final Result<RecordWrite>? result = markDone.result;
    if (record == null || result is! Ok<RecordWrite>) return null;
    return DoneUndo(item: item, record: record, nextId: result.value.recordId);
  }

  Future<Result<RecordWrite>> _undoDone(DoneUndo undo) =>
      _recordRepository.undoMarkDone(undo.item.pet, undo.record, undo.nextId);

  /// The first word of the profile name; "there" without one.
  String get firstName {
    final String name = (_session.profileName ?? '').trim();
    if (name.isEmpty) return 'there';
    return name.split(RegExp(r'\s+')).first;
  }

  /// "Good morning," until 12:00, "Good afternoon," until 18:00, then
  /// "Good evening,".
  String get greeting => greetingFor(_clock());

  static String greetingFor(DateTime time) {
    if (time.hour < 12) return 'Good morning,';
    if (time.hour < 18) return 'Good afternoon,';
    return 'Good evening,';
  }

  /// Rebuilds the greeting when the hour turns.
  void _scheduleGreetingChange() {
    final DateTime now = _clock();
    final DateTime nextHour = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour + 1,
    );
    _hourTimer = Timer(nextHour.difference(now), () {
      // D8: the app left open past midnight still celebrates.
      unawaited(_checkBirthdays());
      notifyListeners();
      _scheduleGreetingChange();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _hourTimer?.cancel();
    _partyTimer?.cancel();
    _moodTimer?.cancel();
    _sub?.cancel();
    _care
      ..removeListener(notifyListeners)
      ..dispose();
    markDone
      ..removeListener(notifyListeners)
      ..dispose();
    undoDone.dispose();
    feed
      ?..removeListener(notifyListeners)
      ..dispose();
    _deleteQueue.removeListener(_onPetsChanged);
    _session.removeListener(notifyListeners);
    super.dispose();
  }
}

/// A Done that can still be undone: the item, its record before Done, and
/// the id of the record Done added.
class DoneUndo {
  const DoneUndo({
    required this.item,
    required this.record,
    required this.nextId,
  });

  final CareItem item;
  final PetRecord record;
  final String nextId;
}
