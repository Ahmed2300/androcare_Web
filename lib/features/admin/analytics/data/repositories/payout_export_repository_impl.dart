import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:dartz/dartz.dart';
import 'package:elajtech/core/errors/failures.dart';
import 'package:elajtech/features/admin/analytics/data/models/payout_report_model.dart';
import 'package:elajtech/features/admin/analytics/data/repositories/payout_export_generator.dart'
    deferred as export_gen;
import 'package:elajtech/features/admin/analytics/domain/entities/payout_report.dart';
import 'package:elajtech/features/admin/analytics/domain/repositories/payout_export_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

/// تنفيذ مستودع تصدير المستحقات — calls exportPayoutReport CF, generates PDF/Excel.
///
/// Deferred-loads PDF and Excel generation via [export_gen] so `pdf`,
/// `printing`, and `syncfusion_flutter_xlsio` are excluded from the initial
/// web bundle.
@LazySingleton(as: PayoutExportRepository)
class PayoutExportRepositoryImpl implements PayoutExportRepository {
  const PayoutExportRepositoryImpl(this._functions);

  final FirebaseFunctions _functions;

  // ─────────────────────────────────────────────────────────────────────────
  // getPayoutReportData
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Future<Either<Failure, PayoutReport>> getPayoutReportData({
    required String doctorId,
    required int year,
    required int month,
  }) async {
    try {
      final result = await _functions
          .httpsCallable('exportPayoutReport')
          .call<Map<String, dynamic>>({
            'doctorId': doctorId,
            'year': year,
            'month': month,
          });

      final data = Map<String, dynamic>.from(result.data as Map);
      if (kDebugMode) {
        debugPrint(
          '[PayoutExport] getPayoutReportData doctorId=$doctorId year=$year month=$month entries=${(data['entries'] as List?)?.length ?? 0}',
        );
      }
      return Right(PayoutReportModel.fromCfResponse(data).toDomain());
    } on FirebaseFunctionsException catch (e, st) {
      _debugLog(
        '[PayoutExport] getPayoutReportData error: ${e.code} ${e.message}',
        st,
      );
      if (e.code == 'not-found') {
        return const Left(Failure.app('لا توجد بيانات لهذه الفترة'));
      }
      return Left(
        Failure.firestore(e.message ?? 'Failed to load payout report'),
      );
    } on Object catch (e, st) {
      _debugLog('[PayoutExport] getPayoutReportData unexpected: $e', st);
      return Left(Failure.unexpected(e.toString()));
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // generatePdf
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Future<Either<Failure, String>> generatePdf(PayoutReport report) async {
    try {
      await export_gen.loadLibrary();
      final bytes = await export_gen.generatePayoutPdfBytes(report);
      final fileName =
          'payout_${report.doctorId}_${report.period.start.year}_${report.period.start.month}.pdf';
      await export_gen.sharePayoutPdfBytes(bytes: bytes, fileName: fileName);
      final path = await _resolveFilePath(fileName);
      final file = File(path);
      await file.writeAsBytes(bytes);

      if (kDebugMode) {
        debugPrint('[PayoutExport] PDF saved: $path');
      }
      return Right(path);
    } on Object catch (e, st) {
      _debugLog('[PayoutExport] generatePdf error: $e', st);
      return Left(Failure.unexpected(e.toString()));
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // generateExcel
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Future<Either<Failure, String>> generateExcel(PayoutReport report) async {
    try {
      await export_gen.loadLibrary();
      final bytes = export_gen.generatePayoutExcelBytes(report);

      final path = await _resolveFilePath(
        'payout_${report.doctorId}_${report.period.start.year}_${report.period.start.month}.xlsx',
      );
      final file = File(path);
      await file.writeAsBytes(bytes);

      if (kDebugMode) {
        debugPrint('[PayoutExport] Excel saved: $path');
      }
      return Right(path);
    } on Object catch (e, st) {
      _debugLog('[PayoutExport] generateExcel error: $e', st);
      return Left(Failure.unexpected(e.toString()));
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // recordPayout
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Future<Either<Failure, Unit>> recordPayout({
    required String doctorId,
    required double amount,
    String? note,
  }) async {
    try {
      if (kDebugMode) {
        debugPrint(
          '[PayoutExport] recordPayout doctorId=$doctorId amount=$amount',
        );
      }
      await _functions.httpsCallable('recordPayout').call<Map<String, dynamic>>(
        {
          'doctorId': doctorId,
          'amount': amount,
          'currency': 'SAR',
          'note': note,
        },
      );
      return const Right(unit);
    } on FirebaseFunctionsException catch (e, st) {
      _debugLog(
        '[PayoutExport] recordPayout error: ${e.code} ${e.message}',
        st,
      );
      return Left(Failure.firestore(e.message ?? 'Failed to record payout'));
    } on Object catch (e, st) {
      _debugLog('[PayoutExport] recordPayout unexpected: $e', st);
      return Left(Failure.unexpected(e.toString()));
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Helpers
  // ─────────────────────────────────────────────────────────────────────────

  Future<String> _resolveFilePath(String fileName) async {
    return '${Directory.systemTemp.path}/$fileName';
  }

  static void _debugLog(String message, [StackTrace? stackTrace]) {
    if (!kDebugMode) {
      return;
    }
    debugPrint(message);
    if (stackTrace != null) {
      debugPrint(stackTrace.toString());
    }
  }
}
