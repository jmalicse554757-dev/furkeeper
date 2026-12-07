import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/services/clinic_firestore_service.dart';
import 'package:furkeeper/data/services/connectivity_service.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/utils/deadline.dart';
import 'package:furkeeper/utils/geohash.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/text_limits.dart';

/// Why a clinic action failed.
enum ClinicError {
  offline,
  timeout,
  notSignedIn,
  notAllowed,
  unknown;

  String get message => switch (this) {
    offline => "You're offline. Check your connection and try again.",
    timeout => 'This is taking too long. Check your connection and try again.',
    notSignedIn => 'Please log in again.',
    notAllowed => "Couldn't send this. Please try again.",
    unknown => 'Something went wrong. Please try again.',
  };
}

class ClinicException implements Exception {
  const ClinicException(this.error);

  final ClinicError error;

  @override
  String toString() => 'ClinicException(${error.name})';
}

/// BR-24 "Report wrong info" reasons (the Rules list).
enum FlagReason {
  wrongPhone('wrong_phone', 'Wrong phone number'),
  wrongHours('wrong_hours', 'Wrong hours or 24/7'),
  wrongLocation('wrong_location', 'Wrong place on the map'),
  closed('closed', 'Closed for good'),
  notAVet('not_a_vet', 'Not a vet or pet shop'),
  other('other', 'Something else');

  const FlagReason(this.wire, this.label);

  final String wire;
  final String label;
}

/// How a wrong-info report went (BR-24, BR-38).
enum FlagSend {
  /// The server has it.
  sent,

  /// Saved on this phone; Firestore sends it when the phone is back online.
  queued,
}

/// Max length of the optional report note (Rules: 200 UTF-16 units).
const int flagNoteLimit = 200;

/// The clinic in a stored doc, or null when it can't be read.
Clinic? clinicFromMap(String id, Map<String, Object?> d) {
  final Object? name = d['name'];
  final ClinicKind? kind = ClinicKind.fromWire(d['kind']);
  final Object? geo = d['geo'];
  if (name is! String || name.isEmpty || kind == null || geo is! Map) {
    return null;
  }
  final Object? point = geo['point'];
  if (point is! Map || point['lat'] is! num || point['lng'] is! num) {
    return null;
  }
  String? text(String key) {
    final Object? v = d[key];
    return v is String && v.trim().isNotEmpty ? v.trim() : null;
  }

  final Object? species = d['species'];
  final Object? checked = d['lastChecked'];
  return Clinic(
    id: id,
    name: name,
    kind: kind,
    source: ClinicSource.fromWire(d['source']),
    lat: (point['lat']! as num).toDouble(),
    lng: (point['lng']! as num).toDouble(),
    address: text('address'),
    landmark: text('landmark'),
    phone: text('phone'),
    hours: text('hours'),
    open247: d['open247'] == true,
    species: species is List ? [...species.whereType<String>()] : const [],
    verified: d['verified'] == true,
    lastChecked: checked is DateTime ? checked : null,
    osmId: text('osmId'),
  );
}

/// Nearby vets and pet shops (M6, Master Plan 12.4).
abstract class ClinicRepository {
  /// Near [lat], [lng] (≤ 4.8 km, see [ClinicRepositoryFirestore.nearKmAt]);
  /// ≤ 10 km when fewer than 3. Nearest first.
  Future<Result<List<ClinicHit>>> nearby(double lat, double lng);

  Future<Result<Clinic?>> clinic(String id);

  /// BR-24: one report per user per clinic (a second one is refused by the
  /// Rules and comes back as already sent). [FlagSend.queued] when it waits
  /// on this phone for the network.
  Future<Result<FlagSend>> reportWrongInfo(
    String clinicId,
    FlagReason reason, {
    String? note,
  });
}

class ClinicRepositoryFirestore implements ClinicRepository {
  ClinicRepositoryFirestore({
    required this._service,
    required this._auth,
    this._connectivity,
    this.limit = const Duration(seconds: 15),
    this.reportWait = const Duration(seconds: 5),
    void Function(String message)? log,
  }) : _log = log ?? _debugLog;

  static void _debugLog(String message) => debugPrint(message);

  final ClinicFirestoreService _service;
  final AuthRepository _auth;
  final ConnectivityService? _connectivity;
  final Duration limit;

  /// Online but slow: after this the report counts as queued (Firestore
  /// keeps it on the phone). Offline doesn't wait at all.
  final Duration reportWait;
  final void Function(String message) _log;

  /// First pass: at most 4.8 km, and never past what the 9 precision-5
  /// cells always cover there (they narrow away from the equator), so no
  /// clinic inside the radius is ever missed (Freebuff F8, MP 12.4).
  /// Fewer than [minResults] → precision 4, ≤ [wideKm].
  static const double nearKm = 4.8;
  static const double wideKm = 10;
  static const int minResults = 3;

  /// The first-pass radius at latitude [lat] (1 % margin).
  static double nearKmAt(double lat) =>
      math.min(nearKm, 0.99 * Geohash.reachKm(lat, 5));

  ClinicException _map(Object error) {
    if (error is TimeoutException) {
      return const ClinicException(ClinicError.timeout);
    }
    if (error is ServiceException) {
      return ClinicException(switch (error.code) {
        'unavailable' => ClinicError.offline,
        'permission-denied' => ClinicError.notAllowed,
        _ => ClinicError.unknown,
      });
    }
    return const ClinicException(ClinicError.unknown);
  }

  Future<List<ClinicHit>> _search(
    double lat,
    double lng,
    int precision,
    double radiusKm,
    Deadline deadline,
  ) async {
    final String centre = Geohash.encode(lat, lng, precision: precision);
    final List<List<PetDoc>> pages = await deadline.run(
      Future.wait([
        for (final String cell in Geohash.withNeighbours(centre))
          _service.byGeohashPrefix(cell),
      ]),
    );
    final Map<String, ClinicHit> hits = {};
    for (final List<PetDoc> page in pages) {
      for (final PetDoc doc in page) {
        final Clinic? c = clinicFromMap(doc.id, doc.data);
        if (c == null) continue;
        final double km = Geohash.distanceKm(lat, lng, c.lat, c.lng);
        if (km <= radiusKm) hits[c.id] = ClinicHit(c, km);
      }
    }
    return hits.values.toList()
      ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
  }

  @override
  Future<Result<List<ClinicHit>>> nearby(double lat, double lng) async {
    final Deadline deadline = Deadline(limit);
    try {
      // Precision 5 ≈ 4.9 km cells; precision 4 ≈ 39 × 20 km.
      List<ClinicHit> hits = await _search(
        lat,
        lng,
        5,
        nearKmAt(lat),
        deadline,
      );
      if (hits.length < minResults) {
        hits = await _search(lat, lng, 4, wideKm, deadline);
      }
      return Result.ok(hits);
    } on Object catch (error) {
      // Never log the location (BR-23).
      _log('Nearby clinics failed (${error.runtimeType})');
      return Result.error(_map(error));
    } finally {
      deadline.cancel();
    }
  }

  @override
  Future<Result<Clinic?>> clinic(String id) async {
    final Deadline deadline = Deadline(limit);
    try {
      final PetDoc? doc = await deadline.run(_service.get(id));
      return Result.ok(doc == null ? null : clinicFromMap(doc.id, doc.data));
    } on Object catch (error) {
      _log('Clinic read failed (${error.runtimeType})');
      return Result.error(_map(error));
    } finally {
      deadline.cancel();
    }
  }

  /// Offline is certain when there's no network at all; unknown → try.
  Future<bool> _offline() async {
    final ConnectivityService? c = _connectivity;
    if (c == null) return false;
    try {
      return !await c.online();
    } on Object {
      return false;
    }
  }

  /// A queued write the server may still refuse later (e.g. a second
  /// report): only the error type is logged.
  void _watchQueued(Future<void> write) {
    write.then<void>(
      (_) {},
      onError: (Object error) =>
          _log('Queued wrong-info report failed (${error.runtimeType})'),
    );
  }

  @override
  Future<Result<FlagSend>> reportWrongInfo(
    String clinicId,
    FlagReason reason, {
    String? note,
  }) async {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const Result.error(ClinicException(ClinicError.notSignedIn));
    }
    final String trimmed = fitUtf16(note?.trim() ?? '', flagNoteLimit).trim();
    final bool offline = await _offline();
    final Future<void> write = _service.addFlag(
      clinicId: clinicId,
      uid: uid,
      reason: reason.wire,
      note: trimmed.isEmpty ? null : trimmed,
    );
    if (offline) {
      // Firestore keeps the write on the phone; no point waiting for it.
      _watchQueued(write);
      return const Result.ok(FlagSend.queued);
    }
    final Deadline deadline = Deadline(reportWait);
    try {
      await deadline.run(write);
      return const Result.ok(FlagSend.sent);
    } on TimeoutException {
      // No answer yet: Firestore keeps the write and sends it later.
      _watchQueued(write);
      return const Result.ok(FlagSend.queued);
    } on Object catch (error) {
      _log('Report wrong info failed (${error.runtimeType})');
      return Result.error(_map(error));
    } finally {
      deadline.cancel();
    }
  }
}
