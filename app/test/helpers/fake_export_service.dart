import 'package:furkeeper/data/services/export_firestore_service.dart';
import 'package:furkeeper/data/services/file_share_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';

/// In-memory export reads and the `exports` counter (Rules checked in
/// firebase/tests/exports.test.mjs).
class FakeExportFirestoreService implements ExportFirestoreService {
  FakeExportFirestoreService({ExportSnapshot? data})
    : data =
          data ??
          const ExportSnapshot(
            user: {'name': 'Ana', 'email': 'ana@example.com'},
            consents: [],
            consentChanges: [],
            devices: [],
            pets: [],
            notifications: [],
            reports: [],
          );

  ExportSnapshot data;

  /// counterId → exports.
  final Map<String, int> counters = {};
  final List<String> calls = [];

  /// Method name → Firestore error code for its next call.
  final Map<String, String> failNext = {};

  void _call(String method) {
    calls.add(method);
    final String? code = failNext.remove(method);
    if (code != null) throw ServiceException(ServiceSource.firestore, code);
  }

  @override
  Future<int> exportsToday(String counterId) async {
    _call('exportsToday');
    return counters[counterId] ?? 0;
  }

  @override
  Future<void> bumpExports(String counterId) async {
    _call('bumpExports');
    counters[counterId] = (counters[counterId] ?? 0) + 1;
  }

  @override
  Future<ExportSnapshot> read(String uid) async {
    _call('read');
    return data;
  }
}

/// Records what would go to the share sheet.
class FakeFileShareService implements FileShareService {
  final List<({String fileName, String content, String mimeType})> shared = [];
  int clears = 0;

  /// Makes the next share throw (the sheet couldn't open).
  bool failNext = false;

  @override
  Future<void> shareText({
    required String fileName,
    required String content,
    required String mimeType,
    String? subject,
  }) async {
    if (failNext) {
      failNext = false;
      throw StateError('share failed');
    }
    shared.add((fileName: fileName, content: content, mimeType: mimeType));
  }

  /// Binary shares (PDF): file name, bytes, mime type.
  final List<({String fileName, List<int> bytes, String mimeType})>
  sharedBytes = [];

  @override
  Future<void> shareBytes({
    required String fileName,
    required List<int> bytes,
    required String mimeType,
    String? subject,
  }) async {
    if (failNext) {
      failNext = false;
      throw StateError('share failed');
    }
    sharedBytes.add((fileName: fileName, bytes: bytes, mimeType: mimeType));
  }

  /// Text shares (no file): text and subject.
  final List<({String text, String? subject})> messages = [];

  @override
  Future<void> shareMessage({required String text, String? subject}) async {
    if (failNext) {
      failNext = false;
      throw StateError('share failed');
    }
    messages.add((text: text, subject: subject));
  }

  @override
  Future<void> clearLeftovers() async => clears++;
}
