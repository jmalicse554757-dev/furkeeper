import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository.dart';
import 'package:furkeeper/data/repositories/location/location_repository.dart';
import 'package:furkeeper/data/services/location_service.dart';
import 'package:furkeeper/utils/ph_places.dart';
import 'package:furkeeper/utils/result.dart';

/// The filter chips (prototype v2 page 11; pet shops added in M6).
enum ClinicFilter {
  all('All'),
  open247('Open 24/7'),
  exotics('Exotics'),
  petShops('Pet shops');

  const ClinicFilter(this.label);

  final String label;
}

/// Vet map (screen 9): where the search is centred, the nearby clinics,
/// filters, search text and SOS (BR-21–23).
class VetMapViewModel extends ChangeNotifier {
  VetMapViewModel({required this._clinics, required this._location});

  final ClinicRepository _clinics;
  final LocationRepository _location;

  // The centre: the phone's location (never saved, BR-23) or a place.
  double _lat = defaultPlace.lat;
  double _lng = defaultPlace.lng;
  String _centreLabel = defaultPlace.label;
  bool _nearMe = false;

  bool _loading = true;
  ClinicException? _error;
  List<ClinicHit> _hits = const [];
  ClinicFilter _filter = ClinicFilter.all;
  String _query = '';
  bool _sos = false;
  String? _message;
  bool _askExplainer = false;
  bool _started = false;
  bool _disposed = false;

  double get lat => _lat;
  double get lng => _lng;
  bool get nearMe => _nearMe;

  /// "Near you" or "Talomo, Davao City".
  String get centreLabel => _nearMe ? 'Near you' : _centreLabel;

  bool get loading => _loading;
  ClinicException? get error => _error;
  ClinicFilter get filter => _filter;
  String get query => _query;

  /// BR-22: SOS mode (Open 24/7 on, verified first).
  bool get sos => _sos;

  /// A one-time note for a snackbar (location off, denied...).
  String? takeMessage() {
    final String? m = _message;
    _message = null;
    return m;
  }

  /// True once: the screen should open Allow location (16).
  bool takeExplainerRequest() {
    final bool ask = _askExplainer;
    _askExplainer = false;
    return ask;
  }

  /// First open: use the location when allowed; otherwise ask once with
  /// screen 16; after that, the place list (Davao City by default).
  Future<void> start() async {
    if (_started) return;
    _started = true;
    final LocationAccess access = await _location.access();
    if (_disposed) return;
    if (access == LocationAccess.granted && await _useCurrent()) return;
    if (!await _location.explainerShown()) {
      _askExplainer = true;
      notifyListeners();
    }
    await _search();
  }

  /// After screen 16 closed: use the location if it's now allowed.
  Future<void> afterExplainer() async {
    if (await _location.access() == LocationAccess.granted &&
        await _useCurrent()) {
      return;
    }
    await _search();
  }

  Future<bool> _useCurrent() async {
    final (double, double)? here = await _location.current();
    if (_disposed || here == null) return false;
    _lat = here.$1;
    _lng = here.$2;
    _nearMe = true;
    await _search();
    return true;
  }

  /// The "Use my location" button.
  Future<void> useMyLocation() async {
    LocationAccess access = await _location.access();
    if (access == LocationAccess.denied) access = await _location.request();
    if (_disposed) return;
    switch (access) {
      case LocationAccess.granted:
        if (!await _useCurrent()) {
          _message = "Couldn't find your location. Pick your area instead.";
          notifyListeners();
        }
      case LocationAccess.serviceOff:
        _message =
            'Location is off on this phone. Turn it on, or pick your '
            'area.';
        notifyListeners();
      case LocationAccess.deniedForever:
        _message =
            'Location is blocked for FurKeeper. You can allow it in '
            'Settings, or pick your area.';
        notifyListeners();
      case LocationAccess.denied:
        _message = 'No problem. Pick your area instead.';
        notifyListeners();
    }
  }

  Future<void> openLocationSettings() => _location.openSettings();

  /// A place from the bundled list (no geocoding, never Nominatim).
  Future<void> choosePlace(PhPlace place) async {
    _lat = place.lat;
    _lng = place.lng;
    _centreLabel = place.label;
    _nearMe = false;
    await _search();
  }

  Future<void> retry() => _search();

  Future<void> _search() async {
    _loading = true;
    _error = null;
    notifyListeners();
    final Result<List<ClinicHit>> result = await _clinics.nearby(_lat, _lng);
    if (_disposed) return;
    _loading = false;
    switch (result) {
      case Ok(:final List<ClinicHit> value):
        _hits = value;
      case Error(:final Object error):
        _error = error is ClinicException
            ? error
            : const ClinicException(ClinicError.unknown);
    }
    notifyListeners();
  }

  void setFilter(ClinicFilter value) {
    _filter = value;
    if (value != ClinicFilter.open247) _sos = false;
    notifyListeners();
  }

  void setQuery(String value) {
    _query = value;
    notifyListeners();
  }

  void clearFilters() {
    _filter = ClinicFilter.all;
    _query = '';
    _sos = false;
    notifyListeners();
  }

  /// BR-22: SOS opens the map with Open 24/7 on, sorted by distance
  /// (verified clinics first).
  void applySos() {
    _sos = true;
    _filter = ClinicFilter.open247;
    notifyListeners();
  }

  /// What the list and the markers show.
  List<ClinicHit> get visible {
    final String q = _query.trim().toLowerCase();
    final List<ClinicHit> out = [
      for (final ClinicHit h in _hits)
        if (_matches(h.clinic) &&
            (q.isEmpty || h.clinic.name.toLowerCase().contains(q)))
          h,
    ];
    if (_sos) {
      out.sort((a, b) {
        if (a.clinic.verified != b.clinic.verified) {
          return a.clinic.verified ? -1 : 1;
        }
        return a.distanceKm.compareTo(b.distanceKm);
      });
    }
    return out;
  }

  bool _matches(Clinic c) => switch (_filter) {
    ClinicFilter.all => true,
    ClinicFilter.open247 => c.open247,
    ClinicFilter.exotics => c.treatsExotics,
    ClinicFilter.petShops => c.kind == ClinicKind.petshop,
  };

  /// "Nearby vets" / "Pet shops nearby".
  String get listTitle =>
      _filter == ClinicFilter.petShops ? 'Pet shops nearby' : 'Nearby vets';

  /// "3 clinics" / "1 clinic" / "2 shops".
  String get countText {
    final int n = visible.length;
    final String noun = _filter == ClinicFilter.petShops ? 'shop' : 'clinic';
    return '$n $noun${n == 1 ? '' : 's'}';
  }

  /// The No clinics found (18) line for the current filters.
  String get emptyText {
    if (_hits.isEmpty) {
      return 'No vets or pet shops found within 10 km of '
          '${_nearMe ? 'you' : _centreLabel} yet. Try another area.';
    }
    return switch (_filter) {
      ClinicFilter.open247 =>
        'No 24/7 clinic near you yet. '
            'Try removing a filter.',
      ClinicFilter.exotics =>
        'No clinic for exotic pets near you yet. '
            'Try removing a filter.',
      ClinicFilter.petShops =>
        'No pet shop near you yet. '
            'Try removing a filter.',
      ClinicFilter.all =>
        'Nothing matches "${_query.trim()}". '
            'Try another name.',
    };
  }

  /// What "Search Google Maps for …" looks up (M8): the search text when it
  /// found nothing, or vets/pet shops in the area when there are none at
  /// all. Null otherwise (filters only: Clear filters is the fix).
  String? get googleMapsQuery {
    if (_loading || _error != null || visible.isNotEmpty) return null;
    final String q = _query.trim();
    if (q.isNotEmpty) return q;
    if (_hits.isNotEmpty) return null;
    final String what = _filter == ClinicFilter.petShops
        ? 'pet shop'
        : 'veterinary clinic';
    return _nearMe ? '$what near me' : '$what $_centreLabel';
  }

  /// Opens Google Maps' own search (no data is read back; never scraped).
  Uri? get googleMapsSearchUrl {
    final String? q = googleMapsQuery;
    if (q == null) return null;
    return Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': q,
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
