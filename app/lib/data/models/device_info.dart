import 'package:freezed_annotation/freezed_annotation.dart';

part 'device_info.freezed.dart';

/// Max UTF-16 units per field (the Rules check the same numbers).
const int deviceAppVersionLimit = 20;
const int deviceAndroidVersionLimit = 20;
const int deviceModelLimit = 60;

/// What a report attaches about the phone (BR-33): app version, Android
/// version and phone model only. Nothing else about the device, ever.
@freezed
abstract class DeviceInfo with _$DeviceInfo {
  const factory DeviceInfo({
    /// Like "1.0.0 (1)": version + build number.
    required String appVersion,

    /// Like "14".
    required String androidVersion,

    /// Like "Pixel 8".
    required String model,
  }) = _DeviceInfo;
}
