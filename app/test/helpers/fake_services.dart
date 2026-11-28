import 'dart:async';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/services/auth_service.dart';
import 'package:furkeeper/data/services/google_sign_in_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/data/services/user_firestore_service.dart';
import 'package:furkeeper/utils/streams.dart';

/// Firebase Auth stand-in. Records every call in [calls] and stores the
/// email in lower case, like a provider that normalizes addresses.
class FakeAuthService implements AuthService {
  final List<String> calls = [];
  final StreamController<AppUser?> _changes = StreamController.broadcast();
  final Map<String, ({String password, AppUser user})> _accounts = {};

  /// Google ID token → the Firebase user it signs in as.
  final Map<String, AppUser> googleUsers = {};

  /// Method name → error code for its next call (then removed).
  final Map<String, String> failNext = {};

  /// Method names whose calls are recorded but never finish (a stuck
  /// network), for timeout tests.
  final Set<String> hang = {};

  Future<void> _maybeHang(String method) =>
      hang.contains(method) ? Completer<void>().future : Future<void>.value();

  AppUser? _current;
  int _nextId = 1;

  void signInDirectly(AppUser? user) => _set(user);

  void _set(AppUser? user) {
    _current = user;
    _changes.add(user);
  }

  void _call(String method) {
    calls.add(method);
    final String? code = failNext.remove(method);
    if (code != null) throw ServiceException(ServiceSource.auth, code);
  }

  @override
  Stream<AppUser?> userChanges() =>
      currentThenChanges(() => _current, _changes.stream);

  @override
  AppUser? get currentUser => _current;

  @override
  Future<AppUser> createUserWithEmailAndPassword(
    String email,
    String password,
  ) async {
    _call('createUser');
    await _maybeHang('createUser');
    final String key = email.toLowerCase();
    if (_accounts.containsKey(key)) {
      throw const ServiceException(ServiceSource.auth, 'email-already-in-use');
    }
    final AppUser user = AppUser(uid: 'uid-${_nextId++}', email: key);
    _accounts[key] = (password: password, user: user);
    _set(user);
    return user;
  }

  @override
  Future<AppUser> signInWithEmailAndPassword(
    String email,
    String password,
  ) async {
    _call('signIn');
    await _maybeHang('signIn');
    final account = _accounts[email.toLowerCase()];
    if (account == null || account.password != password) {
      throw const ServiceException(ServiceSource.auth, 'invalid-credential');
    }
    _set(account.user);
    return account.user;
  }

  @override
  Future<AppUser> signInWithGoogleIdToken(String idToken) async {
    _call('signInWithGoogle');
    await _maybeHang('signInWithGoogle');
    final AppUser? user = googleUsers[idToken];
    if (user == null) {
      throw const ServiceException(ServiceSource.auth, 'invalid-credential');
    }
    _set(user);
    return user;
  }

  @override
  Future<void> updateDisplayName(String name) async {
    _call('updateDisplayName');
    await _maybeHang('updateDisplayName');
    final AppUser updated = _current!.copyWith(displayName: name);
    final String key = updated.email!;
    final account = _accounts[key];
    if (account != null) {
      _accounts[key] = (password: account.password, user: updated);
    }
    _set(updated);
  }

  @override
  Future<void> sendEmailVerification() async {
    _call('sendEmailVerification');
    // Like the real service: needs a signed-in user.
    if (_current == null) {
      throw const ServiceException(ServiceSource.auth, 'no-current-user');
    }
    await _maybeHang('sendEmailVerification');
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    _call('sendPasswordReset');
    await _maybeHang('sendPasswordReset');
  }

  /// While set, [reload] waits for it (a slow or stuck network).
  Completer<void>? reloadGate;

  @override
  Future<AppUser?> reload() async {
    final Completer<void>? gate = reloadGate;
    if (gate != null) await gate.future;
    _call('reload');
    return _current;
  }

  @override
  Future<void> signOut() async {
    _call('signOut');
    _set(null);
  }

  /// M10: what [authTime] returns (the ID token's sign-in time).
  DateTime? signedInAt;

  /// M10: email changes waiting for their link (new email).
  final List<String> pendingEmailChanges = [];

  @override
  Future<DateTime?> authTime() async {
    _call('authTime');
    return _current == null ? null : signedInAt;
  }

  @override
  Future<void> refreshToken() async {
    _call('refreshToken');
    await _maybeHang('refreshToken');
  }

  @override
  Future<void> reauthenticateWithPassword(String password) async {
    _call('reauthenticateWithPassword');
    await _maybeHang('reauthenticateWithPassword');
    final account = _accounts[_current?.email];
    if (account == null || account.password != password) {
      throw const ServiceException(ServiceSource.auth, 'invalid-credential');
    }
    signedInAt = DateTime.now();
  }

  @override
  Future<void> reauthenticateWithGoogleIdToken(String idToken) async {
    _call('reauthenticateWithGoogle');
    await _maybeHang('reauthenticateWithGoogle');
    final AppUser? user = googleUsers[idToken];
    if (user == null || user.uid != _current?.uid) {
      throw const ServiceException(ServiceSource.auth, 'user-mismatch');
    }
    signedInAt = DateTime.now();
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    _call('updatePassword');
    await _maybeHang('updatePassword');
    final String? key = _current?.email;
    final account = _accounts[key];
    if (key != null && account != null) {
      _accounts[key] = (password: newPassword, user: account.user);
    }
  }

  @override
  Future<void> verifyBeforeUpdateEmail(String newEmail) async {
    _call('verifyBeforeUpdateEmail');
    await _maybeHang('verifyBeforeUpdateEmail');
    if (_accounts.containsKey(newEmail.toLowerCase())) {
      throw const ServiceException(ServiceSource.auth, 'email-already-in-use');
    }
    pendingEmailChanges.add(newEmail);
  }
}

class FakeGoogleSignInService implements GoogleSignInService {
  final List<String> calls = [];

  /// What the next [authenticate] returns; null means the user cancelled.
  String? nextIdToken;

  /// A GoogleSignInExceptionCode name for the next [authenticate].
  String? failCode;

  /// While set, [authenticate] waits for it (the user is still picking).
  Completer<void>? pickerGate;

  @override
  Future<void> initialize() async => calls.add('initialize');

  @override
  Future<String> authenticate() async {
    calls.add('authenticate');
    final Completer<void>? gate = pickerGate;
    if (gate != null) await gate.future;
    final String? code = failCode;
    if (code != null) {
      failCode = null;
      throw ServiceException(ServiceSource.google, code);
    }
    final String? token = nextIdToken;
    if (token == null) {
      throw const ServiceException(ServiceSource.google, 'canceled');
    }
    return token;
  }

  @override
  Future<void> signOut() async => calls.add('signOut');
}

/// One recorded Firestore write, exactly as the repository sent it.
class RecordedWrite {
  const RecordedWrite({
    required this.kind,
    required this.uid,
    required this.version,
    required this.consent,
    this.user,
    this.userUpdate,
  });

  /// 'create', 'acceptPolicy', 'update', 'consentChange', 'requestDeletion'
  /// or 'cancelDeletion'.
  final String kind;
  final String uid;
  final String version;
  final Map<String, Object?> consent;
  final Map<String, Object?>? user;
  final Map<String, Object?>? userUpdate;
}

/// Firestore stand-in for `users/{uid}` and consents. Like the Rules,
/// a consent for a version can only be created once.
class FakeUserFirestoreService implements UserFirestoreService {
  final Map<String, Map<String, Object?>> users = {};
  final Map<String, Map<String, Map<String, Object?>>> consents = {};
  final List<RecordedWrite> writes = [];
  final Map<String, StreamController<UserDocSnapshot>> _streams = {};

  /// When false, [watchUser] waits for [emit] instead of sending the
  /// current server value first.
  bool emitInitialFromServer = true;

  /// Error code for the next write (then cleared).
  String? failNextWrite;

  /// When true, writes are recorded but never finish (no server reply).
  bool hangWrites = false;

  Future<void> _maybeHang() =>
      hangWrites ? Completer<void>().future : Future<void>.value();

  StreamController<UserDocSnapshot> _stream(String uid) =>
      _streams.putIfAbsent(uid, StreamController<UserDocSnapshot>.broadcast);

  /// Sends a snapshot as if Firestore did.
  void emit(String uid, {Map<String, Object?>? data, required bool fromCache}) {
    _stream(uid).add(UserDocSnapshot(data: data, fromCache: fromCache));
  }

  void emitError(String uid, String code) {
    _stream(uid).addError(ServiceException(ServiceSource.firestore, code));
  }

  void _emitServer(String uid) => emit(uid, data: users[uid], fromCache: false);

  @override
  Stream<UserDocSnapshot> watchUser(String uid) {
    if (!emitInitialFromServer) return _stream(uid).stream;
    return currentThenChanges(
      () => UserDocSnapshot(data: users[uid], fromCache: false),
      _stream(uid).stream,
    );
  }

  void _maybeFail() {
    final String? code = failNextWrite;
    if (code == null) return;
    failNextWrite = null;
    throw ServiceException(ServiceSource.firestore, code);
  }

  void _addConsent(String uid, String version, Map<String, Object?> consent) {
    final versions = consents.putIfAbsent(uid, () => {});
    if (versions.containsKey(version)) {
      throw const ServiceException(
        ServiceSource.firestore,
        'permission-denied',
      );
    }
    versions[version] = {...consent, 'acceptedAt': DateTime.now()};
  }

  @override
  Future<void> createUserWithConsent({
    required String uid,
    required String version,
    required Map<String, Object?> user,
    required Map<String, Object?> consent,
  }) async {
    writes.add(
      RecordedWrite(
        kind: 'create',
        uid: uid,
        version: version,
        consent: consent,
        user: user,
      ),
    );
    _maybeFail();
    await _maybeHang();
    _addConsent(uid, version, consent);
    users[uid] = {...user, 'createdAt': DateTime.now()};
    _emitServer(uid);
  }

  @override
  Future<void> acceptPolicy({
    required String uid,
    required String version,
    required Map<String, Object?> consent,
    required Map<String, Object?> userUpdate,
  }) async {
    writes.add(
      RecordedWrite(
        kind: 'acceptPolicy',
        uid: uid,
        version: version,
        consent: consent,
        userUpdate: userUpdate,
      ),
    );
    _maybeFail();
    await _maybeHang();
    _addConsent(uid, version, consent);
    users[uid] = {...?users[uid], ...userUpdate};
    _emitServer(uid);
  }

  /// Fields removed by the last [updateUser] (M10).
  Set<String> lastRemoved = const {};

  @override
  Future<void> updateUser(
    String uid,
    Map<String, Object?> fields, {
    Set<String> remove = const {},
  }) async {
    writes.add(
      RecordedWrite(
        kind: 'update',
        uid: uid,
        version: '',
        consent: const {},
        userUpdate: fields,
      ),
    );
    lastRemoved = remove;
    _maybeFail();
    await _maybeHang();
    final Map<String, Object?> user = {...?users[uid]};
    _apply(user, fields);
    for (final String key in remove) {
      user.remove(key);
    }
    users[uid] = user;
    _emitServer(uid);
  }

  static void _apply(Map<String, Object?> user, Map<String, Object?> fields) {
    fields.forEach((String path, Object? value) {
      final List<String> parts = path.split('.');
      if (parts.length == 2) {
        final Map<String, Object?> inner = {
          ...?(user[parts[0]] as Map<String, Object?>?),
        };
        inner[parts[1]] = value;
        user[parts[0]] = inner;
      } else {
        user[path] = value;
      }
    });
  }

  /// M10 (BR-34): `users/{uid}/consentChanges`, oldest first.
  final Map<String, List<Map<String, Object?>>> consentChanges = {};

  @override
  Future<void> setOptionalConsent({
    required String uid,
    required String key,
    required bool value,
  }) async {
    writes.add(
      RecordedWrite(
        kind: 'consentChange',
        uid: uid,
        version: '',
        consent: {'key': key, 'value': value},
        userUpdate: {'settings.$key': value},
      ),
    );
    _maybeFail();
    await _maybeHang();
    final Map<String, Object?> user = {...?users[uid]};
    _apply(user, {'settings.$key': value});
    users[uid] = user;
    consentChanges.putIfAbsent(uid, () => []).add({
      'key': key,
      'value': value,
      'at': DateTime.now(),
    });
    _emitServer(uid);
  }

  /// M10: true makes [setDeletionRequested] (request) fail as offline, like
  /// a Firestore transaction with no connection.
  bool offlineTransactions = false;

  @override
  Future<void> setDeletionRequested(
    String uid, {
    required bool requested,
  }) async {
    writes.add(
      RecordedWrite(
        kind: requested ? 'requestDeletion' : 'cancelDeletion',
        uid: uid,
        version: '',
        consent: const {},
      ),
    );
    if (requested && offlineTransactions) {
      throw const ServiceException(ServiceSource.firestore, 'unavailable');
    }
    _maybeFail();
    await _maybeHang();
    final Map<String, Object?> user = {...?users[uid]};
    if (requested) {
      user['deletionRequestedAt'] = DateTime.now();
    } else {
      user.remove('deletionRequestedAt');
    }
    users[uid] = user;
    _emitServer(uid);
  }

  @override
  Future<DateTime?> consentAcceptedAt(String uid, String version) async =>
      consents[uid]?[version]?['acceptedAt'] as DateTime?;
}
