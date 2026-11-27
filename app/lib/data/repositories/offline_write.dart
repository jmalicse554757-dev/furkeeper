import 'dart:async';

import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/utils/deadline.dart';
import 'package:furkeeper/utils/result.dart';

/// The error code of a write failure, for logs (never names or notes).
String errorCode(Object error) =>
    error is ServiceException ? error.code : error.runtimeType.toString();

/// Offline-first write (BR-38) shared by the pet and record repositories.
///
/// Runs [commit]. Not confirmed after [pendingAfter]: if [pendingLocally]
/// says the phone has it, returns `value(true)` and lets it finish in the
/// background (a later failure is logged for M11 and calls [onFailure]);
/// otherwise it's a timeout. [label] is like "Pet add" or "Record update".
Future<Result<T>> offlineFirstWrite<T>({
  required String label,
  required Future<void> commit,
  required Future<bool> Function() pendingLocally,
  required T Function(bool pendingSync) value,
  required Duration pendingAfter,
  required void Function(String message) log,
  Future<void> Function()? onFailure,
  PendingWrites? pendingWrites,
  String? display,
}) async {
  final Deadline deadline = Deadline(pendingAfter);
  try {
    await deadline.run(commit);
    return Result.ok(value(false));
  } on TimeoutException {
    bool pending = false;
    try {
      pending = await pendingLocally();
    } on Object {
      pending = false;
    }
    if (pending) {
      // M11 (BR-38): "waiting to sync" until the server answers.
      final int? entry = display == null ? null : pendingWrites?.add(display);
      commit.then(
        (_) {
          if (entry != null) pendingWrites?.done(entry);
        },
        onError: (Object error) {
          if (entry != null) pendingWrites?.fail(entry, errorCode(error));
          log(
            '$label failed after it was saved on the phone '
            '(${errorCode(error)})',
          );
          if (onFailure != null) unawaited(onFailure());
        },
      );
      return Result.ok(value(true));
    }
    commit.ignore();
    log('$label timed out');
    await onFailure?.call();
    return const Result.error(PetException(PetError.timeout));
  } on ServiceException catch (error) {
    log('$label failed (${error.code})');
    await onFailure?.call();
    return Result.error(petExceptionFor(error));
  } finally {
    deadline.cancel();
  }
}
