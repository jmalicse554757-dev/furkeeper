import 'package:furkeeper/data/models/consent_choices.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/models/user_settings.dart';

/// Field names, exactly as in firebase/firestore.rules.
abstract final class UserFields {
  static const String name = 'name';
  static const String email = 'email';
  static const String createdAt = 'createdAt'; // added by the service
  static const String policyVersion = 'policyVersion';
  static const String settings = 'settings';

  /// BR-07 pet counter (missing = 0). Never in a new user doc; changed only
  /// by the pet repository's add/delete batches, together with [lastPetId].
  static const String petCount = 'petCount';
  static const String lastPetId = 'lastPetId';

  /// M10 Edit profile (MP 11): optional, removed when cleared.
  static const String phone = 'phone';
  static const String city = 'city';

  /// BR-36: set by Delete account, cleared on sign-in in the grace period.
  /// Never in a new user doc.
  static const String deletionRequestedAt = 'deletionRequestedAt';
}

abstract final class SettingsFields {
  static const String remindAt = 'remindAt';
  static const String quietFrom = 'quietFrom';
  static const String quietTo = 'quietTo';
  static const String buddy = 'buddy';
  static const String tips = 'tips';
  static const String crash = 'crash';
}

abstract final class ConsentFields {
  static const String terms = 'terms';
  static const String dataProcessing = 'dataProcessing';
  static const String crash = 'crash';
  static const String tips = 'tips';
  static const String acceptedAt = 'acceptedAt'; // added by the service
}

Map<String, Object?> settingsToMap(UserSettings settings) => {
  SettingsFields.remindAt: settings.remindAt,
  SettingsFields.quietFrom: settings.quietFrom,
  SettingsFields.quietTo: settings.quietTo,
  SettingsFields.buddy: settings.buddy,
  SettingsFields.tips: settings.tips,
  SettingsFields.crash: settings.crash,
};

Map<String, Object?> consentToMap(ConsentChoices choices) => {
  ConsentFields.terms: choices.terms,
  ConsentFields.dataProcessing: choices.dataProcessing,
  ConsentFields.crash: choices.crash,
  ConsentFields.tips: choices.tips,
};

/// The client-written part of a new user doc (createdAt comes from the
/// service as a server timestamp).
Map<String, Object?> newUserToMap({
  required String name,
  required String email,
  required String policyVersion,
  required UserSettings settings,
}) => {
  UserFields.name: name,
  UserFields.email: email,
  UserFields.policyVersion: policyVersion,
  UserFields.settings: settingsToMap(settings),
};

UserSettings settingsFromMap(Object? raw) {
  const UserSettings defaults = UserSettings();
  if (raw is! Map) return defaults;
  T read<T>(String key, T fallback) {
    final Object? value = raw[key];
    return value is T ? value : fallback;
  }

  return UserSettings(
    remindAt: read(SettingsFields.remindAt, defaults.remindAt),
    quietFrom: read(SettingsFields.quietFrom, defaults.quietFrom),
    quietTo: read(SettingsFields.quietTo, defaults.quietTo),
    buddy: read(SettingsFields.buddy, defaults.buddy),
    tips: read(SettingsFields.tips, defaults.tips),
    crash: read(SettingsFields.crash, defaults.crash),
  );
}

/// Reads a user doc. Missing or wrong-typed fields get safe defaults; an
/// empty policyVersion means "consent again" (BR-05).
UserProfile profileFromMap(Map<String, Object?> data) {
  final Object? createdAt = data[UserFields.createdAt];
  return UserProfile(
    name: data[UserFields.name] as String? ?? '',
    email: data[UserFields.email] as String? ?? '',
    createdAt: createdAt is DateTime ? createdAt : null,
    policyVersion: data[UserFields.policyVersion] as String? ?? '',
    settings: settingsFromMap(data[UserFields.settings]),
    petCount: switch (data[UserFields.petCount]) {
      final num n => n.toInt(),
      _ => 0,
    },
    phone: _optionalText(data[UserFields.phone]),
    city: _optionalText(data[UserFields.city]),
    deletionRequestedAt: switch (data[UserFields.deletionRequestedAt]) {
      final DateTime at => at,
      _ => null,
    },
  );
}

String? _optionalText(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

/// BR-34 optional consents with a switch on Privacy and your data (28).
/// Required consents have no switch (only Delete account removes them).
enum OptionalConsent {
  crash(SettingsFields.crash),
  tips(SettingsFields.tips);

  const OptionalConsent(this.wire);

  /// The settings key and the consentChanges `key` value.
  final String wire;
}

abstract final class ConsentChangeFields {
  static const String key = 'key';
  static const String value = 'value';
  static const String at = 'at'; // added by the service
}
