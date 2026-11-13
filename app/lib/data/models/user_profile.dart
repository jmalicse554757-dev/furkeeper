import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:furkeeper/data/models/user_settings.dart';

part 'user_profile.freezed.dart';

/// `users/{uid}`. No generated toString: it holds the name and email
/// (Master Plan 15.7).
@Freezed(toStringOverride: false)
abstract class UserProfile with _$UserProfile {
  const factory UserProfile({
    required String name,
    required String email,

    /// Null only while a new doc's server time is still pending.
    DateTime? createdAt,
    required String policyVersion,
    @Default(UserSettings()) UserSettings settings,
  }) = _UserProfile;
}
