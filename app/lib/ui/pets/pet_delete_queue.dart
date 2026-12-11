import 'dart:async';

import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/utils/result.dart';

/// A delete that failed after its 10 s undo window (the pet is back).
class PetDeleteFailure {
  const PetDeleteFailure(this.pet);

  final Pet pet;

  String get message => "Couldn't delete ${pet.name}. Please try again.";
}

/// BR-09 / call 5: delete with a 10 s undo, app-wide so Undo outlives the
/// Pet details page that started it.
///
/// [delete] hides the pet at once (screens filter [isHidden]); after
/// [undoWindow] the repository deletes it in one batch (pet, records,
/// counter), then its photo. Deletes run one after another, in order, each
/// as its own batch. Nothing is deleted if the app closes, or the user
/// signs out, inside the window (the safe side).
class PetDeleteQueue extends ChangeNotifier {
  PetDeleteQueue({
    required this._repository,
    required AuthRepository auth,
    this.undoWindow = const Duration(seconds: 10),
  }) {
    _authSub = auth.watchUser().listen(_onUser);
  }

  final PetRepository _repository;
  final Duration undoWindow;
  late final StreamSubscription<AppUser?> _authSub;
  String? _uid;
  bool _started = false;
  bool _disposed = false;

  /// Waiting deletes, in the order they were asked for.
  final Map<String, ({Pet pet, Timer timer})> _waiting = {};

  /// Deletes whose window ended, still hidden until the batch finishes.
  final Set<String> _running = {};

  /// Runs the batches one after another.
  Future<void> _chain = Future<void>.value();

  final StreamController<PetDeleteFailure> _failures =
      StreamController.broadcast();

  /// Deletes that failed after the window; the app shows a message.
  Stream<PetDeleteFailure> get failures => _failures.stream;

  bool isHidden(String petId) =>
      _waiting.containsKey(petId) || _running.contains(petId);

  /// Every hidden pet id (waiting or deleting).
  Set<String> get hiddenIds => {..._waiting.keys, ..._running};

  void _onUser(AppUser? user) {
    final String? next = user?.uid;
    if (_started && next == _uid) return;
    final bool switched = _started;
    _started = true;
    _uid = next;
    // Sign-out or another user: nothing waiting is deleted.
    if (switched) _cancelAll();
  }

  void _cancelAll() {
    if (_waiting.isEmpty) return;
    for (final ({Pet pet, Timer timer}) entry in _waiting.values) {
      entry.timer.cancel();
    }
    _waiting.clear();
    if (!_disposed) notifyListeners();
  }

  /// Hides [pet] now and deletes it after [undoWindow] unless [undo] runs.
  void delete(Pet pet) {
    if (isHidden(pet.id)) return;
    _waiting[pet.id] = (
      pet: pet,
      timer: Timer(undoWindow, () => _windowEnded(pet.id)),
    );
    notifyListeners();
  }

  /// Brings the pet back. False when the window already ended.
  bool undo(String petId) {
    final ({Pet pet, Timer timer})? entry = _waiting.remove(petId);
    if (entry == null) return false;
    entry.timer.cancel();
    notifyListeners();
    return true;
  }

  void _windowEnded(String petId) {
    final ({Pet pet, Timer timer})? entry = _waiting.remove(petId);
    if (entry == null) return;
    _running.add(petId);
    _chain = _chain.then((_) => _run(entry.pet));
  }

  Future<void> _run(Pet pet) async {
    final Result<PetWrite> result = await _repository.deletePet(pet);
    _running.remove(pet.id);
    if (result is Error<PetWrite> && !_failures.isClosed) {
      _failures.add(PetDeleteFailure(pet));
    }
    // On success the pet has already left the repository's list.
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final ({Pet pet, Timer timer}) entry in _waiting.values) {
      entry.timer.cancel();
    }
    _waiting.clear();
    _authSub.cancel();
    _failures.close();
    super.dispose();
  }
}

/// The "{name} deleted." snackbar with a counting-down "Undo (10…1)" and a
/// Teal line along its top edge that shrinks over the window (BR-09).
///
/// `persist: false`, so it leaves after the window even with TalkBack on
/// (Flutter would otherwise keep it, while the delete has already run).
void showPetDeletedSnackBar(
  ScaffoldMessengerState messenger,
  PetDeleteQueue queue,
  Pet pet,
) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        padding: EdgeInsets.zero,
        duration: queue.undoWindow,
        persist: false,
        content: UndoCountdown(
          message: '${pet.name} deleted.',
          window: queue.undoWindow,
          onUndo: () {
            queue.undo(pet.id);
            messenger.hideCurrentSnackBar();
          },
        ),
      ),
    );
}

/// The snackbar body: message, "Undo (n)" and the shrinking time line.
/// TalkBack hears "{message} Undo available for N seconds." once (the number
/// isn't re-read every second). With reduce motion the line stays full
/// width (BR-30); the number still counts down.
class UndoCountdown extends StatefulWidget {
  const UndoCountdown({
    super.key,
    required this.message,
    required this.window,
    required this.onUndo,
  });

  final String message;
  final Duration window;
  final VoidCallback onUndo;

  /// The time line along the top edge.
  static const double lineHeight = 3;

  @override
  State<UndoCountdown> createState() => _UndoCountdownState();
}

class _UndoCountdownState extends State<UndoCountdown>
    with SingleTickerProviderStateMixin {
  // preserve: "remove animations" must not shorten the 10 s count.
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: widget.window,
    animationBehavior: AnimationBehavior.preserve,
  )..forward();

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  int get _seconds => widget.window.inSeconds;

  /// 10 at the start, 1 in the last second.
  int _left(double progress) =>
      ((1 - progress) * _seconds).ceil().clamp(1, _seconds);

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      container: true,
      liveRegion: true,
      label: '${widget.message} Undo available for $_seconds seconds.',
      child: AnimatedBuilder(
        animation: _time,
        builder: (context, _) {
          final double left = reduceMotion ? 1 : 1 - _time.value;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: left,
                  child: Container(
                    key: const ValueKey('undoTimeLine'),
                    height: UndoCountdown.lineHeight,
                    color: AppColors.teal,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                child: Row(
                  children: [
                    Expanded(
                      // Cap at two lines so the snackbar can't grow to three
                      // at big text and cover the buttons under it; the full
                      // message still reads out via the Semantics label above
                      // (fix/small-screen-text).
                      child: ExcludeSemantics(
                        child: Text(
                          widget.message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: 'Undo',
                      onTap: widget.onUndo,
                      excludeSemantics: true,
                      child: TextButton(
                        onPressed: widget.onUndo,
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF5EEAD4),
                          minimumSize: const Size(
                            AppSpacing.minTouchTarget,
                            AppSpacing.minTouchTarget,
                          ),
                        ),
                        child: Text('Undo (${_left(_time.value)})'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
