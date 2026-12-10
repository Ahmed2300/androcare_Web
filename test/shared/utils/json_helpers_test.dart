import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/shared/utils/json_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final reference = DateTime.utc(2026, 9, 18, 12, 30);

  group('JsonHelpers.parseDateTime', () {
    test('passes through a DateTime unchanged', () {
      expect(JsonHelpers.parseDateTime(reference), reference);
    });

    test('parses an ISO8601 string', () {
      expect(
        JsonHelpers.parseDateTime('2026-09-18T12:30:00.000Z'),
        reference,
      );
    });

    test('parses a Firestore Timestamp (minification-proof is-check)', () {
      final result = JsonHelpers.parseDateTime(Timestamp.fromDate(reference));
      expect(result.isAtSameMomentAs(reference), isTrue);
    });

    test('throws FormatException on unsupported types', () {
      expect(
        () => JsonHelpers.parseDateTime(1234567890),
        throwsFormatException,
      );
    });
  });

  group('JsonHelpers.parseDateTimeOrNull', () {
    test('returns null for null', () {
      expect(JsonHelpers.parseDateTimeOrNull(null), isNull);
    });

    test('parses a Firestore Timestamp', () {
      final result =
          JsonHelpers.parseDateTimeOrNull(Timestamp.fromDate(reference));
      expect(result!.isAtSameMomentAs(reference), isTrue);
    });
  });
}
