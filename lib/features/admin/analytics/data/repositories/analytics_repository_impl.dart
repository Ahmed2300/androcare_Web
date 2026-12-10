import 'dart:math';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:dartz/dartz.dart';
import 'package:elajtech/core/errors/failures.dart';
import 'package:elajtech/features/admin/analytics/data/models/admin_alert_model.dart';
import 'package:elajtech/features/admin/analytics/data/models/doctor_analytics_model.dart';
import 'package:elajtech/features/admin/analytics/data/models/platform_summary_model.dart';
import 'package:elajtech/features/admin/analytics/domain/entities/admin_alert.dart';
import 'package:elajtech/features/admin/analytics/domain/entities/date_range.dart';
import 'package:elajtech/features/admin/analytics/domain/entities/doctor_analytics.dart';
import 'package:elajtech/features/admin/analytics/domain/entities/platform_summary.dart';
import 'package:elajtech/features/admin/analytics/domain/repositories/analytics_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

/// تنفيذ مستودع التحليلات — calls Cloud Functions for all analytics data.
@LazySingleton(as: AnalyticsRepository)
class AnalyticsRepositoryImpl implements AnalyticsRepository {
  const AnalyticsRepositoryImpl(this._functions);

  final FirebaseFunctions _functions;

  static const _maxRetryAttempts = 2;

  Future<Map<String, dynamic>> _callJson(
    String functionName,
    Map<String, dynamic> payload,
  ) async {
    for (var attempt = 0; attempt <= _maxRetryAttempts; attempt++) {
      try {
        final result = await _functions
            .httpsCallable(functionName)
            .call<Map<String, dynamic>>(payload);
        return Map<String, dynamic>.from(result.data as Map);
      } on FirebaseFunctionsException catch (e) {
        if (!_isTransient(e.code) || attempt == _maxRetryAttempts) {
          rethrow;
        }
        await Future<void>.delayed(_backoffDelay(attempt));
      }
    }

    throw StateError('Cloud Function call failed');
  }

  static bool _isTransient(String code) => switch (code) {
    'deadline-exceeded' || 'resource-exhausted' || 'unavailable' => true,
    _ => false,
  };

  static Duration _backoffDelay(int attempt) {
    final base = 250 * (1 << attempt);
    final jitter = Random().nextInt(100);
    return Duration(milliseconds: base + jitter);
  }

  static Failure _mapFunctionsFailure(
    FirebaseFunctionsException e,
    String fallback,
  ) => switch (e.code) {
    'not-found' => Failure.app(e.message ?? 'البيانات المطلوبة غير موجودة'),
    'permission-denied' => Failure.app(e.message ?? 'ليست لديك صلاحية الوصول'),
    'unauthenticated' => Failure.app(e.message ?? 'يرجى تسجيل الدخول مجدداً'),
    'internal' => Failure.unexpected(e.message ?? fallback),
    'unavailable' || 'deadline-exceeded' || 'resource-exhausted' =>
      Failure.network(e.message ?? 'تعذر الاتصال بالخدمة، حاول مرة أخرى'),
    _ => Failure.firestore(e.message ?? fallback),
  };

  static void _debugLog(String message, [StackTrace? stackTrace]) {
    if (!kDebugMode) {
      return;
    }
    debugPrint(message);
    if (stackTrace != null) {
      debugPrint(stackTrace.toString());
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // getPlatformSummary
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Future<Either<Failure, PlatformSummary>> getPlatformSummary({
    required DateTime periodStart,
    required DateTime periodEnd,
    String? specialtyFilter,
  }) async {
    try {
      final data = await _callJson('getPlatformSummary', {
        'periodStart': periodStart.toIso8601String(),
        'periodEnd': periodEnd.toIso8601String(),
        'specialtyFilter': specialtyFilter,
      });
      final period = AnalyticsDateRange(start: periodStart, end: periodEnd);
      return Right(PlatformSummaryModel.fromJson(data).toDomain(period));
    } on FirebaseFunctionsException catch (e, st) {
      _debugLog(
        '[AnalyticsRepository] getPlatformSummary error: ${e.code} ${e.message}',
        st,
      );
      return Left(_mapFunctionsFailure(e, 'Failed to load platform summary'));
    } on Object catch (e, st) {
      _debugLog('[AnalyticsRepository] getPlatformSummary unexpected: $e', st);
      return Left(Failure.unexpected(e.toString()));
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // getDoctorsOverview
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Future<Either<Failure, DoctorsOverviewResult>> getDoctorsOverview({
    required DateTime periodStart,
    required DateTime periodEnd,
    required String sortBy,
    required String sortOrder,
    required int pageSize,
    String? specialtyFilter,
    String? statusFilter,
    String? searchQuery,
    String? cursor,
  }) async {
    try {
      final data = await _callJson('getDoctorsOverview', {
        'periodStart': periodStart.toIso8601String(),
        'periodEnd': periodEnd.toIso8601String(),
        'sortBy': sortBy,
        'sortOrder': sortOrder,
        'pageSize': pageSize,
        'specialtyFilter': specialtyFilter,
        'statusFilter': statusFilter,
        'searchQuery': searchQuery,
        'cursor': cursor,
      });
      final period = AnalyticsDateRange(start: periodStart, end: periodEnd);

      final doctorsRaw = data['doctors'] as List<dynamic>? ?? [];
      final doctors = doctorsRaw
          .map(
            (e) => DoctorAnalyticsModel.fromOverviewJson(
              Map<String, dynamic>.from(e as Map),
            ).toDomain(period),
          )
          .toList();

      return Right(
        DoctorsOverviewResult(
          doctors: doctors,
          hasMore: data['hasMore'] as bool? ?? false,
          nextCursor: data['nextCursor'] as String?,
        ),
      );
    } on FirebaseFunctionsException catch (e, st) {
      _debugLog(
        '[AnalyticsRepository] getDoctorsOverview error: ${e.code} ${e.message}',
        st,
      );
      return Left(_mapFunctionsFailure(e, 'Failed to load doctors overview'));
    } on Object catch (e, st) {
      _debugLog('[AnalyticsRepository] getDoctorsOverview unexpected: $e', st);
      return Left(Failure.unexpected(e.toString()));
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Stubs for phases 4-9
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Future<Either<Failure, DoctorAnalytics>> getDoctorDetail({
    required String doctorId,
    required DateTime periodStart,
    required DateTime periodEnd,
  }) async {
    try {
      final data = await _callJson('getDoctorAnalyticsDetail', {
        'doctorId': doctorId,
        'periodStart': periodStart.toIso8601String(),
        'periodEnd': periodEnd.toIso8601String(),
      });
      final period = AnalyticsDateRange(start: periodStart, end: periodEnd);
      return Right(DoctorAnalyticsModel.fromDetailJson(data).toDomain(period));
    } on FirebaseFunctionsException catch (e, st) {
      _debugLog(
        '[AnalyticsRepository] getDoctorDetail error: ${e.code} ${e.message}',
        st,
      );
      return Left(
        _mapFunctionsFailure(e, 'Failed to load doctor analytics detail'),
      );
    } on Object catch (e, st) {
      _debugLog('[AnalyticsRepository] getDoctorDetail unexpected: $e', st);
      return Left(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Either<Failure, TimeSeriesResult>> getDoctorTimeSeries({
    required String doctorId,
    required DateTime periodStart,
    required DateTime periodEnd,
    required String granularity,
  }) async {
    try {
      final data = await _callJson('getDoctorAnalyticsDetail', {
        'doctorId': doctorId,
        'periodStart': periodStart.toIso8601String(),
        'periodEnd': periodEnd.toIso8601String(),
        'granularity': granularity,
      });
      return Right(_parseTimeSeries(data['timeSeriesData']));
    } on FirebaseFunctionsException catch (e, st) {
      _debugLog(
        '[AnalyticsRepository] getDoctorTimeSeries error: ${e.code} ${e.message}',
        st,
      );
      return Left(_mapFunctionsFailure(e, 'Failed to load time-series data'));
    } on Object catch (e, st) {
      _debugLog('[AnalyticsRepository] getDoctorTimeSeries unexpected: $e', st);
      return Left(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<AdminAlert>>> getAdminAlerts({
    bool includeRead = false,
    int limit = 50,
  }) async {
    try {
      final data = await _callJson('getAdminAlerts', {
        'includeRead': includeRead,
        'limit': limit,
      });
      final rawAlerts = data['alerts'] as List<dynamic>? ?? const [];
      return Right(
        rawAlerts
            .map(
              (item) => AdminAlertModel.fromJson(
                Map<String, dynamic>.from(item as Map),
              ).toDomain(),
            )
            .toList(),
      );
    } on FirebaseFunctionsException catch (e, st) {
      _debugLog(
        '[AnalyticsRepository] getAdminAlerts error: ${e.code} ${e.message}',
        st,
      );
      return Left(_mapFunctionsFailure(e, 'Failed to load alerts'));
    } on Object catch (e, st) {
      _debugLog('[AnalyticsRepository] getAdminAlerts unexpected: $e', st);
      return Left(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Either<Failure, Unit>> acknowledgeAlert(String alertId) async =>
      _acknowledgeAlert(alertId);

  Future<Either<Failure, Unit>> _acknowledgeAlert(String alertId) async {
    try {
      await _callJson('acknowledgeAlert', {
        'alertId': alertId,
      });
      return const Right(unit);
    } on FirebaseFunctionsException catch (e, st) {
      _debugLog(
        '[AnalyticsRepository] acknowledgeAlert error: ${e.code} ${e.message}',
        st,
      );
      return Left(_mapFunctionsFailure(e, 'Failed to acknowledge alert'));
    } on Object catch (e, st) {
      _debugLog('[AnalyticsRepository] acknowledgeAlert unexpected: $e', st);
      return Left(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<SpecialtyBreakdown>>> getSpecialtyBreakdown({
    required String doctorId,
    required DateTime periodStart,
    required DateTime periodEnd,
    String? clinicType,
  }) async {
    try {
      final data = await _callJson('getDoctorAnalyticsDetail', {
        'doctorId': doctorId,
        'periodStart': periodStart.toIso8601String(),
        'periodEnd': periodEnd.toIso8601String(),
        'clinicType': clinicType,
      });
      return Right(_parseSpecialtyBreakdown(data['specialtyBreakdown']));
    } on FirebaseFunctionsException catch (e, st) {
      _debugLog(
        '[AnalyticsRepository] getSpecialtyBreakdown error: ${e.code} ${e.message}',
        st,
      );
      return Left(
        _mapFunctionsFailure(e, 'Failed to load specialty breakdown'),
      );
    } on Object catch (e, st) {
      _debugLog(
        '[AnalyticsRepository] getSpecialtyBreakdown unexpected: $e',
        st,
      );
      return Left(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Either<Failure, PatientRetention>> getPatientRetention({
    required String doctorId,
  }) async {
    try {
      final now = DateTime.now().toUtc();
      final start = DateTime.utc(now.year - 5, now.month, now.day);
      final data = await _callJson('getDoctorAnalyticsDetail', {
        'doctorId': doctorId,
        'periodStart': start.toIso8601String(),
        'periodEnd': now.toIso8601String(),
      });
      return Right(_parsePatientRetention(data['patientRetention']));
    } on FirebaseFunctionsException catch (e, st) {
      _debugLog(
        '[AnalyticsRepository] getPatientRetention error: ${e.code} ${e.message}',
        st,
      );
      return Left(_mapFunctionsFailure(e, 'Failed to load patient retention'));
    } on Object catch (e, st) {
      _debugLog('[AnalyticsRepository] getPatientRetention unexpected: $e', st);
      return Left(Failure.unexpected(e.toString()));
    }
  }

  static TimeSeriesResult _parseTimeSeries(Object? raw) {
    final json = Map<String, dynamic>.from((raw as Map?) ?? const {});
    final comparison = Map<String, dynamic>.from(
      (json['comparison'] as Map?) ?? const {},
    );
    final changePercent = Map<String, dynamic>.from(
      (comparison['changePercent'] as Map?) ?? const {},
    );
    final points = (json['dataPoints'] as List<dynamic>? ?? const []).map((
      item,
    ) {
      final point = Map<String, dynamic>.from(item as Map);
      return TimeSeriesPoint(
        date:
            DateTime.tryParse(point['date']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        appointments: (point['appointments'] as num?)?.toInt() ?? 0,
        revenue: (point['revenue'] as num?)?.toDouble() ?? 0,
        performanceScore: (point['performanceScore'] as num?)?.toDouble() ?? 0,
        completionRate: (point['completionRate'] as num?)?.toDouble() ?? 0,
        isMarker: point['isMarker'] as bool? ?? false,
      );
    }).toList();

    return TimeSeriesResult(
      granularity: json['granularity']?.toString() ?? 'monthly',
      dataPoints: points,
      hasComparison: json['hasComparison'] as bool? ?? false,
      appointmentsChangePercent: (changePercent['appointments'] as num?)
          ?.toDouble(),
      revenueChangePercent: (changePercent['revenue'] as num?)?.toDouble(),
    );
  }

  static PatientRetention _parsePatientRetention(Object? raw) {
    final json = Map<String, dynamic>.from((raw as Map?) ?? const {});
    return PatientRetention(
      retentionRate: (json['retentionRate'] as num?)?.toDouble() ?? 0,
      totalUniquePatients: (json['totalUniquePatients'] as num?)?.toInt() ?? 0,
      returningPatients: (json['returningPatients'] as num?)?.toInt() ?? 0,
      hasSufficientData: json['hasSufficientData'] as bool? ?? false,
    );
  }

  static List<SpecialtyBreakdown> _parseSpecialtyBreakdown(Object? raw) {
    final items = raw is List<dynamic> ? raw : const <dynamic>[];
    return items.map((item) {
      final json = Map<String, dynamic>.from(item as Map);
      return SpecialtyBreakdown(
        type: (json['type'] ?? json['serviceType'] ?? '').toString(),
        clinicType: (json['clinicType'] ?? '').toString(),
        count: (json['count'] as num?)?.toInt() ?? 0,
        percentage: (json['percentage'] as num?)?.toDouble() ?? 0,
      );
    }).toList();
  }
}
