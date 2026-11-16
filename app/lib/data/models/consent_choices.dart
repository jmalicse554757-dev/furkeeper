import 'package:freezed_annotation/freezed_annotation.dart';

part 'consent_choices.freezed.dart';

/// The ticks saved in `users/{uid}/consents/{version}` (BR-02, BR-34).
///
/// The Consent screen only shows the 2 required boxes. The repository fills
/// [crash] and [tips]: false at sign-up, the current settings for a new
/// policy version (BR-05).
@freezed
abstract class ConsentChoices with _$ConsentChoices {
  const factory ConsentChoices({
    required bool terms,
    required bool dataProcessing,
    required bool crash,
    required bool tips,
  }) = _ConsentChoices;
}
