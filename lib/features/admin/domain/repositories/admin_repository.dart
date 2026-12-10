import 'package:cloud_firestore/cloud_firestore.dart'
    show DocumentSnapshot, FirebaseFirestore;
import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/admin/domain/entities/audit_log.dart';
import 'package:elajtech/shared/models/user_model.dart';

/// Result of a paginated user list query.
class PaginatedUsersResult {
  const PaginatedUsersResult({
    required this.users,
    required this.hasMore,
    this.lastDoc,
  });

  final List<UserModel> users;
  final bool hasMore;
  final DocumentSnapshot<Object?>? lastDoc;
}

/// Result of a single audit log page fetch.
class PaginatedAuditLogsResult {
  const PaginatedAuditLogsResult({
    required this.logs,
    required this.hasMore,
    this.lastDoc,
  });

  final List<AuditLog> logs;
  final bool hasMore;
  final DocumentSnapshot<Object?>? lastDoc;
}

/// Abstract repository interface for all admin-only operations.
///
/// This repository is the single point of truth for admin actions.
/// All implementations MUST:
/// - Write to the `audit_logs` Firestore collection after every mutation.
/// - Use the `elajtech` Firestore database (via injected [FirebaseFirestore]).
/// - Return [Either<Failure, T>] — never throw directly to the caller.
///
/// **Dependency Injection:**
/// ```dart
/// final adminRepo = getIt<AdminRepository>();
/// ```
abstract class AdminRepository {
  // ───────────────────────────── Doctors ────────────────────────────────────

  /// Returns a page of users with `userType == 'doctor'` from Firestore.
  ///
  /// Pass [lastDoc] from a previous result to fetch the next page.
  /// [pageSize] controls the number of documents per page (default 20).
  Future<Either<Failure, PaginatedUsersResult>> getAllDoctors({
    DocumentSnapshot<Object?>? lastDoc,
    int pageSize = 20,
  });

  /// Returns a page of users with `userType == 'patient'` from Firestore.
  ///
  /// Pass [lastDoc] from a previous result to fetch the next page.
  /// [pageSize] controls the number of documents per page (default 20).
  Future<Either<Failure, PaginatedUsersResult>> getAllPatients({
    DocumentSnapshot<Object?>? lastDoc,
    int pageSize = 20,
  });

  /// Creates a new doctor account in Firebase Auth + Firestore and logs
  /// the action to `audit_logs`.
  ///
  /// Returns the newly created doctor's Firebase Auth UID on success.
  ///
  /// [adminId] and [adminName] are the acting admin's credentials used
  /// for the audit log entry.
  Future<Either<Failure, String>> createDoctor({
    required UserModel doctor,
    required String password,
    required String adminId,
    required String adminName,
  });

  /// Updates admin-managed doctor profile fields in Firestore and writes
  /// a field-level diff to `audit_logs`.
  ///
  /// [updatedDoctor] should contain all final field values.
  /// [previousDoctor] is used to compute the diff for the audit log.
  Future<Either<Failure, Unit>> updateDoctorProfile({
    required UserModel updatedDoctor,
    required UserModel previousDoctor,
    required String adminId,
    required String adminName,
  });

  // ───────────────────────────── Account Status ──────────────────────────────

  /// Activates or deactivates a user account.
  ///
  /// This call:
  /// 1. Invokes the `setAccountStatus` Cloud Function (europe-west1 region)
  ///    which disables/enables the Firebase Auth account.
  /// 2. Updates `isActive` on the Firestore `users` document.
  /// 3. Writes to `audit_logs`.
  ///
  /// The Cloud Function must be called because only Firebase Admin SDK
  /// (server-side) can disable Auth accounts.
  Future<Either<Failure, Unit>> setAccountStatus({
    required String targetUserId,
    required bool isActive,
  });

  // ───────────────────────────── EMR ────────────────────────────────────────

  /// Retrieves all EMR records across all collections for a given patient.
  ///
  /// Returns a list of maps with a `collection` key (e.g. 'prescriptions')
  /// and a `data` key containing the document data.
  ///
  /// Admin has read-only access; this method never writes.
  Future<Either<Failure, List<Map<String, dynamic>>>> getPatientEmrHistory(
    String patientId,
  );

  // ───────────────────────────── Audit ──────────────────────────────────────

  /// Real-time stream of the most recent `pageSize` audit log entries,
  /// ordered by timestamp desc.
  ///
  /// The stream only covers the **first page**. To load earlier entries use
  /// [getAuditLogsPage] with a `lastDoc` cursor.
  Stream<List<AuditLog>> watchAuditLogs({int pageSize = 50});

  /// Fetches one page of audit log entries ordered by timestamp desc.
  ///
  /// Pass [lastDoc] from a previous result to retrieve the next page.
  Future<Either<Failure, PaginatedAuditLogsResult>> getAuditLogsPage({
    DocumentSnapshot<Object?>? lastDoc,
    int pageSize = 50,
  });
}
