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
  }) = _AppUser;
}
