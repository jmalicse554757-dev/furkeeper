import 'package:firebase_auth/firebase_auth.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/services/service_exception.dart';

/// Firebase Auth, behind an interface so repositories can use a fake.
/// No logic here. Every failure is a [ServiceException] with the
/// FirebaseAuthException code.
abstract interface class AuthService {
  /// Sign-in, sign-out, token and profile changes (incl. after [reload]).
  Stream<AppUser?> userChanges();

  AppUser? get currentUser;

  Future<AppUser> createUserWithEmailAndPassword(String email, String password);

  Future<AppUser> signInWithEmailAndPassword(String email, String password);

  /// Signs in to Firebase with a Google ID token only (no access token).
  Future<AppUser> signInWithGoogleIdToken(String idToken);

  Future<void> updateDisplayName(String name);

  Future<void> sendEmailVerification();

  Future<void> sendPasswordResetEmail(String email);

  /// Refreshes the user, for example to read a new `emailVerified`.
  Future<AppUser?> reload();

  Future<void> signOut();

  /// M10 (15.4 #4): when the current ID token's sign-in happened
  /// (`auth_time`, the value the Rules check). Null when signed out.
  Future<DateTime?> authTime();

  /// M10: a new ID token now, so the Rules see a changed email at once.
  Future<void> refreshToken();

  /// M10 re-login with the account's email + [password].
  Future<void> reauthenticateWithPassword(String password);

  /// M10 re-login with a Google ID token.
  Future<void> reauthenticateWithGoogleIdToken(String idToken);

  /// M10 Change password (needs a recent sign-in).
  Future<void> updatePassword(String newPassword);

  /// M10 Change email: Firebase sends a link to [newEmail]; the email
  /// changes only after it's opened (needs a recent sign-in).
  Future<void> verifyBeforeUpdateEmail(String newEmail);
}

class FirebaseAuthService implements AuthService {
  FirebaseAuthService(this._auth);

  final FirebaseAuth _auth;

  static AppUser? _toAppUser(User? user) {
    if (user == null) return null;
    return AppUser(
      uid: user.uid,
      email: user.email,
      displayName: user.displayName,
      emailVerified: user.emailVerified,
      providerIds: [for (final UserInfo p in user.providerData) p.providerId],
    );
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseAuthException catch (error) {
      throw ServiceException(ServiceSource.auth, error.code);
    }
  }

  User _requireUser() {
    final User? user = _auth.currentUser;
    if (user == null) {
      throw const ServiceException(ServiceSource.auth, 'no-current-user');
    }
    return user;
  }

  @override
  Stream<AppUser?> userChanges() => _auth.userChanges().map(_toAppUser);

  @override
  AppUser? get currentUser => _toAppUser(_auth.currentUser);

  @override
  Future<AppUser> createUserWithEmailAndPassword(
    String email,
    String password,
  ) => _guard(() async {
    final UserCredential credential = await _auth
        .createUserWithEmailAndPassword(email: email, password: password);
    return _toAppUser(credential.user)!;
  });

  @override
  Future<AppUser> signInWithEmailAndPassword(String email, String password) =>
      _guard(() async {
        final UserCredential credential = await _auth
            .signInWithEmailAndPassword(email: email, password: password);
        return _toAppUser(credential.user)!;
      });

  @override
  Future<AppUser> signInWithGoogleIdToken(String idToken) => _guard(() async {
    final UserCredential credential = await _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
    return _toAppUser(credential.user)!;
  });

  @override
  Future<void> updateDisplayName(String name) =>
      _guard(() => _requireUser().updateDisplayName(name));

  @override
  Future<void> sendEmailVerification() =>
      _guard(() => _requireUser().sendEmailVerification());

  @override
  Future<void> sendPasswordResetEmail(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email));

  @override
  Future<AppUser?> reload() => _guard(() async {
    await _auth.currentUser?.reload();
    return _toAppUser(_auth.currentUser);
  });

  @override
  Future<void> signOut() => _guard(_auth.signOut);

  @override
  Future<DateTime?> authTime() => _guard(() async {
    final User? user = _auth.currentUser;
    if (user == null) return null;
    return (await user.getIdTokenResult()).authTime;
  });

  @override
  Future<void> refreshToken() =>
      _guard(() => _requireUser().getIdToken(true));

  @override
  Future<void> reauthenticateWithPassword(String password) => _guard(() async {
    final User user = _requireUser();
    final String? email = user.email;
    if (email == null) {
      throw const ServiceException(ServiceSource.auth, 'no-current-user');
    }
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );
  });

  @override
  Future<void> reauthenticateWithGoogleIdToken(String idToken) =>
      _guard(() async {
        await _requireUser().reauthenticateWithCredential(
          GoogleAuthProvider.credential(idToken: idToken),
        );
      });

  @override
  Future<void> updatePassword(String newPassword) =>
      _guard(() => _requireUser().updatePassword(newPassword));

  @override
  Future<void> verifyBeforeUpdateEmail(String newEmail) =>
      _guard(() => _requireUser().verifyBeforeUpdateEmail(newEmail));
}
