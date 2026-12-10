import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/core/error/firestore_document_not_found_exception.dart';
import 'package:elajtech/features/doctor/medical_records/domain/entities/physiotherapy_emr.dart';
import 'package:flutter/foundation.dart';

/// Physical Therapy EMR Model for Firestore serialization
///
/// Handles conversion between Firestore documents and PhysiotherapyEMR entities
class PhysiotherapyEMRModel {
  /// Convert PhysiotherapyEMR entity to Firestore document
  static Map<String, dynamic> toFirestore(PhysiotherapyEMR emr) {
    return {
      'id': emr.id,
      'patientId': emr.patientId,
      'doctorId': emr.doctorId,
      'doctorName': emr.doctorName,
      'appointmentId': emr.appointmentId,
      'visitDate': Timestamp.fromDate(emr.visitDate),
      'createdAt': Timestamp.fromDate(emr.createdAt),

      // 8 Checklist Sections
      'basics': emr.basics,
      'painAssessment': emr.painAssessment,
      'functionalAssessment': emr.functionalAssessment,
      'systemsReview': emr.systemsReview,
      'rangeOfMotion': emr.rangeOfMotion,
      'strengthAssessment': emr.strengthAssessment,
      'devicesEquipment': emr.devicesEquipment,
      'treatmentPlan': emr.treatmentPlan,

      // Unified Text Fields
      'primaryDiagnosis': emr.primaryDiagnosis,
      'managementPlan': emr.managementPlan,

      // Metadata
      'specialization': emr.specialization,
    };
  }

  /// Convert Firestore document to PhysiotherapyEMR entity
  static PhysiotherapyEMR fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    // Guard 1: document existence
    if (!snapshot.exists) {
      throw FirestoreDocumentNotFoundException(
        'PhysiotherapyEMRModel document ${snapshot.id} does not exist',
      );
    }

    // Guard 2: null data check
    final data = snapshot.data();
    if (data == null) {
      throw FirestoreDocumentNotFoundException(
        'PhysiotherapyEMRModel document ${snapshot.id} has null data',
      );
    }

    if (kDebugMode) {
      debugPrint('📄 [PhysiotherapyEMRModel] Parsing document: ${snapshot.id}');
    }

    // Guard 3: parse inside try-catch
    try {
      return PhysiotherapyEMR(
        id: data['id'] as String,
        patientId: data['patientId'] as String,
        doctorId: data['doctorId'] as String,
        doctorName: data['doctorName'] as String,
        appointmentId: data['appointmentId'] as String,
        visitDate: (data['visitDate'] as Timestamp).toDate(),
        createdAt: (data['createdAt'] as Timestamp).toDate(),

        // 8 Checklist Sections
        basics: _parseMap(data['basics']),
        painAssessment: _parseMap(data['painAssessment']),
        functionalAssessment: _parseMap(data['functionalAssessment']),
        systemsReview: _parseMap(data['systemsReview']),
        rangeOfMotion: _parseMap(data['rangeOfMotion']),
        strengthAssessment: _parseMap(data['strengthAssessment']),
        devicesEquipment: _parseMap(data['devicesEquipment']),
        treatmentPlan: _parseMap(data['treatmentPlan']),

        // Unified Text Fields
        primaryDiagnosis: data['primaryDiagnosis'] as String?,
        managementPlan: data['managementPlan'] as String?,

        // Metadata
        specialization:
            data['specialization'] as String? ??
            'عيادة العلاج الطبيعي والتأهيل',
      );
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint(
          '[PhysiotherapyEMRModel.fromFirestore] Parse error ${snapshot.id}: $e',
        );
        debugPrint(
          '[PhysiotherapyEMRModel.fromFirestore] StackTrace: $stackTrace',
        );
      }
      rethrow;
    }
  }

  /// Helper to parse `Map<String, List<String>>` from Firestore.
  static Map<String, List<String>> _parseMap(dynamic data) {
    if (data == null) return <String, List<String>>{};

    final map = data as Map<String, dynamic>;
    return map.map(
      (key, value) => MapEntry(
        key,
        (value as List<dynamic>).map((e) => e as String).toList(),
      ),
    );
  }
}
