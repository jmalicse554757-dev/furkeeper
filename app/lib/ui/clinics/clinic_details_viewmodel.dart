import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

/// What Report wrong info sends.
typedef ReportInput = ({FlagReason reason, String? note});

/// Clinic details (screen 10): one clinic, its badges (BR-21) and Report
/// wrong info (BR-24).
class ClinicDetailsViewModel extends ChangeNotifier {
  ClinicDetailsViewModel({
    required this.clinicId,
    required this._clinics,
    this.distanceKm,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    report = Command1<FlagSend, ReportInput>(_report);
    unawaited(load());
  }

  final String clinicId;
  final ClinicRepository _clinics;
  final DateTime Function() _now;

  /// From the map list (null when opened another way).
  final double? distanceKm;

  /// BR-24 Report wrong info: sent, or queued on this phone (BR-38).
  late final Command1<FlagSend, ReportInput> report;

  bool _loading = true;
  Clinic? _clinic;
  ClinicException? _error;
  bool _disposed = false;

  bool get loading => _loading;
  Clinic? get clinic => _clinic;
  ClinicException? get error => _error;
  bool get gone => !_loading && _error == null && _clinic == null;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    final Result<Clinic?> r = await _clinics.clinic(clinicId);
    if (_disposed) return;
    _loading = false;
    switch (r) {
      case Ok(:final Clinic? value):
        _clinic = value;
      case Error(:final Object error):
        _error = error is ClinicException
            ? error
            : const ClinicException(ClinicError.unknown);
    }
    notifyListeners();
  }

  /// BR-21: "may be outdated" for verified info older than 6 months.
  bool get mayBeOutdated => _clinic?.mayBeOutdated(_now()) ?? false;

  /// BR-45: every clinic shows "© OpenStreetMap contributors", verified
  /// ones too (their place and many details start from OSM).
  bool get showOsmCredit => _clinic != null;

  /// "Not verified" for anything FurKeeper hasn't confirmed (BR-21).
  bool get notVerified => !(_clinic?.verified ?? true);

  /// "Open in OpenStreetMap" (only with a valid OSM id).
  Uri? get osmUrl => _clinic?.osmUrl;

  /// The Google Maps directions link (free, no API key; never scraping).
  Uri? get directionsUrl {
    final Clinic? c = _clinic;
    if (c == null) return null;
    return Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${c.lat},${c.lng}',
    });
  }

  Uri? get callUrl {
    final String? phone = _clinic?.phone;
    if (phone == null) return null;
    final String digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    return digits.isEmpty ? null : Uri(scheme: 'tel', path: digits);
  }

  Future<Result<FlagSend>> _report(ReportInput input) =>
      _clinics.reportWrongInfo(clinicId, input.reason, note: input.note);

  @override
  void dispose() {
    _disposed = true;
    report.dispose();
    super.dispose();
  }
}
