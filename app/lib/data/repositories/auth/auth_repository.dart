import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/utils/result.dart';

/// The single source of truth for who is signed in.
/// Errors come back as `Result.error(AuthException(...))`.
abstract class AuthRepository {
  Stream<AppUser?> watchUser();

  AppUser? get currentUser;

  /// Called only from the Consent screen's Create account (BR-02), so no
  /// account exists before consent. In order: create the Auth account, set
  /// its display name, save consent + profile in one batch, send the
  /// verification email.
  ///
  /// If the batch fails the user stays signed in (session: needsConsent)
  /// and the Consent screen retries with [completeProfile], never with a
  /// second sign-up.
  Future<Result<void>> signUpWithEmail({
    required String name,
    required String email,
    required String password,
    required bool terms,
    required bool dataProcessing,
  });

  /// Consent + profile for the signed-in user who has none yet: a new
  /// Google user, or a retry after a failed sign-up batch.
  /// Name: [draftName] → Auth displayName → email part (then the name rule).
  Future<Result<void>> completeProfile({
    String? draftName,
    required bool terms,
    required bool dataProcessing,
  });

  Future<Result<void>> signInWithEmail({
    required String email,
    required String password,
  });

  /// A new Google user ends up signed in without a profile (needsConsent).
  Future<Result<void>> signInWithGoogle();

  Future<Result<void>> sendPasswordReset(String email);

  /// Sends the verification email again to the signed-in user (BR-04).
  Future<Result<void>> resendVerificationEmail();

  /// Refreshes the user, for example after they verify their email (BR-04).
  Future<Result<AppUser?>> reloadUser();

  /// Signs out of Google and Firebase.
  Future<Result<void>> signOut();
}
