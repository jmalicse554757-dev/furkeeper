/// The species list of BR-08, in the order of the Add pet chips.
enum Species {
  dog('dog', 'Dog'),
  cat('cat', 'Cat'),
  rabbit('rabbit', 'Rabbit'),
  bird('bird', 'Bird'),
  hamster('hamster', 'Hamster'),
  reptile('reptile', 'Reptile'),
  other('other', 'Other');

  const Species(this.wire, this.label);

  /// The value stored in Firestore (the Rules list).
  final String wire;

  /// The text shown in the app.
  final String label;

  /// The species for a stored [value], or null when it isn't on the list.
  static Species? fromWire(Object? value) {
    for (final Species species in values) {
      if (species.wire == value) return species;
    }
    return null;
  }
}
