/// Unit tests for AppointmentRepository
///
/// Tests appointment repository operations including:
/// - Create appointment with valid data
/// - Get appointments with filtering and pagination
/// - Update appointment
/// - Delete appointment (via status change)
/// - Conflict detection logic
///
/// Target: 80%+ coverage

library;

import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/appointments/data/repositories/appointment_repository_impl.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../fixtures/appointment_fixtures.dart';
import '../../helpers/test_helpers.dart';
import '../../mocks/mocks.mocks.dart';

// Local Fake Definitions to avoid mockito state issues with .call
class FakeFirebaseFunctions extends Fake implements FirebaseFunctions {
  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) {
    return FakeHttpsCallable();
  }
}

class FakeHttpsCallable extends Fake implements HttpsCallable {
  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) async {
    return FakeHttpsCallableResult<T>();
  }
}

class FakeHttpsCallableResult<T> extends Fake
    implements HttpsCallableResult<T> {
  @override
  T get data => {'hasConflict': false, 'appointments': <dynamic>[]} as T;
}

/// يسجّل عمليات معاملة السلوت للتحقق من نقل القفلين واستبدالهما بلا merge
class RecordingTransaction extends Fake implements Transaction {
  RecordingTransaction(this.existingDocs);

  final Map<String, Map<String, dynamic>?> existingDocs;
  final sets = <String, Map<String, dynamic>>{};
  final setOptions = <SetOptions?>[];
  final deletes = <String>[];
  bool _writesQueued = false;

  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> reference,
  ) async {
    // يفرض قيد Firestore الحقيقي: كل القراءات قبل كل الكتابات داخل المعاملة
    if (_writesQueued) {
      throw StateError(
        'Firestore transactions require all reads to be executed before all writes',
      );
    }
    final ref = reference as DocumentReference<Map<String, dynamic>>;
    final data = existingDocs[ref.id];
    return _FakeDocSnapshot(
      id: ref.id,
      exists: data != null,
      data: data,
    ) as DocumentSnapshot<T>;
  }

  @override
  Transaction set<T>(
    DocumentReference<T> documentReference,
    T data, [
    SetOptions? options,
  ]) {
    _writesQueued = true;
    sets[(documentReference as DocumentReference<Map<String, dynamic>>).id] =
        data as Map<String, dynamic>;
    setOptions.add(options);
    return this;
  }

  @override
  Transaction delete(DocumentReference<dynamic> documentReference) {
    _writesQueued = true;
    deletes.add(documentReference.id);
    return this;
  }
}

// مزور اختباري لقراءة لقطة معاملة فحسب — الفئة مختومة في cloud_firestore
// ignore: subtype_of_sealed_class
class _FakeDocSnapshot extends Fake
    implements DocumentSnapshot<Map<String, dynamic>> {
  _FakeDocSnapshot({
    required this.id,
    required this.exists,
    Map<String, dynamic>? data,
  }) : _data = data;

  @override
  final String id;
  @override
  final bool exists;
  final Map<String, dynamic>? _data;

  @override
  Map<String, dynamic>? data() => _data;
}

void main() {
  late AppointmentRepositoryImpl repository;
  late MockFirebaseFirestore mockFirestore;
  late MockCollectionReference<Map<String, dynamic>> mockCollection;
  late MockDocumentReference<Map<String, dynamic>> mockDocumentReference;
  late MockQuery<Map<String, dynamic>> mockQuery;
  late MockQuerySnapshot<Map<String, dynamic>> mockQuerySnapshot;
  late FakeFirebaseFunctions mockFunctions;
  late MockTokenRefreshService mockTokenRefreshService;

  setUpAll(() {
    // Initialize timezone database for Riyadh time
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Riyadh'));
  });

  setUp(() {
    mockFirestore = MockFirebaseFirestore();
    mockFunctions = FakeFirebaseFunctions();
    mockTokenRefreshService = MockTokenRefreshService();

    mockCollection = MockCollectionReference<Map<String, dynamic>>();
    mockDocumentReference = MockDocumentReference<Map<String, dynamic>>();
    mockQuery = MockQuery<Map<String, dynamic>>();
    mockQuerySnapshot = MockQuerySnapshot<Map<String, dynamic>>();

    when(mockTokenRefreshService.validateAndRefreshTokenIfNeeded())
        .thenAnswer((_) async => true);

    repository = AppointmentRepositoryImpl(
      mockFirestore,
      mockFunctions,
      const FakeConnectivityService(),
      mockTokenRefreshService,
      hasConnection: () async => true,
    );

    // Setup default Firestore collection mock
    when(mockFirestore.collection(any)).thenReturn(mockCollection);
    when(mockCollection.doc(any)).thenReturn(mockDocumentReference);
  });

  group('AppointmentRepository - Save Appointment', () {
    test('should save appointment successfully', () async {
      // Arrange
      final appointment = AppointmentFixtures.createPendingAppointment();
      when(mockDocumentReference.set(any)).thenAnswer((_) async => {});

      // Act
      final result = await repository.saveAppointment(appointment);

      // Assert
      expect(result.isRight(), true);
      result.fold(
        (failure) => fail('Should not return failure'),
        (unit) => expect(unit, equals(unit)),
      );

      verify(mockDocumentReference.set(any)).called(1);
    });

    test('should return failure on Firestore error', () async {
      // Arrange
      final appointment = AppointmentFixtures.createPendingAppointment();
      when(
        mockDocumentReference.set(any),
      ).thenThrow(Exception('Firestore error'));

      // Act
      final result = await repository.saveAppointment(appointment);

      // Assert
      expect(result.isLeft(), true);
      result.fold(
        (failure) {
          expect(failure, isA<ServerFailure>());
        },
        (unit) => fail('Should not return unit'),
      );
    });

    test('should return failure on network error', () async {
      // Arrange
      final appointment = AppointmentFixtures.createPendingAppointment();
      when(
        mockDocumentReference.set(any),
      ).thenThrow(const SocketException('No internet connection'));

      // Act
      final result = await repository.saveAppointment(appointment);

      // Assert
      expect(result.isLeft(), true);
      result.fold(
        (failure) {
          expect(failure, isA<ServerFailure>());
        },
        (unit) => fail('Should not return unit'),
      );
    });
  });

  group('AppointmentRepository - Get Appointments For Patient', () {
    const testPatientId = 'patient_test_001';

    test('should return list of appointments for patient', () async {
      // Arrange
      final appointments = AppointmentFixtures.createMultipleAppointments(
        patientId: testPatientId,
      );

      // Create mock QueryDocumentSnapshots
      final mockDocs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
      for (final apt in appointments) {
        final mockDoc = MockQueryDocumentSnapshot<Map<String, dynamic>>();
        when(mockDoc.data()).thenReturn(apt.toJson());
        mockDocs.add(mockDoc);
      }

      when(
        mockCollection.where(any, isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.orderBy(any, descending: anyNamed('descending')),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenAnswer((_) async => mockQuerySnapshot);
      when(mockQuerySnapshot.docs).thenReturn(mockDocs);

      // Act
      final result = await repository.getAppointmentsForPatient(testPatientId);

      // Assert
      expect(result.isRight(), true);
      result.fold(
        (failure) => fail('Should not return failure'),
        (appointmentList) {
          expect(appointmentList.length, appointments.length);
          expect(appointmentList.first.patientId, testPatientId);
        },
      );

      verify(
        mockCollection.where('patientId', isEqualTo: testPatientId),
      ).called(1);
    });

    test('should return empty list when no appointments found', () async {
      // Arrange
      when(
        mockCollection.where(any, isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.orderBy(any, descending: anyNamed('descending')),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenAnswer((_) async => mockQuerySnapshot);
      when(mockQuerySnapshot.docs).thenReturn([]);

      // Act
      final result = await repository.getAppointmentsForPatient(testPatientId);

      // Assert
      expect(result.isRight(), true);
      result.fold(
        (failure) => fail('Should not return failure'),
        (appointmentList) {
          expect(appointmentList, isEmpty);
        },
      );
    });

    test('should return failure on Firestore error', () async {
      // Arrange
      when(
        mockCollection.where(any, isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.orderBy(any, descending: anyNamed('descending')),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenThrow(Exception('Firestore error'));

      // Act
      final result = await repository.getAppointmentsForPatient(testPatientId);

      // Assert
      expect(result.isLeft(), true);
      result.fold(
        (failure) {
          expect(failure, isA<ServerFailure>());
        },
        (appointmentList) => fail('Should not return appointments'),
      );
    });
  });

  group('AppointmentRepository - Get Appointments For Doctor', () {
    const testDoctorId = 'doctor_test_001';

    test('should return list of appointments for doctor', () async {
      // Arrange
      final appointments = AppointmentFixtures.createMultipleAppointments(
        doctorId: testDoctorId,
      );

      // Create mock QueryDocumentSnapshots
      final mockDocs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
      for (final apt in appointments) {
        final mockDoc = MockQueryDocumentSnapshot<Map<String, dynamic>>();
        when(mockDoc.data()).thenReturn(apt.toJson());
        mockDocs.add(mockDoc);
      }

      when(
        mockCollection.where(any, isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenAnswer((_) async => mockQuerySnapshot);
      when(mockQuerySnapshot.docs).thenReturn(mockDocs);

      // Act
      final result = await repository.getAppointmentsForDoctor(testDoctorId);

      // Assert
      expect(result.isRight(), true);
      result.fold(
        (failure) => fail('Should not return failure'),
        (appointmentList) {
          expect(appointmentList.length, appointments.length);
          expect(appointmentList.first.doctorId, testDoctorId);
        },
      );

      verify(
        mockCollection.where('doctorId', isEqualTo: testDoctorId),
      ).called(1);
    });

    test('should return empty list when no appointments found', () async {
      // Arrange
      when(
        mockCollection.where(any, isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenAnswer((_) async => mockQuerySnapshot);
      when(mockQuerySnapshot.docs).thenReturn([]);

      // Act
      final result = await repository.getAppointmentsForDoctor(testDoctorId);

      // Assert
      expect(result.isRight(), true);
      result.fold(
        (failure) => fail('Should not return failure'),
        (appointmentList) {
          expect(appointmentList, isEmpty);
        },
      );
    });
  });

  group('AppointmentRepository - Check Appointment Conflict', () {
    const testPatientId = 'patient_test_001';
    const testDoctorId = 'doctor_test_001';

    test('should return false when no conflict exists', () async {
      // Arrange
      final newAppointment = AppointmentFixtures.createPendingAppointment(
        patientId: testPatientId,
        doctorId: testDoctorId,
      );

      // Mock patient query
      when(
        mockCollection.where('patientId', isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockCollection.where('doctorId', isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where('status', whereIn: anyNamed('whereIn')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isGreaterThanOrEqualTo: anyNamed('isGreaterThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isLessThanOrEqualTo: anyNamed('isLessThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenAnswer((_) async => mockQuerySnapshot);
      when(mockQuerySnapshot.docs).thenReturn([]);

      // Act
      final result = await repository.checkAppointmentConflict(
        patientId: testPatientId,
        newAppointment: newAppointment,
      );

      // Assert
      expect(result.isRight(), true);
      result.fold(
        (failure) => fail('Should not return failure'),
        (hasConflict) {
          expect(hasConflict, false);
        },
      );
    });

    test('should return true when conflict exists', () async {
      // Arrange
      final newAppointment = AppointmentFixtures.createPendingAppointment(
        patientId: testPatientId,
        doctorId: testDoctorId,
      );

      // Create a conflicting appointment with same time slot (10:00 AM)
      final appointmentDate = newAppointment.appointmentDate;
      // Create timestamp for 10:00 AM on the appointment date
      final appointmentTimestamp = DateTime(
        appointmentDate.year,
        appointmentDate.month,
        appointmentDate.day,
        10, // 10:00 AM
      );

      final conflictingAppointment = AppointmentModel(
        id: 'apt_conflict_001',
        patientId: testPatientId,
        patientName: 'Test Patient',
        patientPhone: '+966500000002',
        doctorId: testDoctorId,
        doctorName: 'Dr. Test Doctor',
        specialization: 'Nutrition',
        appointmentDate: appointmentDate,
        timeSlot: '10:00 AM', // Same time slot as newAppointment
        type: AppointmentType.video,
        status: AppointmentStatus.confirmed,
        fee: 200,
        createdAt: DateTime.now(),
        appointmentTimestamp: appointmentTimestamp,
      );

      final mockDoc = MockQueryDocumentSnapshot<Map<String, dynamic>>();
      when(mockDoc.data()).thenReturn(conflictingAppointment.toJson());
      when(mockDoc.id).thenReturn(conflictingAppointment.id);

      when(
        mockCollection.where('patientId', isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockCollection.where('doctorId', isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where('status', whereIn: anyNamed('whereIn')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isGreaterThanOrEqualTo: anyNamed('isGreaterThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isLessThanOrEqualTo: anyNamed('isLessThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenAnswer((_) async => mockQuerySnapshot);
      when(mockQuerySnapshot.docs).thenReturn([mockDoc]);

      // Act
      final result = await repository.checkAppointmentConflict(
        patientId: testPatientId,
        newAppointment: newAppointment,
      );

      // Assert
      expect(result.isRight(), true);
      result.fold(
        (failure) => fail('Should not return failure'),
        (hasConflict) {
          expect(hasConflict, true);
        },
      );
    });

    test('should return failure on Firestore error', () async {
      // Arrange
      final newAppointment = AppointmentFixtures.createPendingAppointment(
        patientId: testPatientId,
        doctorId: testDoctorId,
      );

      // Mock both patient and doctor queries
      when(
        mockCollection.where('patientId', isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockCollection.where('doctorId', isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where('status', whereIn: anyNamed('whereIn')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isGreaterThanOrEqualTo: anyNamed('isGreaterThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isLessThanOrEqualTo: anyNamed('isLessThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenThrow(Exception('Firestore error'));

      // Act
      final result = await repository.checkAppointmentConflict(
        patientId: testPatientId,
        newAppointment: newAppointment,
      );

      // Assert
      expect(result.isLeft(), true);
      result.fold(
        (failure) {
          expect(failure, isA<ServerFailure>());
        },
        (hasConflict) => fail('Should not return conflict result'),
      );
    });

    test(
      'should return failure on failed-precondition after retries',
      () async {
        // Arrange
        final newAppointment = AppointmentFixtures.createPendingAppointment(
          patientId: testPatientId,
          doctorId: testDoctorId,
        );

        final firebaseException = FirebaseException(
          plugin: 'cloud_firestore',
          code: 'failed-precondition',
          message: 'Index not ready',
        );

        when(
          mockCollection.where('patientId', isEqualTo: anyNamed('isEqualTo')),
        ).thenReturn(mockQuery);
        when(
          mockCollection.where('doctorId', isEqualTo: anyNamed('isEqualTo')),
        ).thenReturn(mockQuery);
        when(
          mockQuery.where('status', whereIn: anyNamed('whereIn')),
        ).thenReturn(mockQuery);
        when(
          mockQuery.where(
            'appointmentTimestamp',
            isGreaterThanOrEqualTo: anyNamed('isGreaterThanOrEqualTo'),
          ),
        ).thenReturn(mockQuery);
        when(
          mockQuery.where(
            'appointmentTimestamp',
            isLessThanOrEqualTo: anyNamed('isLessThanOrEqualTo'),
          ),
        ).thenReturn(mockQuery);
        when(mockQuery.get()).thenThrow(firebaseException);

        // Act
        final result = await repository.checkAppointmentConflict(
          patientId: testPatientId,
          newAppointment: newAppointment,
        );

        // Assert
        expect(result.isLeft(), true);
        result.fold(
          (failure) {
            expect(failure, isA<ServerFailure>());
            expect(
              failure.message,
              contains('الفهارس الأمنية لا تزال قيد الإعداد'),
            );
          },
          (hasConflict) => fail('Should not return conflict result'),
        );
      },
    );

    test('should return failure on unavailable error', () async {
      // Arrange
      final newAppointment = AppointmentFixtures.createPendingAppointment(
        patientId: testPatientId,
        doctorId: testDoctorId,
      );

      final firebaseException = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'Service unavailable',
      );

      when(
        mockCollection.where('patientId', isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockCollection.where('doctorId', isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where('status', whereIn: anyNamed('whereIn')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isGreaterThanOrEqualTo: anyNamed('isGreaterThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isLessThanOrEqualTo: anyNamed('isLessThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenThrow(firebaseException);

      // Act
      final result = await repository.checkAppointmentConflict(
        patientId: testPatientId,
        newAppointment: newAppointment,
      );

      // Assert
      expect(result.isLeft(), true);
      result.fold(
        (failure) {
          expect(failure, isA<ServerFailure>());
          expect(failure.message, contains('لا يوجد اتصال بالإنترنت'));
        },
        (hasConflict) => fail('Should not return conflict result'),
      );
    });

    test('should return failure on SocketException', () async {
      // Arrange
      final newAppointment = AppointmentFixtures.createPendingAppointment(
        patientId: testPatientId,
        doctorId: testDoctorId,
      );

      when(
        mockCollection.where('patientId', isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockCollection.where('doctorId', isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where('status', whereIn: anyNamed('whereIn')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isGreaterThanOrEqualTo: anyNamed('isGreaterThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isLessThanOrEqualTo: anyNamed('isLessThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenThrow(
        const SocketException('No internet connection'),
      );

      // Act
      final result = await repository.checkAppointmentConflict(
        patientId: testPatientId,
        newAppointment: newAppointment,
      );

      // Assert
      expect(result.isLeft(), true);
      result.fold(
        (failure) {
          expect(failure, isA<ServerFailure>());
          expect(failure.message, contains('لا يوجد اتصال بالإنترنت'));
        },
        (hasConflict) => fail('Should not return conflict result'),
      );
    });

    test('should return failure on TimeoutException', () async {
      // Arrange
      final newAppointment = AppointmentFixtures.createPendingAppointment(
        patientId: testPatientId,
        doctorId: testDoctorId,
      );

      when(
        mockCollection.where('patientId', isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockCollection.where('doctorId', isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where('status', whereIn: anyNamed('whereIn')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isGreaterThanOrEqualTo: anyNamed('isGreaterThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isLessThanOrEqualTo: anyNamed('isLessThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenThrow(
        TimeoutException('Query timeout'),
      );

      // Act
      final result = await repository.checkAppointmentConflict(
        patientId: testPatientId,
        newAppointment: newAppointment,
      );

      // Assert
      expect(result.isLeft(), true);
      result.fold(
        (failure) {
          expect(failure, isA<ServerFailure>());
          expect(failure.message, contains('انتهت مهلة الاتصال'));
        },
        (hasConflict) => fail('Should not return conflict result'),
      );
    });

    test(
      'should deduplicate appointments from patient and doctor queries',
      () async {
        // Arrange
        final newAppointment = AppointmentFixtures.createPendingAppointment(
          patientId: testPatientId,
          doctorId: testDoctorId,
        );

        // Same appointment returned by both queries
        final existingAppointment =
            AppointmentFixtures.createScheduledAppointment(
              patientId: testPatientId,
              doctorId: testDoctorId,
            );

        final mockDoc = MockQueryDocumentSnapshot<Map<String, dynamic>>();
        when(mockDoc.data()).thenReturn(existingAppointment.toJson());
        when(mockDoc.id).thenReturn(existingAppointment.id);

        when(
          mockCollection.where('patientId', isEqualTo: anyNamed('isEqualTo')),
        ).thenReturn(mockQuery);
        when(
          mockCollection.where('doctorId', isEqualTo: anyNamed('isEqualTo')),
        ).thenReturn(mockQuery);
        when(
          mockQuery.where('status', whereIn: anyNamed('whereIn')),
        ).thenReturn(mockQuery);
        when(
          mockQuery.where(
            'appointmentTimestamp',
            isGreaterThanOrEqualTo: anyNamed('isGreaterThanOrEqualTo'),
          ),
        ).thenReturn(mockQuery);
        when(
          mockQuery.where(
            'appointmentTimestamp',
            isLessThanOrEqualTo: anyNamed('isLessThanOrEqualTo'),
          ),
        ).thenReturn(mockQuery);
        // Both queries return the same appointment
        when(mockQuery.get()).thenAnswer((_) async => mockQuerySnapshot);
        when(mockQuerySnapshot.docs).thenReturn([mockDoc]);

        // Act
        final result = await repository.checkAppointmentConflict(
          patientId: testPatientId,
          newAppointment: newAppointment,
        );

        // Assert - Should not fail due to deduplication logic
        expect(result.isRight(), true);
      },
    );
  });

  group('AppointmentRepository - Get Active Appointments For Patient', () {
    const testPatientId = 'patient_test_001';

    test('should return only active appointments', () async {
      // Arrange
      final activeAppointments = [
        AppointmentFixtures.createPendingAppointment(patientId: testPatientId),
        AppointmentFixtures.createConfirmedAppointment(
          patientId: testPatientId,
        ),
      ];

      // Create mock QueryDocumentSnapshots
      final mockDocs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
      for (final apt in activeAppointments) {
        final mockDoc = MockQueryDocumentSnapshot<Map<String, dynamic>>();
        when(mockDoc.data()).thenReturn(apt.toJson());
        mockDocs.add(mockDoc);
      }

      when(
        mockCollection.where('patientId', isEqualTo: anyNamed('isEqualTo')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where('status', whereIn: anyNamed('whereIn')),
      ).thenReturn(mockQuery);
      when(
        mockQuery.orderBy(any, descending: anyNamed('descending')),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenAnswer((_) async => mockQuerySnapshot);
      when(mockQuerySnapshot.docs).thenReturn(mockDocs);

      // Act
      final result = await repository.getActiveAppointmentsForPatient(
        testPatientId,
      );

      // Assert
      expect(result.isRight(), true);
      result.fold(
        (failure) => fail('Should not return failure'),
        (appointmentList) {
          expect(appointmentList.length, 2);
          expect(
            appointmentList.every(
              (apt) =>
                  apt.status == AppointmentStatus.pending ||
                  apt.status == AppointmentStatus.confirmed,
            ),
            true,
          );
        },
      );
    });
  });

  group('AppointmentRepository - Get Active Appointments For Date', () {
    test('should return appointments for specific date', () async {
      // Arrange
      final testDate = DateTime(2024, 3, 15);
      final appointments = [
        AppointmentFixtures.createConfirmedAppointment(),
        AppointmentFixtures.createScheduledAppointment(),
      ];

      // Create mock QueryDocumentSnapshots
      final mockDocs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
      for (final apt in appointments) {
        final mockDoc = MockQueryDocumentSnapshot<Map<String, dynamic>>();
        when(mockDoc.data()).thenReturn(apt.toJson());
        mockDocs.add(mockDoc);
      }

      when(
        mockCollection.where(
          'appointmentTimestamp',
          isGreaterThanOrEqualTo: anyNamed('isGreaterThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isLessThanOrEqualTo: anyNamed('isLessThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where('status', whereIn: anyNamed('whereIn')),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenAnswer((_) async => mockQuerySnapshot);
      when(mockQuerySnapshot.docs).thenReturn(mockDocs);

      // Act
      final result = await repository.getActiveAppointmentsForDate(testDate);

      // Assert
      expect(result.isRight(), true);
      result.fold(
        (failure) => fail('Should not return failure'),
        (appointmentList) {
          expect(appointmentList.length, 2);
        },
      );
    });

    test('should return empty list when no appointments on date', () async {
      // Arrange
      final testDate = DateTime(2024, 3, 15);

      when(
        mockCollection.where(
          'appointmentTimestamp',
          isGreaterThanOrEqualTo: anyNamed('isGreaterThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where(
          'appointmentTimestamp',
          isLessThanOrEqualTo: anyNamed('isLessThanOrEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(
        mockQuery.where('status', whereIn: anyNamed('whereIn')),
      ).thenReturn(mockQuery);
      when(mockQuery.get()).thenAnswer((_) async => mockQuerySnapshot);
      when(mockQuerySnapshot.docs).thenReturn([]);

      // Act
      final result = await repository.getActiveAppointmentsForDate(testDate);

      // Assert
      expect(result.isRight(), true);
      result.fold(
        (failure) => fail('Should not return failure'),
        (appointmentList) {
          expect(appointmentList, isEmpty);
        },
      );
    });
  });

  group('AppointmentRepository - saveAppointment بلا merge (محو أعلام التذكير)', () {
    test('يكتب set(data) بمعامل واحد فقط — أي merge لاحق يكسر محو الأعلام بعد التأجيل', () async {
      final appointment = AppointmentFixtures.createPendingAppointment(
        appointmentDate: DateTime.now().add(const Duration(days: 2)),
      );
      when(mockDocumentReference.set(any)).thenAnswer((_) async {});

      final result = await repository.saveAppointment(appointment);

      expect(result.isRight(), true);
      // set(any) يطابق نداءً بمعامل موضعي واحد فقط: لو أُضيف SetOptions(merge:true) يفشل التوثيق
      verify(mockDocumentReference.set(any)).called(1);
    });
  });

  group('AppointmentRepository - moveSlotLock (نقل قفلي التأجيل)', () {
    late MockCollectionReference<Map<String, dynamic>> mockSlots;

    setUp(() {
      mockSlots = MockCollectionReference<Map<String, dynamic>>();
      when(mockFirestore.collection('appointment_slots')).thenReturn(mockSlots);
      final refs = <String, MockDocumentReference<Map<String, dynamic>>>{};
      when(mockSlots.doc(any)).thenAnswer((invocation) {
        final id = invocation.positionalArguments[0] as String;
        return refs.putIfAbsent(id, () {
          final ref = MockDocumentReference<Map<String, dynamic>>();
          when(ref.id).thenReturn(id);
          return ref;
        });
      });
    });

    RecordingTransaction stubTx(Map<String, Map<String, dynamic>?> docs) {
      final tx = RecordingTransaction(docs);
      when(
        mockFirestore.runTransaction<Null>(any),
      ).thenAnswer((invocation) async {
        final fn = invocation.positionalArguments[0]
            as Future<Null> Function(Transaction);
        return fn(tx);
      });
      return tx;
    }

    test('ينقل القفلين ويستبدل كاملاً وينسخ expiresAt ويحذف القديمين', () async {
      final oldTs = DateTime.utc(2026, 9, 30, 16, 30);
      final newTs = DateTime.utc(2026, 10, 1, 16, 30);
      final expiresAt = Timestamp.fromDate(DateTime.utc(2026, 9, 30, 18));
      final tx = stubTx({
        'doc1_${oldTs.millisecondsSinceEpoch}': {
          'doctorId': 'doc1',
          'patientId': 'pat1',
          'appointmentId': 'apt1',
          'expiresAt': expiresAt,
        },
        'patient_pat1_${oldTs.millisecondsSinceEpoch}': {
          'doctorId': 'doc1',
          'patientId': 'pat1',
          'appointmentId': 'apt1',
          'expiresAt': expiresAt,
        },
      });

      await repository.moveSlotLock(
        doctorId: 'doc1',
        patientId: 'pat1',
        appointmentId: 'apt1',
        fromTimestamp: oldTs,
        toTimestamp: newTs,
      );

      final newDoctorId = 'doc1_${newTs.millisecondsSinceEpoch}';
      final newPatientId = 'patient_pat1_${newTs.millisecondsSinceEpoch}';
      expect(tx.sets[newDoctorId]?['patientId'], 'pat1');
      expect(tx.sets[newDoctorId]?['appointmentId'], 'apt1');
      expect(tx.sets[newDoctorId]?['expiresAt'], expiresAt);
      expect(tx.sets[newPatientId]?['doctorId'], 'doc1');
      expect(
        tx.deletes,
        containsAll(<String>[
          'doc1_${oldTs.millisecondsSinceEpoch}',
          'patient_pat1_${oldTs.millisecondsSinceEpoch}',
        ]),
      );
      // استبدال كامل — لا merge (merge يرث expiresAt قديماً فيُحجز السلوت مرتين)
      expect(tx.setOptions.every((o) => o == null || o.merge != true), isTrue);
    });

    test('يتخلى عن الكتابة على السلوت الجديد إن صار لغير الموعد وغير منتهٍ', () async {
      final oldTs = DateTime.utc(2026, 9, 30, 16, 30);
      final newTs = DateTime.utc(2026, 10, 1, 16, 30);
      final tx = stubTx({
        'doc2_${newTs.millisecondsSinceEpoch}': {
          'appointmentId': 'other_appt', // بلا expiresAt = قفل دائم لغيرنا
        },
      });

      await repository.moveSlotLock(
        doctorId: 'doc2',
        patientId: 'pat1',
        appointmentId: 'apt1',
        fromTimestamp: oldTs,
        toTimestamp: newTs,
      );

      expect(tx.sets, isEmpty);
      expect(tx.deletes, isEmpty);
    });

    test('في فرع الامتناع يحرر أقفالنا القديمة حتى لا تتيم (debate-review الجولة 2)', () async {
      final oldTs = DateTime.utc(2026, 9, 30, 16, 30);
      final newTs = DateTime.utc(2026, 10, 1, 16, 30);
      final tx = stubTx({
        'doc3_${newTs.millisecondsSinceEpoch}': {
          'appointmentId': 'other_appt', // قفل دائم لغيرنا على الوقت الجديد
        },
        'doc3_${oldTs.millisecondsSinceEpoch}': {
          'doctorId': 'doc3', 'patientId': 'pat1', 'appointmentId': 'apt1',
        },
        'patient_pat1_${oldTs.millisecondsSinceEpoch}': {
          'doctorId': 'doc3', 'patientId': 'pat1', 'appointmentId': 'apt1',
        },
      });

      await repository.moveSlotLock(
        doctorId: 'doc3',
        patientId: 'pat1',
        appointmentId: 'apt1',
        fromTimestamp: oldTs,
        toTimestamp: newTs,
      );

      expect(tx.sets, isEmpty); // لا كتابة على الوقت الجديد المحجوز لغيرنا
      expect(
        tx.deletes,
        containsAll(<String>[
          'doc3_${oldTs.millisecondsSinceEpoch}',
          'patient_pat1_${oldTs.millisecondsSinceEpoch}',
        ]),
      );
    });
  });
}
