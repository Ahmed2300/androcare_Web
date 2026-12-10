import 'package:elajtech/core/utils/timezone_helper.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(TimeZoneHelper.ensureInitialized);

  group('TimeZoneHelper', () {
    test('resolves explicit valid IANA timezone first', () {
      expect(
        TimeZoneHelper.resolveUserTimezone(
          timezone: 'Europe/Berlin',
          phoneNumber: '+966500000001',
        ),
        'Europe/Berlin',
      );
    });

    test('falls back to Africa/Cairo for +20 phone and Asia/Riyadh for +966', () {
      expect(
        TimeZoneHelper.resolveUserTimezone(phoneNumber: '+201000000000'),
        'Africa/Cairo',
      );
      expect(
        TimeZoneHelper.resolveUserTimezone(phoneNumber: '+966500000001'),
        'Asia/Riyadh',
      );
      expect(
        TimeZoneHelper.resolveUserTimezone(timezone: 'INVALID_TZ'),
        'Asia/Riyadh',
      );
    });

    test('converts doctor working hours in Riyadh to UTC instants and Cairo labels accurately', () {
      final slots = TimeZoneHelper.generateSlotsForDoctorInTargetZone(
        targetDate: DateTime(2026, 11, 14), // Saturday
        workingHours: const {
          'السبت': ['16:00', '17:00'],
        },
        doctorTimezone: 'Asia/Riyadh',
        targetTimezone: 'Africa/Cairo', // UTC+2 in November
      );

      expect(slots.length, 2);
      // 16:00 Riyadh (UTC+3) == 13:00 UTC == 15:00 Cairo (03:00 م)
      expect(slots[0].utcInstant, DateTime.utc(2026, 11, 14, 13, 0));
      expect(slots[0].label, '03:00 م');
      // 16:30 Riyadh (UTC+3) == 13:30 UTC == 15:30 Cairo (03:30 م)
      expect(slots[1].utcInstant, DateTime.utc(2026, 11, 14, 13, 30));
      expect(slots[1].label, '03:30 م');
    });

    test('UserModel serializes and deserializes timezone field', () {
      final user = UserModel(
        id: 'u1',
        email: 'doc@test.com',
        fullName: 'Dr Test',
        userType: UserType.doctor,
        createdAt: DateTime(2026, 1, 1),
        timezone: 'Africa/Cairo',
      );
      final json = user.toJson();
      expect(json['timezone'], 'Africa/Cairo');
      final parsed = UserModel.fromJson(json);
      expect(parsed.timezone, 'Africa/Cairo');
    });
  });
}
