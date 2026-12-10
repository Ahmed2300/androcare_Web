import 'package:elajtech/core/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NotificationService.init', () {
    test('completes without throwing', () async {
      await expectLater(
        NotificationService().init(requestPermissions: false),
        completes,
      );
    });
  });
}
