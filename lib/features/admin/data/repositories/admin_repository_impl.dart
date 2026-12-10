import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/core/services/connection_service.dart';
import 'package:elajtech/features/admin/data/models/audit_log_model.dart';
import 'package:elajtech/features/admin/domain/entities/audit_log.dart';
import 'package:elajtech/features/admin/domain/repositories/admin_repository.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

/// Firestore + Cloud Functions implementation of [AdminRepository].
///
/// **Critical rules enforced here:**
/// - All Firestore ops use the injected [_firestore] instance configured for
///   `databaseId: 'elajtech'` (never [FirebaseFirestore.instance]).
/// - Cloud Functions are called via [_functions] registered for
///   `europe-west1` region (never the default region).
/// - Every mutation writes a document to the `audit_logs` collection.
///
/// **Dependency Injection:**
/// Registered as @LazySingleton via injectable. Retrieved with:
/// ```dart
/// getIt<AdminRepository>()
/// ```
@LazySingleton(as: AdminRepository)
class AdminRepositoryImpl implements AdminRepository {
  /// Creates [AdminRepositoryImpl] with injected Firebase dependencies.
  ///
  /// - [_firestore]: configured for `elajtech` database
  /// - [_functions]: configured for `europe-west1` region
  AdminRepositoryImpl(this._firestore, this._functions);

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  // ————————————————— Collection helpers —————————————————

  /// Reference to the `users` top-level collection.
  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  /// Reference to the `audit_logs` top-level collection.
  CollectionReference<Map<String, dynamic>> get _auditLogs =>
      _firestore.collection('audit_logs');

  // ————————————————— Logging helper —————————————————

  /// Writes a single audit log entry. Errors here are swallowed so that
  /// they never block the primary operation.
  Future<void> _writeAuditLog(AuditLogModel log) async {
    try {
      await _auditLogs.add(log.toJson());
      if (kDebugMode) {
        debugPrint(
          '📋 AdminRepo: audit_log written — '
          'action=${log.action} target=${log.targetId}',
        );
      }
    } on Exception catch (e) {
      debugPrint('⚠️ AdminRepo: Failed to write audit log: $e');
    }
  }

  // ————————————————— Helpers —————————————————

  /// Generates format-agnostic phone number variations for querying in Firestore.
  List<String> _getPhoneVariations(String phone) {
    // Strip all non-digit characters except '+' at the start
    final trimmed = phone.trim();
    final digitsOnly = trimmed.replaceAll(RegExp(r'\D'), '');
    if (digitsOnly.isEmpty) return [];

    final List<String> variations = [];

    // Add original trimmed phone
    variations.add(trimmed);

    // If it starts with +, add the digits-only version with +
    if (trimmed.startsWith('+')) {
      variations.add('+$digitsOnly');
    }

    // Add digits-only version
    variations.add(digitsOnly);

    // Extract country code and local forms.
    // Egyptian numbers (starts with +20 or 20, local 01...)
    // Saudi numbers (starts with +966 or 966, local 05...)
    String raw = digitsOnly;
    if (raw.startsWith('20') && raw.length > 2) {
      raw = raw.substring(2);
    } else if (raw.startsWith('966') && raw.length > 3) {
      raw = raw.substring(3);
    }

    // Remove leading 0 if present
    if (raw.startsWith('0')) {
      raw = raw.substring(1);
    }

    if (raw.isNotEmpty) {
      variations.add(raw); // e.g., 1016693794 or 545136677
      variations.add('0$raw'); // local: e.g., 01016693794 or 0545136677
      variations.add('+20$raw'); // Egypt international: +201016693794
      variations.add('20$raw'); // Egypt international without +: 201016693794
      variations.add('+966$raw'); // Saudi international: +966545136677
      variations.add('966$raw'); // Saudi international without +: 966545136677
    }

    // Return unique variations (case-insensitive not needed for digits)
    return variations.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().toList();
  }

  // ————————————————— Doctor management —————————————————

  @override
  Future<Either<Failure, PaginatedUsersResult>> getAllDoctors({
    DocumentSnapshot<Object?>? lastDoc,
    int pageSize = 20,
  }) async {
    try {
      var query = _users
          .where('userType', isEqualTo: 'doctor')
          .orderBy('createdAt', descending: true)
          .limit(pageSize + 1);
      if (lastDoc != null) {
        query = query.startAfterDocument(lastDoc);
      }
      final snap = await query.get();
      final hasMore = snap.docs.length > pageSize;
      final docs = hasMore ? snap.docs.sublist(0, pageSize) : snap.docs;
      final users = docs
          .map((doc) {
            try {
              final data = {...doc.data(), 'id': doc.id};
              return UserModel.fromJson(data);
            } on Exception catch (e) {
              debugPrint('⚠️ AdminRepo: Failed to parse user ${doc.id}: $e');
              return null;
            }
          })
          .whereType<UserModel>()
          .toList();
      if (kDebugMode) {
        debugPrint('📋 AdminRepo: getAllDoctors → ${users.length} docs (hasMore=$hasMore)');
      }
      return Right(PaginatedUsersResult(
        users: users,
        hasMore: hasMore,
        lastDoc: docs.isNotEmpty ? docs.last : null,
      ),);
    } on FirebaseException catch (e) {
      return Left(ServerFailure('خطأ في جلب الأطباء: ${e.message}'));
    } on SocketException {
      return const Left(ServerFailure('لا يوجد اتصال بالإنترنت'));
    } on Exception catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, PaginatedUsersResult>> getAllPatients({
    DocumentSnapshot<Object?>? lastDoc,
    int pageSize = 20,
  }) async {
    try {
      var query = _users
          .where('userType', isEqualTo: 'patient')
          .orderBy('createdAt', descending: true)
          .limit(pageSize + 1);
      if (lastDoc != null) {
        query = query.startAfterDocument(lastDoc);
      }
      final snap = await query.get();
      final hasMore = snap.docs.length > pageSize;
      final docs = hasMore ? snap.docs.sublist(0, pageSize) : snap.docs;
      final users = docs
          .map((doc) {
            try {
              final data = {...doc.data(), 'id': doc.id};
              return UserModel.fromJson(data);
            } on Exception catch (e) {
              debugPrint('⚠️ AdminRepo: Failed to parse user ${doc.id}: $e');
              return null;
            }
          })
          .whereType<UserModel>()
          .toList();
      if (kDebugMode) {
        debugPrint('📋 AdminRepo: getAllPatients → ${users.length} docs (hasMore=$hasMore)');
      }
      return Right(PaginatedUsersResult(
        users: users,
        hasMore: hasMore,
        lastDoc: docs.isNotEmpty ? docs.last : null,
      ),);
    } on FirebaseException catch (e) {
      return Left(ServerFailure('خطأ في جلب المرضى: ${e.message}'));
    } on SocketException {
      return const Left(ServerFailure('لا يوجد اتصال بالإنترنت'));
    } on Exception catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, String>> createDoctor({
    required UserModel doctor,
    required String password,
    required String adminId,
    required String adminName,
  }) async {
    try {
      if (kDebugMode) {
        debugPrint(
          '🩺 AdminRepo: createDoctor — email=${doctor.email} '
          'admin=$adminId',
        );
      }

      // Check connectivity first
      try {
        final isOnline = await ConnectionService.checkConnection();
        if (!isOnline) {
          return const Left(NetworkConnectionFailure('لا يوجد اتصال بالإنترنت'));
        }
      } on Exception {
        // Continue if check throws
      }

      // 1. Check if email is duplicated in Firestore
      if (doctor.email.isNotEmpty) {
        final emailQuery = await _users
            .where('email', isEqualTo: doctor.email)
            .get();
        if (emailQuery.docs.isNotEmpty) {
          return const Left(
            ServerFailure('فشل إنشاء حساب الطبيب: البريد الإلكتروني مستخدم بالفعل بحساب آخر.'),
          );
        }
      }

      // 2. Check if phone number is duplicated in Firestore (using format-agnostic variations)
      if (doctor.phoneNumber != null && doctor.phoneNumber!.isNotEmpty) {
        final variations = _getPhoneVariations(doctor.phoneNumber!);
        if (variations.isNotEmpty) {
          final phoneQuery = await _users
              .where('phoneNumber', whereIn: variations)
              .get();
          if (phoneQuery.docs.isNotEmpty) {
            return const Left(
              ServerFailure('فشل إنشاء حساب الطبيب: رقم الهاتف مستخدم بالفعل بحساب آخر.'),
            );
          }
        }
      }

      // Call Cloud Function which creates the Firebase Auth account
      // and the Firestore user document server-side.
      // The function returns { uid: <newDoctorUid> } on success.
      final callable = _functions.httpsCallable('createDoctorAccount');
      final cfResult = await callable.call<dynamic>({
        'email': doctor.email,
        'password': password,
        'fullName': doctor.fullName,
        'phoneNumber': doctor.phoneNumber,
        'licenseNumber': doctor.licenseNumber,
        'specializations': doctor.specializations ?? [],
        'workingHours': doctor.workingHours ?? {},
        'biography': doctor.biography,
        'yearsOfExperience': doctor.yearsOfExperience,
        'consultationFee': doctor.consultationFee,
        'consultationTypes': doctor.consultationTypes ?? [],
        'clinicName': doctor.clinicName,
        'clinicAddress': doctor.clinicAddress,
        'profileImage': doctor.profileImage,
      });

      // Extract UID from Cloud Function response. Fall back to email if the
      // CF does not yet return { uid } so existing deployments keep working.
      final resultData = cfResult.data;
      final newDoctorUid =
          (resultData is Map<String, dynamic>
              ? resultData['uid'] as String?
              : null) ??
          doctor.email;

      // Write audit log using the real UID (not email) as targetId
      await _writeAuditLog(
        AuditLogModel(
          id: '',
          adminId: adminId,
          adminName: adminName,
          action: 'create_doctor',
          targetId: newDoctorUid,
          targetType: 'doctor',
          timestamp: DateTime.now(),
          metadata: {'doctorEmail': doctor.email},
        ),
      );

      if (kDebugMode) {
        debugPrint('✅ AdminRepo: createDoctor succeeded');
      }
      return Right(newDoctorUid);
    } on FirebaseFunctionsException catch (e) {
      debugPrint('❌ AdminRepo: createDoctor CF error: ${e.code} ${e.message}');
      return Left(
        ServerFailure('فشل إنشاء حساب الطبيب: ${e.message ?? e.code}'),
      );
    } on SocketException {
      return const Left(ServerFailure('لا يوجد اتصال بالإنترنت'));
    } on Exception catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, Unit>> updateDoctorProfile({
    required UserModel updatedDoctor,
    required UserModel previousDoctor,
    required String adminId,
    required String adminName,
  }) async {
    try {
      if (kDebugMode) {
        debugPrint(
          '🩺 AdminRepo: updateDoctorProfile — uid=${updatedDoctor.id} '
          'admin=$adminId',
        );
      }

      // Check connectivity first
      try {
        final isOnline = await ConnectionService.checkConnection();
        if (!isOnline) {
          return const Left(NetworkConnectionFailure('لا يوجد اتصال بالإنترنت'));
        }
      } on Exception {
        // Continue if check throws
      }

      // 1. Check if email is duplicated
      if (updatedDoctor.email != previousDoctor.email &&
          updatedDoctor.email.isNotEmpty) {
        final emailQuery = await _users
            .where('email', isEqualTo: updatedDoctor.email)
            .get();
        final duplicateDocs = emailQuery.docs.where((doc) => doc.id != updatedDoctor.id);
        if (duplicateDocs.isNotEmpty) {
          return const Left(
            ServerFailure('فشل تحديث ملف الطبيب: البريد الإلكتروني مستخدم بالفعل بحساب آخر.'),
          );
        }
      }

      // 2. Check if phone number is duplicated (using format-agnostic variations)
      if (updatedDoctor.phoneNumber != previousDoctor.phoneNumber &&
          updatedDoctor.phoneNumber != null &&
          updatedDoctor.phoneNumber!.isNotEmpty) {
        final variations = _getPhoneVariations(updatedDoctor.phoneNumber!);
        if (variations.isNotEmpty) {
          final phoneQuery = await _users
              .where('phoneNumber', whereIn: variations)
              .get();
          final duplicateDocs = phoneQuery.docs.where((doc) => doc.id != updatedDoctor.id);
          if (duplicateDocs.isNotEmpty) {
            return const Left(
              ServerFailure('فشل تحديث ملف الطبيب: رقم الهاتف مستخدم بالفعل بحساب آخر.'),
            );
          }
        }
      }

      // Update only admin-editable fields directly (never overwrite
      // sensitive server-controlled fields: userType, isActive, createdAt, id).
      await _users.doc(updatedDoctor.id).update({
        'fullName': updatedDoctor.fullName,
        'email': updatedDoctor.email,
        'phoneNumber': updatedDoctor.phoneNumber,
        'licenseNumber': updatedDoctor.licenseNumber,
        'specializations': updatedDoctor.specializations,
        'biography': updatedDoctor.biography,
        'consultationFee': updatedDoctor.consultationFee,
        'consultationTypes': updatedDoctor.consultationTypes,
        'clinicName': updatedDoctor.clinicName,
        'clinicAddress': updatedDoctor.clinicAddress,
        'yearsOfExperience': updatedDoctor.yearsOfExperience,
        'workingHours': updatedDoctor.workingHours,
        'education': updatedDoctor.education,
        'certificates': updatedDoctor.certificates,
        'profileImage': updatedDoctor.profileImage,
      });

      // Build field diff for audit log
      final diff = AuditLogModel.diffUsers(previousDoctor, updatedDoctor);

      await _writeAuditLog(
        AuditLogModel(
          id: '',
          adminId: adminId,
          adminName: adminName,
          action: 'update_doctor_profile',
          targetId: updatedDoctor.id,
          targetType: 'doctor',
          timestamp: DateTime.now(),
          changes: diff,
        ),
      );

      if (kDebugMode) {
        debugPrint('✅ AdminRepo: updateDoctorProfile succeeded');
      }
      return const Right(unit);
    } on FirebaseException catch (e) {
      debugPrint('❌ AdminRepo: updateDoctorProfile error: ${e.code}');
      return Left(
        ServerFailure('فشل تحديث ملف الطبيب: ${e.message ?? e.code}'),
      );
    } on SocketException {
      return const Left(ServerFailure('لا يوجد اتصال بالإنترنت'));
    } on Exception catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  // ————————————————— Account status —————————————————

  @override
  Future<Either<Failure, Unit>> setAccountStatus({
    required String targetUserId,
    required bool isActive,
  }) async {
    try {
      if (kDebugMode) {
        debugPrint(
          '🔐 AdminRepo: Calling setAccountStatus CF — '
          'targetUserId=$targetUserId, isActive=$isActive',
        );
      }

      final callable = _functions.httpsCallable('setAccountStatus');
      await callable.call<dynamic>({
        'targetUserId': targetUserId,
        'isActive': isActive,
      });

      if (kDebugMode) {
        debugPrint('✅ AdminRepo: setAccountStatus succeeded');
      }
      return const Right(unit);
    } on FirebaseFunctionsException catch (e) {
      debugPrint(
        '❌ AdminRepo: setAccountStatus CF error: ${e.code} ${e.message}',
      );

      final message = switch (e.code) {
        'unauthenticated' => 'يجب تسجيل الدخول مرة أخرى لتنفيذ هذا الإجراء',
        'permission-denied' => 'ليس لديك صلاحية أدمن لتنفيذ هذا الإجراء',
        'invalid-argument' => 'بيانات غير صالحة، يرجى التحقق من المدخلات',
        'not-found' => 'المستخدم غير موجود في النظام',
        'internal' => 'حدث خطأ في الخادم، يرجى المحاولة لاحقاً',
        _ =>
          'فشل ${isActive ? 'تفعيل' : 'تعطيل'} الحساب: ${e.message ?? e.code}',
      };

      return Left(ServerFailure(message));
    } on SocketException {
      return const Left(ServerFailure('لا يوجد اتصال بالإنترنت'));
    } on Exception catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  // ————————————————— EMR (read-only) —————————————————

  @override
  Future<Either<Failure, List<Map<String, dynamic>>>> getPatientEmrHistory(
    String patientId,
  ) async {
    try {
      final isOnline = await ConnectionService.checkConnection();
      if (!isOnline) {
        return const Left(NetworkConnectionFailure('لا يوجد اتصال بالإنترنت'));
      }
    } on Exception {
      // Keep Firestore as the source of truth if the preflight check fails.
    }

    const emrCollections = [
      'prescriptions',
      'lab_requests',
      'radiology_requests',
      'device_requests',
      'emr_records',
      'internal_medicine_emrs',
      'physiotherapy_emrs',
      'nutrition_emrs',
      'appointments',
    ];

    try {
      if (kDebugMode) {
        debugPrint(
          '📋 AdminRepo: getPatientEmrHistory — patientId=$patientId',
        );
      }

      final results = <Map<String, dynamic>>[];

      await Future.wait(
        emrCollections.map((col) async {
          try {
            if (kDebugMode) {
              debugPrint('🔍 AdminRepo: Querying collection: $col');
            }

            final orderField = col == 'appointments'
                ? 'appointmentDate'
                : 'createdAt';

            final snap = await _firestore
                .collection(col)
                .where('patientId', isEqualTo: patientId)
                .orderBy(orderField, descending: true)
                .get();

            if (kDebugMode) {
              debugPrint('✅ AdminRepo: Found ${snap.docs.length} docs in $col');
            }

            for (final doc in snap.docs) {
              results.add({
                'collection': col,
                'id': doc.id,
                'data': doc.data(),
              });
            }
          } on FirebaseException catch (e) {
            if (kDebugMode) {
              debugPrint('⚠️ AdminRepo: Firebase error in $col: ${e.code}');
              debugPrint('   • Message: ${e.message}');
            }
          } on Exception catch (e) {
            if (kDebugMode) {
              debugPrint('❌ AdminRepo: Unexpected error in $col: $e');
            }
          }
        }),
      );

      if (kDebugMode) {
        debugPrint(
          '✅ AdminRepo: getPatientEmrHistory → ${results.length} records',
        );
      }
      return Right(results);
    } on SocketException {
      return const Left(ServerFailure('لا يوجد اتصال بالإنترنت'));
    } on Exception catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  // ————————————————— Audit logs —————————————————

  @override
  Stream<List<AuditLog>> watchAuditLogs({int pageSize = 50}) =>
      _auditLogs
          .orderBy('timestamp', descending: true)
          .limit(pageSize)
          .snapshots()
          .map(
            (snap) => snap.docs
                .map((doc) {
                  try {
                    return AuditLogModel.fromFirestore(doc);
                  } on Exception catch (e) {
                    debugPrint(
                      '⚠️ AdminRepo: Failed to parse audit_log ${doc.id}: $e',
                    );
                    return null;
                  }
                })
                .whereType<AuditLog>()
                .toList(),
          );

  @override
  Future<Either<Failure, PaginatedAuditLogsResult>> getAuditLogsPage({
    DocumentSnapshot<Object?>? lastDoc,
    int pageSize = 50,
  }) async {
    try {
      var query = _auditLogs
          .orderBy('timestamp', descending: true)
          .limit(pageSize + 1);
      if (lastDoc != null) {
        query = query.startAfterDocument(lastDoc);
      }
      final snap = await query.get();
      final hasMore = snap.docs.length > pageSize;
      final docs = hasMore ? snap.docs.sublist(0, pageSize) : snap.docs;
      final logs = docs
          .map((doc) {
            try {
              return AuditLogModel.fromFirestore(doc) as AuditLog?;
            } on Exception catch (e) {
              debugPrint(
                '⚠️ AdminRepo: Failed to parse audit_log ${doc.id}: $e',
              );
              return null;
            }
          })
          .whereType<AuditLog>()
          .toList();
      if (kDebugMode) {
        debugPrint(
          '📋 AdminRepo: getAuditLogsPage → ${logs.length} entries '
          '(hasMore=$hasMore, cursor=${lastDoc?.id})',
        );
      }
      return Right(
        PaginatedAuditLogsResult(
          logs: logs,
          hasMore: hasMore,
          lastDoc: docs.isNotEmpty ? docs.last : null,
        ),
      );
    } on FirebaseException catch (e) {
      return Left(ServerFailure('خطأ في جلب سجل المراجعة: ${e.message}'));
    } on SocketException {
      return const Left(ServerFailure('لا يوجد اتصال بالإنترنت'));
    } on Exception catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }
}
