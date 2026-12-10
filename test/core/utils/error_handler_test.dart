import 'package:elajtech/core/utils/error_handler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('logError', () {
    test('does not throw when called without a stack trace', () {
      expect(
        () => logError(operation: 'testOperation', error: Exception('boom')),
        returnsNormally,
      );
    });
  });
}
