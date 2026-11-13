import 'package:freezed_annotation/freezed_annotation.dart';

part 'user_settings.freezed.dart';

/// `users/{uid}.settings`. Field names match the Rules exactly
/// (remindAt, quietFrom, quietTo, buddy, tips, crash).
@freezed
abstract class UserSettings with _$UserSettings {
  const factory UserSettings({
    /// BR-17: reminder time, "HH:MM".
    @Default('08:00') String remindAt,

    /// BR-18: quiet hours, "HH:MM".
    @Default('22:00') String quietFrom,
    @Default('07:00') String quietTo,

    /// BR-27: mochi, kiki, bun, pip, shelly or none.
    @Default('mochi') String buddy,

    /// BR-34: optional consents. Off until the user turns them on.
    @Default(false) bool tips,
    @Default(false) bool crash,
  }) = _UserSettings;
}
