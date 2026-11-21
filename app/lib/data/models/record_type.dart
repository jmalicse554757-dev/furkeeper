/// Which Pet details tab a record shows in.
enum RecordTab { care, meds, visits, weight }

/// The 7 record types of M4 (prototype v2 page 10, chip order).
enum RecordType {
  vaccine('vaccine', 'Vaccine', RecordTab.care),
  deworming('deworming', 'Deworming', RecordTab.care),
  fleaTick('flea_tick', 'Flea and tick', RecordTab.care),
  heartworm('heartworm', 'Heartworm', RecordTab.care),
  medication('medication', 'Medication', RecordTab.meds),
  vetVisit('vet_visit', 'Vet visit', RecordTab.visits),
  weight('weight', 'Weight', RecordTab.weight);

  const RecordType(this.wire, this.label, this.tab);

  /// The value stored in Firestore (the Rules list).
  final String wire;

  /// The text shown in the app.
  final String label;
  final RecordTab tab;

  static RecordType? fromWire(Object? value) {
    for (final RecordType type in values) {
      if (type.wire == value) return type;
    }
    return null;
  }
}
