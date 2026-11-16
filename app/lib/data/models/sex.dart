/// A pet's sex (optional on the form).
enum Sex {
  male('male', 'Male'),
  female('female', 'Female');

  const Sex(this.wire, this.label);

  /// The value stored in Firestore (the Rules list).
  final String wire;

  /// The text shown in the app.
  final String label;

  /// The sex for a stored [value], or null when it's missing or unknown.
  static Sex? fromWire(Object? value) {
    for (final Sex sex in values) {
      if (sex.wire == value) return sex;
    }
    return null;
  }
}
