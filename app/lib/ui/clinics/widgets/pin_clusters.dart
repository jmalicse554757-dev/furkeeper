import 'dart:ui' show Offset;

import 'package:flutter_map/flutter_map.dart' show Crs, Epsg3857;
import 'package:latlong2/latlong.dart';

import 'package:furkeeper/data/models/clinic.dart';

/// Pins closer than this on screen (dp) share one circle with the count.
const double pinClusterRadius = 48;

/// At this zoom (the map's most) pins are never grouped: zooming can't
/// split them any more, so each stays tappable (the list has them too).
const double pinClusterMaxZoom = 18;

/// One map marker: a single clinic, or several close ones (a count circle).
class PinGroup {
  PinGroup(this.hits) : assert(hits.isNotEmpty);

  /// Nearest first (the order of the list they came from).
  final List<ClinicHit> hits;

  bool get single => hits.length == 1;

  /// Where the marker goes: the middle of its clinics.
  LatLng get centre {
    if (single) return LatLng(hits.first.clinic.lat, hits.first.clinic.lng);
    double lat = 0;
    double lng = 0;
    for (final ClinicHit h in hits) {
      lat += h.clinic.lat;
      lng += h.clinic.lng;
    }
    return LatLng(lat / hits.length, lng / hits.length);
  }

  /// What a tap zooms to fit.
  List<LatLng> get points => [
    for (final ClinicHit h in hits) LatLng(h.clinic.lat, h.clinic.lng),
  ];
}

/// Groups [hits] for the map at [zoom]: in list order, each clinic not yet
/// grouped starts a group, and every later one less than [radius] dp from
/// it on screen joins. Panning doesn't change the result (only zoom does).
List<PinGroup> groupPins(
  List<ClinicHit> hits,
  double zoom, {
  double radius = pinClusterRadius,
  Crs crs = const Epsg3857(),
}) {
  if (zoom >= pinClusterMaxZoom) {
    return [
      for (final ClinicHit h in hits) PinGroup([h]),
    ];
  }
  final List<Offset> at = [
    for (final ClinicHit h in hits)
      crs.latLngToOffset(LatLng(h.clinic.lat, h.clinic.lng), zoom),
  ];
  final List<bool> taken = List<bool>.filled(hits.length, false);
  final List<PinGroup> out = [];
  for (int i = 0; i < hits.length; i++) {
    if (taken[i]) continue;
    taken[i] = true;
    final List<ClinicHit> members = [hits[i]];
    for (int j = i + 1; j < hits.length; j++) {
      if (!taken[j] && (at[j] - at[i]).distance < radius) {
        taken[j] = true;
        members.add(hits[j]);
      }
    }
    out.add(PinGroup(members));
  }
  return out;
}
