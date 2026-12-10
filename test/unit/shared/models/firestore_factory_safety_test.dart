// Test doubles intentionally implement the sealed Firestore snapshot API so
// factory guard branches can be exercised without a live Firestore document.
// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/core/error/firestore_document_not_found_exception.dart';
import 'package:elajtech/features/admin/data/models/audit_log_model.dart';
import 'package:elajtech/features/doctor/medical_records/data/models/physiotherapy_emr_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _MissingSnapshot implements DocumentSnapshot<Map<String, dynamic>> {
  _MissingSnapshot(this.id);

  @override
  final String id;

  @override
  bool get exists => false;

  @override
  Map<String, dynamic>? data() => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NullDataSnapshot implements DocumentSnapshot<Map<String, dynamic>> {
  _NullDataSnapshot(this.id);

  @override
  final String id;

  @override
  bool get exists => true;

  @override
  Map<String, dynamic>? data() => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Firestore factory safety', () {
    test('AuditLogModel rejects missing and null-data documents', () {
      expect(
        () => AuditLogModel.fromFirestore(_MissingSnapshot('audit-missing')),
        throwsA(isA<FirestoreDocumentNotFoundException>()),
      );

      expect(
        () => AuditLogModel.fromFirestore(_NullDataSnapshot('audit-null')),
        throwsA(isA<FirestoreDocumentNotFoundException>()),
      );
    });

    test('PhysiotherapyEMRModel rejects missing and null-data documents', () {
      expect(
        () => PhysiotherapyEMRModel.fromFirestore(
          _MissingSnapshot('physio-missing'),
        ),
        throwsA(isA<FirestoreDocumentNotFoundException>()),
      );

      expect(
        () => PhysiotherapyEMRModel.fromFirestore(
          _NullDataSnapshot('physio-null'),
        ),
        throwsA(isA<FirestoreDocumentNotFoundException>()),
      );
    });
  });
}
