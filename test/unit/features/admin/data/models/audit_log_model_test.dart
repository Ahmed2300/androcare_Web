// Test doubles intentionally implement the sealed Firestore snapshot API so
// factory guard branches can be exercised without a live Firestore document.
// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/core/error/firestore_document_not_found_exception.dart';
import 'package:elajtech/features/admin/data/models/audit_log_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuditLogModel.fromFirestore', () {
    // T009 — Guard 1
    test(
        'fromFirestore_missingDoc_throwsFirestoreDocumentNotFoundException',
        () async {
      final firestore = FakeFirebaseFirestore();
      final snapshot = await firestore
          .collection('audit_logs')
          .doc('missing')
          .get();

      expect(
        () => AuditLogModel.fromFirestore(snapshot),
        throwsA(isA<FirestoreDocumentNotFoundException>()),
      );
    });

    // T009b — Guard 3: malformed data, log contains doc.id
    test('fromFirestore_malformedData_logContainsDocId', () async {
      final firestore = FakeFirebaseFirestore();
      await firestore.collection('audit_logs').doc('audit-bad-doc').set({
        'adminId': 'admin-1',
        'action': 'update',
        'targetId': 'target-1',
        'targetType': 'user',
        'changes': 'not-a-map', // wrong type — causes TypeError
      });

      final snapshot = await firestore
          .collection('audit_logs')
          .doc('audit-bad-doc')
          .get();

      final capturedLogs = <String>[];
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) capturedLogs.add(message);
      };

      expect(
        () => AuditLogModel.fromFirestore(snapshot),
        throwsA(isA<TypeError>()),
      );

      // Verify doc.id appears in at least one log line
      final hasDocId = capturedLogs.any((log) => log.contains('audit-bad-doc'));
      expect(
        hasDocId,
        isTrue,
        reason: 'Parse error log must include the document ID for traceability',
      );
    });

    // T009c — valid document
    test('fromFirestore_validDoc_returnsAuditLog', () async {
      final firestore = FakeFirebaseFirestore();
      await firestore.collection('audit_logs').doc('log-1').set({
        'adminId': 'admin-1',
        'adminName': 'Admin',
        'action': 'update',
        'targetId': 'target-1',
        'targetType': 'user',
        'timestamp': Timestamp.fromDate(DateTime.utc(2026)),
      });

      final snapshot = await firestore
          .collection('audit_logs')
          .doc('log-1')
          .get();
      final parsed = AuditLogModel.fromFirestore(snapshot);

      expect(parsed.id, 'log-1');
      expect(parsed.adminId, 'admin-1');
      expect(parsed.action, 'update');
    });

    // Guard 2 — null data stub (exists=true, data()=null)
    test(
        'fromFirestore_nullData_throwsFirestoreDocumentNotFoundException',
        () {
      final stub = _NullDataSnapshot('null-data-doc');
      expect(
        () => AuditLogModel.fromFirestore(stub),
        throwsA(isA<FirestoreDocumentNotFoundException>()),
      );
    });
  });
}

/// Stub DocumentSnapshot that returns exists=true but data()=null.
class _NullDataSnapshot implements DocumentSnapshot<Map<String, dynamic>> {
  _NullDataSnapshot(this._id);
  final String _id;

  @override
  String get id => _id;

  @override
  bool get exists => true;

  @override
  Map<String, dynamic>? data() => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
