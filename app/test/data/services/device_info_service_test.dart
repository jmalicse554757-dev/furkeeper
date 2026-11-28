import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/data/services/device_info_service.dart';

void main() {
  test('values are trimmed and kept as is when they fit', () {
    expect(
      fittedDeviceInfo(
        appVersion: ' 1.0.0 (1) ',
        androidVersion: '14',
        model: 'Pixel 8',
      ),
      const DeviceInfo(
        appVersion: '1.0.0 (1)',
        androidVersion: '14',
        model: 'Pixel 8',
      ),
    );
  });

  test('empty values become "unknown" (the Rules need 1+ units)', () {
    expect(
      fittedDeviceInfo(appVersion: '', androidVersion: ' ', model: ''),
      const DeviceInfo(
        appVersion: 'unknown',
        androidVersion: 'unknown',
        model: 'unknown',
      ),
    );
  });

  test('cut to 20 / 20 / 60 UTF-16 units at whole characters', () {
    final DeviceInfo d = fittedDeviceInfo(
      appVersion: '1' * 25,
      androidVersion: '2' * 25,
      // 29 emoji (58 units) + "ab" = 60 → fits; one more emoji would not.
      model: '${'🐶' * 29}ab🐶',
    );
    expect(d.appVersion.length, deviceAppVersionLimit);
    expect(d.androidVersion.length, deviceAndroidVersionLimit);
    expect(d.model, '${'🐶' * 29}ab');
    expect(d.model.length, deviceModelLimit);
    final DeviceInfo odd = fittedDeviceInfo(
      appVersion: '1',
      androidVersion: '1',
      model: 'a${'🐶' * 30}',
    );
    // 1 + 29 × 2 = 59; the 30th emoji would make 61.
    expect(odd.model.length, 59);
  });
}
