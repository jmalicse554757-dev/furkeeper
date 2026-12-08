import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:flutter/painting.dart' show EdgeInsets;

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

/// The zoom a tap on [g] goes to (from [zoom], on a map [view] big with
/// [padding] hidden under the strip and the sheet): at least one step in
/// and enough for its pins to split ([pinClusterRadius] apart); closer
/// still when the whole group (with half a pin around) fits in the visible
/// band. Never past [pinClusterMaxZoom].
double groupZoom(
  PinGroup g, {
  required double zoom,
  required Size view,
  required EdgeInsets padding,
  Crs crs = const Epsg3857(),
}) {
  final List<Offset> at = [
    for (final LatLng p in g.points) crs.latLngToOffset(p, zoom),
  ];
  double minX = double.infinity, minY = double.infinity;
  double maxX = -double.infinity, maxY = -double.infinity;
  for (final Offset o in at) {
    minX = math.min(minX, o.dx);
    maxX = math.max(maxX, o.dx);
    minY = math.min(minY, o.dy);
    maxY = math.max(maxY, o.dy);
  }
  final double w = maxX - minX;
  final double h = maxY - minY;
  final double spread = math.sqrt(w * w + h * h);
  // Each zoom step doubles distances on screen.
  double log2(double x) => math.log(x) / math.ln2;
  final double split = spread <= 0
      ? pinClusterMaxZoom
      : zoom + log2((pinClusterRadius + 8) / spread);
  const double pin = 28; // half a pin plus a little air, each side
  final double bandW = view.width - padding.horizontal - 2 * pin;
  final double bandH = view.height - padding.vertical - 2 * pin;
  final double fit = math.min(
    w <= 0 || bandW <= 0 ? pinClusterMaxZoom : zoom + log2(bandW / w),
    h <= 0 || bandH <= 0 ? pinClusterMaxZoom : zoom + log2(bandH / h),
  );
  // As close as the band allows, but always enough to split the group
  // (on a very short band a tall group can then reach past its edges).
  final double target = math.max(zoom + 1, math.max(split, fit));
  return math.min(target, pinClusterMaxZoom);
}
