import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/utils/text_limits.dart';

/// The phone facts a report attaches (BR-33): app version, Android version
/// and phone model only. Read once, then kept for the app's lifetime.
abstract interface class DeviceInfoService {
  Future<DeviceInfo> read();
}

/// Fits raw values to the Rules limits; an empty value becomes "unknown".
DeviceInfo fittedDeviceInfo({
  required String appVersion,
  required String androidVersion,
  required String model,
}) {
  String fit(String v, int max) {
    final String t = fitUtf16(v.trim(), max).trim();
    return t.isEmpty ? 'unknown' : t;
  }

  return DeviceInfo(
    appVersion: fit(appVersion, deviceAppVersionLimit),
    androidVersion: fit(androidVersion, deviceAndroidVersionLimit),
    model: fit(model, deviceModelLimit),
  );
}

class PlusDeviceInfoService implements DeviceInfoService {
  Future<DeviceInfo>? _cached;

  @override
  Future<DeviceInfo> read() => _cached ??= _read();

  static Future<DeviceInfo> _read() async {
    String app = '';
    String android = '';
    String model = '';
    try {
      final PackageInfo p = await PackageInfo.fromPlatform();
      app = p.buildNumber.isEmpty
          ? p.version
          : '${p.version} (${p.buildNumber})';
    } on Object {
      // Left as "unknown".
    }
    try {
      final AndroidDeviceInfo a = await DeviceInfoPlugin().androidInfo;
      android = a.version.release;
      model = a.model;
    } on Object {
      // Left as "unknown".
    }
    return fittedDeviceInfo(
      appVersion: app,
      androidVersion: android,
      model: model,
    );
  }
}
