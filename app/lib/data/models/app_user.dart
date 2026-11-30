import 'package:freezed_annotation/freezed_annotation.dart';

part 'app_user.freezed.dart';

/// The signed-in Firebase Auth user, without Firebase types.
///
/// No generated toString, so an accidental print never shows the email
/// (Master Plan 15.7).
@Freezed(toStringOverride: false)
abstract class AppUser with _$AppUser {
  const factory AppUser({
    required String uid,
    String? email,
    String? displayName,
    @Default(false) bool emailVerified,

    /// Sign-in methods: "password", "google.com" (M10: Google-only accounts
    /// can't change the email or password in the app).
    @Default(<String>[]) List<String> providerIds,
  }) = _AppUser;
}

/// Ways the user can sign in, read from [AppUser.providerIds].
extension AppUserProviders on AppUser {
  bool get hasPassword => providerIds.contains('password');

  /// Google only (no password): email "Managed by Google", no Change
  /// password row, re-login goes through Google.
  bool get googleOnly => !hasPassword && providerIds.contains('google.com');
}
