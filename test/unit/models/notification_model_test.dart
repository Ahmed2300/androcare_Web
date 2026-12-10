import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/shared/models/notification_model.dart';
import 'package:elajtech/shared/utils/json_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NotificationModel JSON Parsing', () {
    test('parses ISO8601 string createdAt correctly', () {
      final json = {
        'id': 'notif_1',
        'userId': 'user_1',
        'title': 'Test Title',
        'body': 'Test Body',
        'type': 'appointment',
        'createdAt': '2026-10-14T10:30:00.000Z',
        'isRead': false,
      };

      final model = NotificationModel.fromJson(json);

      expect(model.id, 'notif_1');
      expect(model.userId, 'user_1');
      expect(model.title, 'Test Title');
      expect(model.body, 'Test Body');
      expect(model.type, NotificationType.appointment);
      expect(model.createdAt.isUtc, true);
      expect(model.createdAt.year, 2026);
    });

    test('parses Firestore Timestamp createdAt correctly', () {
      final timestamp = Timestamp.fromDate(DateTime.utc(2026, 10, 14, 12, 0, 0));
      final json = {
        'id': 'notif_2',
        'userId': 'user_2',
        'title': 'Timestamp Test',
        'body': 'Testing Firestore Timestamp',
        'type': 'consultation',
        'createdAt': timestamp,
        'isRead': true,
      };

      final model = NotificationModel.fromJson(json);

      expect(model.id, 'notif_2');
      expect(model.type, NotificationType.consultation);
      expect(model.isRead, true);
      expect(model.createdAt, timestamp.toDate());
    });

    test('parses epoch milliseconds int createdAt correctly', () {
      final now = DateTime.now();
      final json = {
        'id': 'notif_3',
        'userId': 'user_3',
        'title': 'Epoch Test',
        'body': 'Testing epoch',
        'type': 'reminder',
        'createdAt': now.millisecondsSinceEpoch,
      };

      final model = NotificationModel.fromJson(json);

      expect(model.id, 'notif_3');
      expect(model.type, NotificationType.reminder);
      expect(
        model.createdAt.millisecondsSinceEpoch,
        now.millisecondsSinceEpoch,
      );
    });

    test('falls back to docId if json id is missing or empty', () {
      final json = {
        'userId': 'user_4',
        'title': 'DocId Test',
        'body': 'No id in json',
        'type': 'general',
      };

      final model = NotificationModel.fromJson(json, 'doc_from_firestore_123');

      expect(model.id, 'doc_from_firestore_123');
      expect(model.type, NotificationType.general);
      expect(model.isRead, false);
      expect(model.createdAt, isNotNull);
    });

    test('handles isRead as int and string correctly', () {
      final json1 = {
        'id': 'notif_6',
        'isRead': 1,
      };
      final model1 = NotificationModel.fromJson(json1);
      expect(model1.isRead, true);

      final json2 = {
        'id': 'notif_7',
        'isRead': 'true',
      };
      final model2 = NotificationModel.fromJson(json2);
      expect(model2.isRead, true);
    });

    test('safely converts data map with non-string keys', () {
      final json = {
        'id': 'notif_8',
        'data': {
          123: 'numeric_key_value',
          'str_key': 'string_value',
        },
      };

      final model = NotificationModel.fromJson(json);
      expect(model.data?['123'], 'numeric_key_value');
      expect(model.data?['str_key'], 'string_value');
    });

    test('falls back safely without throwing if json is severely corrupted', () {
      final json = <String, dynamic>{
        'id': 12345, // Not a string
        'title': ['array', 'instead', 'of', 'string'],
        'createdAt': 'completely_invalid_date',
      };

      expect(() => NotificationModel.fromJson(json), returnsNormally);
      final model = NotificationModel.fromJson(json);
      expect(model.id, '12345');
      expect(model.type, NotificationType.general);
    });
  });

  group('JsonHelpers.parseDateTime', () {
    test('handles DateTime directly', () {
      final dt = DateTime(2026, 1, 1);
      expect(JsonHelpers.parseDateTime(dt), dt);
    });

    test('handles Timestamp', () {
      final dt = DateTime.utc(2026, 5, 1, 10, 0);
      final ts = Timestamp.fromDate(dt);
      expect(JsonHelpers.parseDateTime(ts), ts.toDate());
    });

    test('handles ISO8601 string', () {
      const str = '2026-03-15T08:00:00.000Z';
      expect(JsonHelpers.parseDateTime(str), DateTime.parse(str));
    });

    test('handles epoch milliseconds and seconds', () {
      final ms = 1728900000000;
      expect(
        JsonHelpers.parseDateTime(ms),
        DateTime.fromMillisecondsSinceEpoch(ms),
      );

      final sec = 1728900000;
      expect(
        JsonHelpers.parseDateTime(sec),
        DateTime.fromMillisecondsSinceEpoch(sec * 1000),
      );
    });

    test('returns fallback if value is null or invalid', () {
      final fallback = DateTime(2026, 1, 1);
      expect(JsonHelpers.parseDateTime(null, fallback), fallback);
      expect(JsonHelpers.parseDateTime('invalid-date', fallback), fallback);
      expect(JsonHelpers.parseDateTime(false, fallback), fallback);
    });

    test('throws FormatException if invalid and no fallback', () {
      expect(() => JsonHelpers.parseDateTime(null), throwsFormatException);
      expect(
        () => JsonHelpers.parseDateTime('invalid-date'),
        throwsFormatException,
      );
      expect(() => JsonHelpers.parseDateTime(false), throwsFormatException);
    });
  });
}
