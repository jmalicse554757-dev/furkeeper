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

    /// BR-07 pet counter from the user doc (missing = 0). From the cache it
    /// tells "no pets" apart from "not loaded yet" when offline.
    @Default(0) int petCount,
  }) = _UserProfile;
}
