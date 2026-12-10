import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UserModel - JSON Mapping (Specialization & ProfileImage)', () {
    final baseJson = {
      'id': 'user-123',
      'email': 'test@test.com',
      'fullName': 'Test User',
      'userType': 'doctor',
      'createdAt': '2024-01-01T00:00:00.000Z',
      'isActive': true,
    };

    test('parses legacy specialization (String) correctly', () {
      final json = {
        ...baseJson,
        'specialization': 'طب الأطفال',
      };

      final user = UserModel.fromJson(json);

      expect(user.specializations, equals(['طب الأطفال']));
    });

    test('parses legacy specialization (List) correctly', () {
      final json = {
        ...baseJson,
        'specialization': ['طب الأطفال', 'التغذية'],
      };

      final user = UserModel.fromJson(json);

      expect(user.specializations, equals(['طب الأطفال', 'التغذية']));
    });

    test('parses new specializations (List) correctly', () {
      final json = {
        ...baseJson,
        'specializations': ['طب الأطفال', 'التغذية'],
      };

      final user = UserModel.fromJson(json);

      expect(user.specializations, equals(['طب الأطفال', 'التغذية']));
    });

    test('specializations prend precedence over specialization', () {
      final json = {
        ...baseJson,
        'specialization': 'Old Specialty',
        'specializations': ['New Specialty'],
      };

      final user = UserModel.fromJson(json);

      expect(user.specializations, equals(['New Specialty']));
    });

    test('parses profileImage correctly', () {
      final json = {
        ...baseJson,
        'profileImage': 'https://example.com/image.jpg',
      };

      final user = UserModel.fromJson(json);

      expect(user.profileImage, equals('https://example.com/image.jpg'));
    });

    test('toJson uses plural specializations key', () {
      final user = UserModel(
        id: 'user-123',
        email: 'test@test.com',
        fullName: 'Test User',
        userType: UserType.doctor,
        createdAt: DateTime(2024),
        specializations: ['Pediatrics'],
        profileImage: 'https://example.com/image.jpg',
      );

      final json = user.toJson();

      expect(json['specializations'], equals(['Pediatrics']));
      expect(json.containsKey('specialization'), isFalse);
      expect(json['profileImage'], equals('https://example.com/image.jpg'));
    });
  });

  group('UserModel - Defensive Null-Safety & Fallbacks (Web Release Immunity)', () {
    test('parses sparse document without throwing TypeError on null id, email, fullName, or createdAt', () {
      final sparseJson = <String, dynamic>{
        'userType': 'patient',
      };

      final user = UserModel.fromJson(sparseJson);

      expect(user.id, equals(''));
      expect(user.email, equals(''));
      expect(user.fullName, equals('مستخدم'));
      expect(user.userType, equals(UserType.patient));
      expect(user.createdAt, isA<DateTime>());
      expect(user.isActive, isTrue);
    });

    test('falls back fullName from name, displayName, patientName, username, or email prefix', () {
      final withName = UserModel.fromJson({'name': 'Ali Hassan'});
      expect(withName.fullName, equals('Ali Hassan'));

      final withDisplayName = UserModel.fromJson({'displayName': 'Sara Omar'});
      expect(withDisplayName.fullName, equals('Sara Omar'));

      final withPatientName = UserModel.fromJson({'patientName': 'Mohamed'});
      expect(withPatientName.fullName, equals('Mohamed'));

      final withUsername = UserModel.fromJson({'username': 'user_99'});
      expect(withUsername.fullName, equals('user_99'));

      final withEmail = UserModel.fromJson({'email': 'q@gmail.com'});
      expect(withEmail.fullName, equals('q'));
      expect(withEmail.email, equals('q@gmail.com'));
    });

    test('handles null items in specializations and consultationTypes without throwing', () {
      final json = <String, dynamic>{
        'id': 'p-1',
        'email': 'q@gmail.com',
        'specializations': [null, 'Nutrition', null, ''],
        'consultationTypes': [null, 'video', ''],
      };

      final user = UserModel.fromJson(json);

      expect(user.specializations, equals(['Nutrition']));
      expect(user.consultationTypes, equals(['video']));
    });

    test('handles education and certificates with null values without throwing', () {
      final json = <String, dynamic>{
        'id': 'd-1',
        'email': 'doc@gmail.com',
        'education': [
          {'degree': 'MD', 'university': null},
          {'degree': null, 'university': 'Cairo University'},
        ],
        'certificates': [
          {'name': 'Board', 'date': null},
        ],
      };

      final user = UserModel.fromJson(json);

      expect(user.education?.length, equals(2));
      expect(user.education?.first['degree'], equals('MD'));
      expect(user.education?.first['university'], equals(''));
      expect(user.certificates?.length, equals(1));
      expect(user.certificates?.first['date'], equals(''));
    });

    test('handles workingHours with dynamic structure without throwing', () {
      final json = <String, dynamic>{
        'id': 'd-1',
        'workingHours': {
          'Sunday': ['09:00', null, '17:00'],
          'Monday': null,
        },
      };

      final user = UserModel.fromJson(json);

      expect(user.workingHours?['Sunday'], equals(['09:00', '17:00']));
      expect(user.workingHours?['Monday'], equals(<String>[]));
    });
  });
}
