import 'dart:async';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/export/data_export_repository.dart';
import 'package:furkeeper/utils/result.dart';

/// Download my data for ViewModel and screen tests.
class DataExportRepositoryFake implements DataExportRepository {
  /// Makes the next call fail with this error (then it's cleared).
  AuthError? failNext;

  /// While set, [downloadMyData] waits for it (busy states).
  Completer<void>? gate;

  int downloads = 0;

  @override
  Future<Result<void>> downloadMyData() async {
    if (gate != null) await gate!.future;
    final AuthError? error = failNext;
    failNext = null;
    if (error != null) return Result.error(AuthException(error));
    downloads++;
    return const Result.ok(null);
  }
}
