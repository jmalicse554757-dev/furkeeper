import 'package:google_sign_in/google_sign_in.dart';

import 'package:furkeeper/data/services/service_exception.dart';

/// Google sign-in (google_sign_in 7.x), behind an interface.
/// Only the ID token leaves this class; no extra scopes are requested.
abstract interface class GoogleSignInService {
  /// Call once at app start.
  Future<void> initialize();

  /// Shows the Google account picker and returns the ID token.
  /// Throws [ServiceException] with the GoogleSignInExceptionCode name,
  /// for example `canceled`.
  Future<String> authenticate();

  Future<void> signOut();
}

class GoogleSignInPluginService implements GoogleSignInService {
  GoogleSignInPluginService(this._googleSignIn);

  final GoogleSignIn _googleSignIn;
  Future<void>? _initialized;

  @override
  Future<void> initialize() {
    // No serverClientId: on Android the plugin reads default_web_client_id,
    // generated from google-services.json (Decisions Log 2026-11-13).
    return _initialized ??= _googleSignIn.initialize();
  }

  @override
  Future<String> authenticate() async {
    await initialize();
    try {
      final GoogleSignInAccount account = await _googleSignIn.authenticate();
      final String? idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const ServiceException(ServiceSource.google, 'no-id-token');
      }
      return idToken;
    } on GoogleSignInException catch (error) {
      throw ServiceException(ServiceSource.google, error.code.name);
    }
  }

  @override
  Future<void> signOut() async {
    await initialize();
    try {
      await _googleSignIn.signOut();
    } on GoogleSignInException catch (error) {
      throw ServiceException(ServiceSource.google, error.code.name);
    }
  }
}
