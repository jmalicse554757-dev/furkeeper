import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/records/care_watcher.dart';
import 'package:furkeeper/utils/buddy_mood.dart';
import 'package:furkeeper/utils/care_schedule.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

/// The playground actions, in prototype order (screen 21).
enum BuddyAction { hello, walk, remind, party, error, sleep, pet, help }

/// The face the Buddy shows for an action (prototype `moods`).
enum BuddyFace { happy, normal, worried, sleepy }

/// What a quick answer is about.
enum QuickAnswerKind { nextDue, nextRabies, allCaughtUp, guide, vetMap }

/// One row of the "?" Quick answers sheet (P1, Master Plan Dec 5): app data
/// only, never a chatbot, never a dose (BR-42).
class QuickAnswer {
  const QuickAnswer({
    required this.kind,
    required this.title,
    required this.subtitle,
    this.petId,
    this.recordId,
    this.suggested = false,
    this.lawRequired = false,
    this.routeName,
  });

  final QuickAnswerKind kind;

  /// "Kaido · Deworming", "Kaido · Anti-rabies", "All caught up",
  /// "Pet care guide", "Vet map".
  final String title;

  /// "Due Fri, Oct 30", "Next Aug 20, 2027 · Suggested · ask your vet",
  /// "Add anti-rabies record · required by law", …
  final String subtitle;
  final String? petId;
  final String? recordId;

  /// A guide suggestion (BR-43): [subtitle] keeps "Suggested · ask your vet".
  final bool suggested;

  /// BR-15: anti-rabies prompt or overdue anti-rabies.
  final bool lawRequired;

  /// For the links: an [AppRouteNames] name to push.
  final String? routeName;
}

/// What your Buddy does (screen 21, P1c). All words that name pets or
/// dates come from the user's real (cached) data; no sample data. The
/// Buddy's live state is [BuddyMood.pick] (BR-29), the same as Home.
class BuddyPlaygroundViewModel extends ChangeNotifier {
  BuddyPlaygroundViewModel({
    required this._pets,
    required this._records,
    required this._session,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _session.addListener(notifyListeners);
    retry = Command0<void>(_retry)..addListener(notifyListeners);
    _start();
  }

  final PetRepository _pets;
  final RecordRepository _records;
  final SessionState _session;
  final DateTime Function() _clock;

  StreamSubscription<PetsState>? _sub;
  PetsState _state = const PetsLoading();
  late CareWatcher _care;
  bool _disposed = false;

  void _start() {
    _care = CareWatcher(_records, now: _clock)..addListener(notifyListeners);
    _sub = _pets.watchPets().listen((PetsState state) {
      _state = state;
      if (state is PetsReady) _care.follow(state.pets);
      if (!_disposed) notifyListeners();
    });
  }

  // ---------- Words (prototype screen 21; P1 plan) ----------

  static const Map<BuddyAction, String> actionLabels = {
    BuddyAction.hello: 'Say hi',
    BuddyAction.walk: 'Walk',
    BuddyAction.remind: 'Reminder',
    BuddyAction.party: 'Celebrate',
    BuddyAction.error: 'Error',
    BuddyAction.sleep: 'Sleep',
    BuddyAction.pet: 'Pet me',
    BuddyAction.help: 'Help',
  };

  static const String errorText =
      "Oops, no internet. I'm fixing it! Your changes are saved on this "
      'phone and will sync later.';

  /// Shown after "Mark as done" in the playground: a demo, nothing saved
  /// (the real Mark done, BR-14, is on Home).
  static const String demoNotice =
      'Demo only: nothing was changed. Mark it done on Home.';

  static const List<String> tour = [
    'This + button adds a record: vaccines, deworming, meds or vet visits. '
        '(1/4)',
    'Tap ? for quick answers, like your next anti-rabies date. (2/4)',
    'The flag sends a problem report to the FurKeeper team. (3/4)',
    "And tap me anytime for tips. You're all set! (4/4)",
  ];

  static const Map<String, String> walkTexts = {
    BuddyChoice.mochi:
        'Mochi is out for a trot. Nothing is due, all your pets are on '
        'track.',
    BuddyChoice.kiki: 'Kiki is on patrol. All clear, nothing due today.',
    BuddyChoice.bun: 'Bun is hopping around. All clear, nothing due today.',
    BuddyChoice.pip: 'Pip is waddling around. All clear, nothing due today.',
    BuddyChoice.shelly:
        'Shelly is on a slow walk. All clear, nothing due today.',
  };

  /// Pet me: 3 reactions per Buddy, (words, sound effect).
  static const Map<String, List<(String, String)>> petReactions = {
    BuddyChoice.mochi: [
      ('Belly rubs! Mochi rolls over and wiggles.', '*wiggle wiggle*'),
      ('Slurp! Mochi gives you a big kiss.', 'slurp!'),
      ('High paw! You and Mochi make a great team.', 'high paw!'),
    ],
    BuddyChoice.kiki: [
      (
        'Purrr… Kiki gives you a slow blink. That means she loves you.',
        'prrrr…',
      ),
      ('*bonk* Kiki rubs her head on you. You’re hers now.', '*bonk*'),
      ('Kiki is making biscuits for you.', 'knead knead'),
    ],
    BuddyChoice.bun: [
      ('Boop! Bun wiggles her nose at you.', 'boop!'),
      ('*flop* Bun flops over. That means she feels safe with you.', '*flop*'),
      ('Bun washes her ears to look nice for you.', 'scrub scrub'),
    ],
    BuddyChoice.pip: [
      ('Floof! Pip fluffs up happily.', 'floof!'),
      ('Pip sings you a little song.', 'chirp chirp ♪'),
      ('Pip snuggles up to you.', 'nuzzle'),
    ],
    BuddyChoice.shelly: [
      ('Peek-a-boo! Shelly hides in her shell, then peeks out.', 'peek-a-boo'),
      ('Shelly shows off her shiny shell.', '✦ shiny ✦'),
      ('Shelly nods slowly. You’re doing great.', '*happy nod*'),
    ],
  };

  static const String allCaughtUpTitle = 'All caught up';
  static const String allCaughtUpText = 'Nothing is due this week.';
  static const String rabiesPromptText =
      'Add anti-rabies record · required by law';

  // ---------- Selected Buddy ----------

  String? _preview;

  /// The Buddy on stage: a previewed one, else the user's choice ("None"
  /// or missing → Mochi, so the playground always has a Buddy).
  BuddyProfile get buddy =>
      BuddyChoice.profileOf(_preview ?? _session.settings?.buddy);

  String get name => buddy.name;
  String get sound => buddy.sound;

  /// The user chose "None" (the screen says so).
  bool get userChoseNone => BuddyChoice.isHidden(_session.settings?.buddy);

  /// Try another Buddy here only; nothing is saved (Choose your Buddy saves).
  void previewBuddy(String id) {
    if (!BuddyChoice.buddies.contains(id) || id == _preview) return;
    _preview = id;
    _petIndex = 0;
    notifyListeners();
  }

  /// BR-29: the live state from the app's data (same as Home).
  BuddyState get mood => BuddyMood.pick(
    now: _clock(),
    items: _care.allItems,
    settings: _session.settings,
  );

  // ---------- Action, pet reaction, tour ----------

  BuddyAction _action = BuddyAction.hello;
  BuddyAction get action => _action;

  int _petIndex = 0;

  /// Which of the 3 Pet me reactions shows (0–2).
  int get petIndex => _petIndex;

  int _tourStep = 0;

  /// Help tour step (0–3).
  int get tourStep => _tourStep;

  bool _demoDone = false;

  /// True right after the demo "Mark as done": show [demoNotice].
  bool get showDemoNotice => _demoDone;

  void selectAction(BuddyAction action) {
    if (action == BuddyAction.pet) return petBuddy();
    _action = action;
    _tourStep = 0;
    _demoDone = false;
    notifyListeners();
  }

  /// Tap the Buddy (or "Pet me"): Pet me, and each next tap the next
  /// reaction.
  void petBuddy() {
    _petIndex = _action == BuddyAction.pet ? (_petIndex + 1) % 3 : _petIndex;
    _action = BuddyAction.pet;
    _demoDone = false;
    notifyListeners();
  }

  /// "?" on the bar starts the tour (prototype).
  void startTour() => selectAction(BuddyAction.help);

  /// The main bubble button: Mark as done (demo) · Try again · Next/Got it.
  void ctaMain() {
    switch (_action) {
      case BuddyAction.remind:
        _action = BuddyAction.party;
        _demoDone = true;
      case BuddyAction.error:
        _action = BuddyAction.hello;
        _demoDone = false;
      case BuddyAction.help when _tourStep < tour.length - 1:
        _tourStep++;
      case BuddyAction.help:
        _action = BuddyAction.hello;
        _tourStep = 0;
      default:
        return;
    }
    notifyListeners();
  }

  /// The second bubble button: Remind me later · OK · Skip.
  void ctaLater() {
    _action = _action == BuddyAction.error
        ? BuddyAction.hello
        : BuddyAction.walk;
    _tourStep = 0;
    _demoDone = false;
    notifyListeners();
  }

  bool get hasCta =>
      _action == BuddyAction.remind ||
      _action == BuddyAction.error ||
      _action == BuddyAction.help;

  String? get ctaLabel => switch (_action) {
    BuddyAction.remind => 'Mark as done',
    BuddyAction.error => 'Try again',
    BuddyAction.help => _tourStep < tour.length - 1 ? 'Next' : 'Got it',
    _ => null,
  };

  String? get ctaLaterLabel => switch (_action) {
    BuddyAction.remind => 'Remind me later',
    BuddyAction.error => 'OK',
    BuddyAction.help => 'Skip',
    _ => null,
  };

  /// The face for the current action (prototype `moods`).
  BuddyFace get face => switch (_action) {
    BuddyAction.hello || BuddyAction.party => BuddyFace.happy,
    BuddyAction.walk || BuddyAction.remind => BuddyFace.normal,
    BuddyAction.error => BuddyFace.worried,
    BuddyAction.sleep => BuddyFace.sleepy,
    BuddyAction.pet =>
      (buddy.id == BuddyChoice.kiki || buddy.id == BuddyChoice.shelly) &&
              _petIndex == 0
          ? BuddyFace.normal
          : BuddyFace.happy,
    BuddyAction.help =>
      _tourStep == tour.length - 1 ? BuddyFace.happy : BuddyFace.normal,
  };

  /// Pet me sound effect ("slurp!"); null for other actions.
  String? get sfx =>
      _action == BuddyAction.pet ? petReactions[buddy.id]![_petIndex].$2 : null;

  /// The bubble words. BR-29: never "all done" or "nothing due" while
  /// something is overdue or due today; then Walk and Celebrate show the
  /// Reminder words.
  String get bubbleText => switch (_action) {
    BuddyAction.hello => BuddyMood.line(BuddyState.idle, buddy: buddy.id),
    BuddyAction.walk => hasDue ? reminderText : walkTexts[buddy.id]!,
    BuddyAction.remind => reminderText,
    BuddyAction.party => hasDue ? reminderText : buddy.party,
    BuddyAction.error => errorText,
    BuddyAction.sleep => BuddyMood.line(
      BuddyState.sleep,
      buddy: buddy.id,
      settings: _session.settings,
    ),
    BuddyAction.pet => petReactions[buddy.id]![_petIndex].$1,
    BuddyAction.help => tour[_tourStep],
  };

  /// "Woof! Checking Kaido's list… Deworming, due Fri, Oct 30." from the
  /// most urgent real item; nothing open → a "nothing due" line (only then).
  String get reminderText {
    final CareItem? next = nextUp;
    if (next == null) {
      return '${buddy.sound} Nothing is due. All your pets are on track.';
    }
    return "${buddy.sound} Checking ${next.pet.name}'s list… "
        '${next.title}, ${homeDueText(next, _care.today)}.';
  }

  // ---------- Care data (cached, living pets only) ----------

  /// The most urgent open item of the living pets (same as Home Next up).
  CareItem? get nextUp {
    final List<CareItem> items = _care.allItems;
    return items.where((i) => !i.isRabiesPrompt).firstOrNull ??
        items.firstOrNull;
  }

  /// Something overdue (the BR-15 prompt counts).
  bool get hasOverdue =>
      _care.allItems.any((i) => i.status == CareStatus.overdue);

  /// Something overdue or due today (Buddy remind state, BR-29).
  bool get hasDue => BuddyMood.needsCare(_care.allItems, _clock());

  /// Waiting for pets or records.
  bool get loading =>
      _state is PetsLoading || (_state is PetsReady && _care.loading);

  /// Living pets, in the repository's order (memorial pets left out).
  List<Pet> get livingPets => switch (_state) {
    PetsReady(:final pets) => [
      for (final Pet p in pets)
        if (!p.passedAway) p,
    ],
    _ => const [],
  };

  /// The Quick answers sheet: each living pet's next due item and next
  /// anti-rabies, "All caught up" only when nothing is overdue or due this
  /// week (BR-29), then the guide and vet map links.
  List<QuickAnswer> get quickAnswers {
    final DateTime today = _care.today;
    final List<QuickAnswer> answers = [];
    if (!loading && error == null) {
      for (final Pet pet in livingPets) {
        final List<PetRecord> records = _care.byPet[pet.id] ?? const [];
        final QuickAnswer? due = _nextDueOf(pet, records, today);
        if (due != null) answers.add(due);
        final QuickAnswer? rabies = _rabiesOf(pet, records, today);
        if (rabies != null) answers.add(rabies);
      }
      if (allCaughtUp) {
        answers.insert(
          0,
          const QuickAnswer(
            kind: QuickAnswerKind.allCaughtUp,
            title: allCaughtUpTitle,
            subtitle: allCaughtUpText,
          ),
        );
      }
    }
    answers.addAll(const [
      QuickAnswer(
        kind: QuickAnswerKind.guide,
        title: 'Pet care guide',
        subtitle: 'Simple care steps for first-time owners',
        routeName: AppRouteNames.guide,
      ),
      QuickAnswer(
        kind: QuickAnswerKind.vetMap,
        title: 'Vet map',
        subtitle: 'Vets and pet shops near you',
        routeName: AppRouteNames.vets,
      ),
    ]);
    return answers;
  }

  /// Nothing overdue and nothing due in the next 7 days, with living pets
  /// and their records known (BR-29: never while something is overdue).
  bool get allCaughtUp =>
      !loading &&
      error == null &&
      livingPets.isNotEmpty &&
      !_care.allItems.any(
        (i) => i.status == CareStatus.overdue || i.status == CareStatus.dueSoon,
      );

  /// The pet's soonest open next due date (guide suggestions included and
  /// labelled; BR-43).
  QuickAnswer? _nextDueOf(Pet pet, List<PetRecord> records, DateTime today) {
    final Set<String> latest = latestIds(records);
    PetRecord? best;
    for (final PetRecord r in records) {
      if (!latest.contains(r.id) || r.isDone || r.nextDue == null) continue;
      if (best == null || r.nextDue!.isBefore(best.nextDue!)) best = r;
    }
    if (best == null) return null;
    final CareStatus? status = statusOf(best, latest: true, today: today);
    return QuickAnswer(
      kind: QuickAnswerKind.nextDue,
      title: '${pet.name} · ${best.title}',
      subtitle: rowSubtitle(best, status, today),
      petId: pet.id,
      recordId: best.id,
      suggested: best.suggested,
      lawRequired: status == CareStatus.overdue && CareSchedule.isRabies(best),
    );
  }

  /// Dogs and cats: the next anti-rabies date, or the BR-15 prompt.
  QuickAnswer? _rabiesOf(Pet pet, List<PetRecord> records, DateTime today) {
    if (!CareSchedule.needsRabies(pet.species)) return null;
    final bool prompt = careItemsOf(
      pet,
      records,
      today,
    ).any((i) => i.isRabiesPrompt);
    if (prompt) {
      return QuickAnswer(
        kind: QuickAnswerKind.nextRabies,
        title: '${pet.name} · Anti-rabies',
        subtitle: rabiesPromptText,
        petId: pet.id,
        lawRequired: true,
      );
    }
    final Set<String> latest = latestIds(records);
    final PetRecord? rabies = records
        .where((r) => CareSchedule.isRabies(r) && latest.contains(r.id))
        .firstOrNull;
    if (rabies == null) return null;
    final CareStatus? status = statusOf(rabies, latest: true, today: today);
    return QuickAnswer(
      kind: QuickAnswerKind.nextRabies,
      title: '${pet.name} · Anti-rabies',
      subtitle: rowSubtitle(rabies, status, today),
      petId: pet.id,
      recordId: rabies.id,
      suggested: rabies.suggested,
      lawRequired: status == CareStatus.overdue,
    );
  }

  // ---------- Errors ----------

  /// A pets or records read error (offline with no cache, Rules, …).
  PetException? get error => switch (_state) {
    PetsFailed(:final error) => error,
    _ => _care.error,
  };

  /// Reads pets and records again.
  late final Command0<void> retry;

  Future<Result<void>> _retry() async {
    await _sub?.cancel();
    _care
      ..removeListener(notifyListeners)
      ..dispose();
    _state = const PetsLoading();
    _start();
    notifyListeners();
    return const Result.ok(null);
  }

  // ---------- Motion ----------

  bool _reduceMotion = false;

  /// The phone's "reduce motion" (BR-30); the screen sets it from
  /// MediaQuery. When on, every Buddy is still.
  bool get reduceMotion => _reduceMotion;

  set reduceMotion(bool value) {
    if (value == _reduceMotion) return;
    _reduceMotion = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _care
      ..removeListener(notifyListeners)
      ..dispose();
    retry
      ..removeListener(notifyListeners)
      ..dispose();
    _session.removeListener(notifyListeners);
    super.dispose();
  }
}
