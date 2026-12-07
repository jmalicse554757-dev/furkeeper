import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository.dart';
import 'package:furkeeper/utils/geohash.dart';
import 'package:furkeeper/utils/result.dart';

/// In-memory clinics for tests. Not wired into the app.
class ClinicRepositoryFake implements ClinicRepository {
  ClinicRepositoryFake({List<Clinic> clinics = const []})
    : _clinics = List.of(clinics);

  final List<Clinic> _clinics;

  /// Makes the next call fail with this error (then it's cleared).
  ClinicError? failNext;

  /// Reports sent: "clinicId|reason|note".
  final List<String> reports = [];

  /// How reports come back (set [FlagSend.queued] to act offline).
  FlagSend reportAs = FlagSend.sent;

  /// The last search centre (lat, lng).
  (double, double)? lastCentre;

  Result<T>? _fail<T>() {
    final ClinicError? e = failNext;
    if (e == null) return null;
    failNext = null;
    return Result.error(ClinicException(e));
  }

  @override
  Future<Result<List<ClinicHit>>> nearby(double lat, double lng) async {
    lastCentre = (lat, lng);
    final Result<List<ClinicHit>>? stop = _fail();
    if (stop != null) return stop;
    final List<ClinicHit> hits = [
      for (final Clinic c in _clinics)
        ClinicHit(c, Geohash.distanceKm(lat, lng, c.lat, c.lng)),
    ]..removeWhere((h) => h.distanceKm > 10);
    hits.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return Result.ok(hits);
  }

  @override
  Future<Result<Clinic?>> clinic(String id) async {
    final Result<Clinic?>? stop = _fail();
    if (stop != null) return stop;
    return Result.ok(_clinics.where((c) => c.id == id).firstOrNull);
  }

  @override
  Future<Result<FlagSend>> reportWrongInfo(
    String clinicId,
    FlagReason reason, {
    String? note,
  }) async {
    final Result<FlagSend>? stop = _fail();
    if (stop != null) return stop;
    reports.add('$clinicId|${reason.wire}|${note ?? ''}');
    return Result.ok(reportAs);
  }
}
