import 'package:elajtech/core/models/device_info_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DeviceInfoModel web platform value', () {
    test('accepts platform="web" as a valid value (used by DeviceInfoService on web)', () {
      final model = DeviceInfoModel(
        platform: 'web',
        deviceModel: 'Chrome',
        manufacturer: 'Web',
        osVersion: 'Unknown',
        appVersion: '1.0.0',
        appBuildNumber: '1',
        connectionType: 'wifi',
        screenResolution: 'Unknown',
      );

      expect(model.platform, 'web');
    });
  });
}
