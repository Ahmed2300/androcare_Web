import 'package:cloud_functions/cloud_functions.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/appointments/data/repositories/appointment_repository_impl.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import '../../helpers/test_helpers.dart';
import '../../mocks/mocks.mocks.dart';

class _FakeFirebaseFunctions extends Fake implements FirebaseFunctions {
  _FakeFirebaseFunctions(this.callable);

  final _CountingHttpsCallable callable;

  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) {
    return callable;
  }
}

class _CountingHttpsCallable extends Fake implements HttpsCallable {
  int callCount = 0;

  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) async {
    callCount++;
    return _FakeHttpsCallableResult<Map<String, dynamic>>({
          'appointments': <dynamic>[],
        })
        as HttpsCallableResult<T>;
  }
}

class _FakeHttpsCallableResult<T> extends Fake
    implements HttpsCallableResult<T> {
  _FakeHttpsCallableResult(this.mockData);

  final T mockData;

  @override
  T get data => mockData;
}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  late FakeFirebaseFirestore firestore;
  late _CountingHttpsCallable callable;
  late AppointmentRepositoryImpl repository;
  late MockTokenRefreshService mockTokenRefreshService;

  final appointment = AppointmentModel(
    id: 'appointment-1',
    patientId: 'patient-1',
    patientName: 'Patient Test',
    patientPhone: '123456789',
    doctorId: 'doctor-1',
    doctorName: 'Doctor Test',
    specialization: 'General',
    appointmentDate: DateTime(2027, 1, 22, 10),
    timeSlot: '10:00 AM',
    type: AppointmentType.video,
    status: AppointmentStatus.pending,
    fee: 100,
    createdAt: DateTime(2026),
  );

  setUp(() {
    firestore = FakeFirebaseFirestore();
    callable = _CountingHttpsCallable();
    mockTokenRefreshService = MockTokenRefreshService();
    repository = AppointmentRepositoryImpl(
      firestore,
      _FakeFirebaseFunctions(callable),
      const FakeConnectivityService(isOnline: false),
      mockTokenRefreshService,
      hasConnection: () async => false,
    );
  });

  test('saveAppointment fails safely while offline before writing', () async {
    final result = await repository.saveAppointment(appointment);

    expect(result.isLeft(), isTrue);
    result.fold(
      (failure) => expect(failure, isA<NetworkFailure>()),
      (_) => fail('Expected offline failure'),
    );

    final doc = await firestore
        .collection('appointments')
        .doc(appointment.id)
        .get();
    expect(doc.exists, isFalse);
  });

  test(
    'bookAppointment fails safely while offline before transaction',
    () async {
      final result = await repository.bookAppointment(appointment);

      expect(result.isLeft(), isTrue);
      result.fold(
        (failure) => expect(failure, isA<NetworkFailure>()),
        (_) => fail('Expected offline failure'),
      );

      final slots = await firestore.collection('appointment_slots').get();
      expect(slots.docs, isEmpty);
    },
  );

  test('callable appointment lookup fails offline before invocation', () async {
    final result = await repository.getDoctorAppointmentsViaCloudFunction(
      doctorId: 'doctor-1',
      date: DateTime(2027, 1, 22),
    );

    expect(result.isLeft(), isTrue);
    result.fold(
      (failure) => expect(failure, isA<NetworkConnectionFailure>()),
      (_) => fail('Expected offline failure'),
    );
    expect(callable.callCount, 0);
  });

  test('conflict check fails offline before query and callable work', () async {
    final result = await repository.checkAppointmentConflict(
      patientId: 'patient-1',
      newAppointment: appointment,
    );

    expect(result.isLeft(), isTrue);
    result.fold(
      (failure) => expect(failure, isA<NetworkConnectionFailure>()),
      (_) => fail('Expected offline failure'),
    );
    expect(callable.callCount, 0);
  });
}
