import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/core/error/firestore_document_not_found_exception.dart';
import 'package:elajtech/features/admin/domain/entities/audit_log.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter/foundation.dart';

/// Firestore data model for audit log documents.
///
/// Maps to/from the `audit_logs` Firestore collection. Every admin action
/// should produce one document here via [toJson].
class AuditLogModel extends AuditLog {
  /// Creates an [AuditLogModel] with all required fields.
  const AuditLogModel({
    required super.id,
    required super.adminId,
    required super.adminName,
    required super.action,
    required super.targetId,
    required super.targetType,
    required super.timestamp,
    super.changes,
    super.metadata,
  });

  /// Parses a Firestore document into an [AuditLogModel].
  ///
  /// - [timestamp] stored as Firestore [Timestamp] is converted to [DateTime].
  /// - Missing optional fields default to `null`.
  factory AuditLogModel.fromFirestore(DocumentSnapshot doc) {
    // Guard 1: document existence
    if (!doc.exists) {
      throw FirestoreDocumentNotFoundException(
        'AuditLog document ${doc.id} does not exist',
      );
    }
    // Guard 2: null data check
    final data = doc.data() as Map<String, dynamic>?;
    if (data == null) {
      throw FirestoreDocumentNotFoundException(
        'AuditLog document ${doc.id} has no data',
      );
    }

    // Guard 3: parse inside try-catch
    try {
      return AuditLogModel(
        id: doc.id,
        adminId: data['adminId'] as String? ?? '',
        adminName: data['adminName'] as String? ?? '',
        action: data['action'] as String? ?? '',
        targetId: data['targetId'] as String? ?? '',
        targetType: data['targetType'] as String? ?? '',
        timestamp: data['timestamp'] is Timestamp
            ? (data['timestamp'] as Timestamp).toDate()
            : DateTime.now(),
        changes: data['changes'] as Map<String, dynamic>?,
        metadata: data['metadata'] as Map<String, dynamic>?,
      );
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint('[AuditLogModel.fromFirestore] Parse error ${doc.id}: $error');
        debugPrint('[AuditLogModel.fromFirestore] StackTrace: $stackTrace');
      }
      rethrow;
    }
  }

  /// Serializes this log entry to a Firestore-compatible map.
  ///
  /// [timestamp] is written as a [FieldValue.serverTimestamp] sentinel so
  /// Firestore sets the exact server time rather than relying on the device clock.
  /// Pass [useServerTimestamp] = true when creating new documents.
  Map<String, dynamic> toJson({bool useServerTimestamp = true}) => {
    'adminId': adminId,
    'adminName': adminName,
    'action': action,
    'targetId': targetId,
    'targetType': targetType,
    'timestamp': useServerTimestamp
        ? FieldValue.serverTimestamp()
        : Timestamp.fromDate(timestamp),
    if (changes != null) 'changes': changes,
    if (metadata != null) 'metadata': metadata,
  };

  static const _sensitiveFields = {
    'profileImage',
    'fcmToken',
    'phoneNumber',
    'password',
  };

  /// Builds the field-level diff between [previous] and [updated] UserModels.
  ///
  /// Only top-level scalar fields that differ are included. Returns a map of:
  /// ```json
  /// { "fieldName": { "before": "oldValue", "after": "newValue" } }
  /// ```
  static Map<String, dynamic> diffUsers(
    UserModel previous,
    UserModel updated,
  ) {
    final prev = previous.toJson();
    final next = updated.toJson();
    final diff = <String, dynamic>{};
    for (final key in next.keys) {
      if (prev[key] != next[key]) {
        if (_sensitiveFields.contains(key)) {
          diff[key] = {'before': '[CHANGED]', 'after': '[UPDATED]'};
        } else {
          diff[key] = {'before': prev[key], 'after': next[key]};
        }
      }
    }
    return diff;
  }
}
