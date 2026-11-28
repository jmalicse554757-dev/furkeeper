import 'package:furkeeper/data/services/service_exception.dart';

/// Why a pet action failed. Each one has the text to show.
enum PetError {
  notSignedIn,

  /// BR-07.
  limitReached,

  /// BR-10: a passed-away pet is read-only until it's un-marked.
  passedAway,

  /// The Rules said no (permission-denied).
  notAllowed,
  offline,

  /// Not confirmed in time and not saved on the phone either.
  timeout,

  /// The photo file couldn't be saved or removed on this phone.
  photoFailed,
  unknown;

  String get message => switch (this) {
    notSignedIn => 'Please log in again.',
    limitReached => 'You can have up to 20 pets, including pets in the memorial.',
    passedAway =>
      'This pet is in the memorial. Remove it from the memorial first to '
          'make changes.',
    notAllowed => "Couldn't save this change. Please try again.",
    offline => "You're offline. Check your connection and try again.",
    timeout => 'This is taking too long. Check your connection and try again.',
    photoFailed => "Couldn't save the photo. Please try again.",
    unknown => 'Something went wrong. Please try again.',
  };
}

/// What the pet repository puts inside `Result.error`.
class PetException implements Exception {
  const PetException(this.error);

  final PetError error;

  @override
  String toString() => 'PetException(${error.name})';
}

/// Maps a Firestore failure to a [PetException].
PetException petExceptionFor(ServiceException error) =>
    PetException(switch (error.code) {
      'permission-denied' => PetError.notAllowed,
      'unavailable' => PetError.offline,
      _ => PetError.unknown,
    });
