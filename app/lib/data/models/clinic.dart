import 'package:freezed_annotation/freezed_annotation.dart';

part 'clinic.freezed.dart';

/// Vet clinic or pet shop (Master Plan 11, `clinics/{clinicId}`).
enum ClinicKind {
  vet('vet', 'Veterinary clinic'),
  petshop('petshop', 'Pet shop');

  const ClinicKind(this.wire, this.label);

  final String wire;
  final String label;

  static ClinicKind? fromWire(Object? v) {
    for (final ClinicKind k in values) {
      if (k.wire == v) return k;
    }
    return null;
  }
}

/// Where the clinic's data comes from (BR-21, BR-45).
enum ClinicSource {
  /// OpenStreetMap export: "hours not checked", "© OpenStreetMap
  /// contributors".
  osm('osm'),

  /// Loaded by the admin script from the outreach tracker.
  admin('admin');

  const ClinicSource(this.wire);

  final String wire;

  static ClinicSource fromWire(Object? v) =>
      v == 'admin' ? ClinicSource.admin : ClinicSource.osm;
}

/// One clinic or pet shop. Missing fields are null and hidden in the app.
@freezed
abstract class Clinic with _$Clinic {
  const factory Clinic({
    required String id,
    required String name,
    required ClinicKind kind,
    required ClinicSource source,
    required double lat,
    required double lng,
    String? address,
    String? landmark,

    /// The business phone only (BR-45).
    String? phone,
    String? hours,
    @Default(false) bool open247,

    /// Pet species they treat (the Species wire names).
    @Default([]) List<String> species,

    /// Confirmed by FurKeeper (BR-21, BR-45).
    @Default(false) bool verified,
    DateTime? lastChecked,

    /// The OpenStreetMap element it came from, like `n123` (node), `w45`
    /// (way) or `r6` (relation). Kept on verified clinics that replaced an
    /// OSM entry.
    String? osmId,
  }) = _Clinic;

  const Clinic._();

  static const Set<String> exoticSpecies = {
    'rabbit',
    'bird',
    'hamster',
    'reptile',
  };

  /// Treats rabbits, birds, hamsters or reptiles (the Exotics filter).
  bool get treatsExotics => species.any(exoticSpecies.contains);

  /// The element's page on openstreetmap.org, or null without a valid
  /// [osmId].
  Uri? get osmUrl {
    final RegExpMatch? m = RegExp(r'^([nwr])([1-9][0-9]{0,15})$')
        .firstMatch(osmId ?? '');
    if (m == null) return null;
    final String type = switch (m[1]) {
      'n' => 'node',
      'w' => 'way',
      _ => 'relation',
    };
    return Uri.https('www.openstreetmap.org', '/$type/${m[2]}');
  }

  /// BR-21: verified info not re-checked in 6 months.
  bool mayBeOutdated(DateTime now) {
    if (!verified) return false;
    final DateTime? checked = lastChecked;
    if (checked == null) return true;
    return now.difference(checked).inDays > 183;
  }
}

/// A clinic and how far it is from the search centre.
class ClinicHit {
  const ClinicHit(this.clinic, this.distanceKm);

  final Clinic clinic;
  final double distanceKm;
}
