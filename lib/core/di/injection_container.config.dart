// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// InjectableConfigGenerator
// **************************************************************************

// ignore_for_file: type=lint
// coverage:ignore-file

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:cloud_firestore/cloud_firestore.dart' as _i974;
import 'package:cloud_functions/cloud_functions.dart' as _i809;
import 'package:elajtech/core/auth/clinic_access_resolver.dart' as _i838;
import 'package:elajtech/core/data/repositories/admin_approval_repository.dart'
    as _i468;
import 'package:elajtech/core/data/repositories/admin_approval_repository_impl.dart'
    as _i501;
import 'package:elajtech/core/data/repositories/doctor_registration_repository.dart'
    as _i56;
import 'package:elajtech/core/data/repositories/doctor_registration_repository_impl.dart'
    as _i155;
import 'package:elajtech/core/di/core_module.dart' as _i35;
import 'package:elajtech/core/di/firebase_module.dart' as _i859;
import 'package:elajtech/core/domain/usecases/approve_doctor_usecase.dart'
    as _i421;
import 'package:elajtech/core/domain/usecases/approve_doctor_usecase_impl.dart'
    as _i670;
import 'package:elajtech/core/domain/usecases/get_pending_doctors_usecase.dart'
    as _i897;
import 'package:elajtech/core/domain/usecases/get_pending_doctors_usecase_impl.dart'
    as _i200;
import 'package:elajtech/core/domain/usecases/register_doctor_usecase.dart'
    as _i512;
import 'package:elajtech/core/domain/usecases/register_doctor_usecase_impl.dart'
    as _i408;
import 'package:elajtech/core/domain/usecases/reject_doctor_usecase.dart'
    as _i256;
import 'package:elajtech/core/domain/usecases/reject_doctor_usecase_impl.dart'
    as _i824;
import 'package:elajtech/core/network/connectivity_service.dart' as _i439;
import 'package:elajtech/core/network/connectivity_service_impl.dart' as _i113;
import 'package:elajtech/core/presentation/providers/doctor_registration_provider.dart'
    as _i969;
import 'package:elajtech/core/services/appointment_completion_service.dart'
    as _i541;
import 'package:elajtech/core/services/call_monitoring_service.dart' as _i748;
import 'package:elajtech/core/services/cloud_functions_version_service.dart'
    as _i108;
import 'package:elajtech/core/services/doctor_approval_migration_service.dart'
    as _i738;
import 'package:elajtech/core/services/fcm_service.dart' as _i990;
import 'package:elajtech/core/services/notification_service.dart' as _i731;
import 'package:elajtech/core/services/server_time_service.dart' as _i554;
import 'package:elajtech/core/services/storage_service.dart' as _i1028;
import 'package:elajtech/core/services/token_refresh_service.dart' as _i839;
import 'package:elajtech/core/services/video_consultation_service.dart'
    as _i612;
import 'package:elajtech/core/services/voip_call_service.dart' as _i15;
import 'package:elajtech/features/admin/analytics/data/repositories/analytics_repository_impl.dart'
    as _i85;
import 'package:elajtech/features/admin/analytics/data/repositories/payout_export_repository_impl.dart'
    as _i12;
import 'package:elajtech/features/admin/analytics/domain/repositories/analytics_repository.dart'
    as _i153;
import 'package:elajtech/features/admin/analytics/domain/repositories/payout_export_repository.dart'
    as _i730;
import 'package:elajtech/features/admin/analytics/domain/usecases/export_payout_report_usecase.dart'
    as _i694;
import 'package:elajtech/features/admin/analytics/domain/usecases/get_admin_alerts_usecase.dart'
    as _i174;
import 'package:elajtech/features/admin/analytics/domain/usecases/get_doctor_analytics_detail_usecase.dart'
    as _i923;
import 'package:elajtech/features/admin/analytics/domain/usecases/get_doctor_time_series_usecase.dart'
    as _i406;
import 'package:elajtech/features/admin/analytics/domain/usecases/get_doctors_overview_usecase.dart'
    as _i1008;
import 'package:elajtech/features/admin/analytics/domain/usecases/get_patient_retention_usecase.dart'
    as _i966;
import 'package:elajtech/features/admin/analytics/domain/usecases/get_performance_score_usecase.dart'
    as _i967;
import 'package:elajtech/features/admin/analytics/domain/usecases/get_platform_summary_usecase.dart'
    as _i589;
import 'package:elajtech/features/admin/analytics/domain/usecases/get_specialty_breakdown_usecase.dart'
    as _i110;
import 'package:elajtech/features/admin/analytics/domain/usecases/record_payout_usecase.dart'
    as _i1020;
import 'package:elajtech/features/admin/data/repositories/admin_repository_impl.dart'
    as _i423;
import 'package:elajtech/features/admin/domain/repositories/admin_repository.dart'
    as _i341;
import 'package:elajtech/features/admin/domain/usecases/toggle_patient_active_status_usecase.dart'
    as _i213;
import 'package:elajtech/features/appointments/data/repositories/appointment_repository_impl.dart'
    as _i1049;
import 'package:elajtech/features/appointments/domain/repositories/appointment_repository.dart'
    as _i980;
import 'package:elajtech/features/appointments/domain/use_cases/book_appointment_use_case.dart'
    as _i737;
import 'package:elajtech/features/appointments/domain/use_cases/check_conflict_use_case.dart'
    as _i965;
import 'package:elajtech/features/appointments/domain/use_cases/get_patient_appointments_use_case.dart'
    as _i836;
import 'package:elajtech/features/auth/data/repositories/auth_repository_impl.dart'
    as _i235;
import 'package:elajtech/features/auth/domain/repositories/auth_repository.dart'
    as _i1019;
import 'package:elajtech/features/auth/domain/use_cases/get_current_user_use_case.dart'
    as _i327;
import 'package:elajtech/features/auth/domain/use_cases/login_use_case.dart'
    as _i29;
import 'package:elajtech/features/auth/domain/use_cases/logout_use_case.dart'
    as _i268;
import 'package:elajtech/features/device_requests/data/repositories/device_request_repository_impl.dart'
    as _i75;
import 'package:elajtech/features/device_requests/domain/repositories/device_request_repository.dart'
    as _i574;
import 'package:elajtech/features/doctor/data/repositories/doctor_repository_impl.dart'
    as _i601;
import 'package:elajtech/features/doctor/domain/repositories/doctor_repository.dart'
    as _i580;
import 'package:elajtech/features/doctor/domain/use_cases/get_doctor_profile_use_case.dart'
    as _i876;
import 'package:elajtech/features/doctor/medical_records/data/repositories/physiotherapy_emr_repository.dart'
    as _i602;
import 'package:elajtech/features/emr/data/repositories/emr_repository_impl.dart'
    as _i900;
import 'package:elajtech/features/emr/data/repositories/internal_medicine_emr_repository_impl.dart'
    as _i283;
import 'package:elajtech/features/emr/data/repositories/nutrition_emr_repository_impl.dart'
    as _i772;
import 'package:elajtech/features/emr/data/repositories/physiotherapy_emr_repository_impl.dart'
    as _i980;
import 'package:elajtech/features/emr/domain/repositories/emr_repository.dart'
    as _i668;
import 'package:elajtech/features/emr/domain/repositories/internal_medicine_emr_repository.dart'
    as _i281;
import 'package:elajtech/features/emr/domain/repositories/nutrition_emr_repository.dart'
    as _i563;
import 'package:elajtech/features/emr/domain/repositories/physiotherapy_emr_repository.dart'
    as _i691;
import 'package:elajtech/features/emr/domain/use_cases/get_emr_by_appointment_use_case.dart'
    as _i978;
import 'package:elajtech/features/emr/domain/use_cases/get_internal_medicine_emr_by_patient_use_case.dart'
    as _i738;
import 'package:elajtech/features/emr/domain/use_cases/save_emr_use_case.dart'
    as _i943;
import 'package:elajtech/features/lab_requests/data/repositories/lab_request_repository_impl.dart'
    as _i1022;
import 'package:elajtech/features/lab_requests/domain/repositories/lab_request_repository.dart'
    as _i558;
import 'package:elajtech/features/lab_requests/domain/use_cases/get_patient_lab_requests_use_case.dart'
    as _i872;
import 'package:elajtech/features/lab_requests/domain/use_cases/save_lab_request_use_case.dart'
    as _i576;
import 'package:elajtech/features/notifications/data/repositories/notification_repository_impl.dart'
    as _i838;
import 'package:elajtech/features/notifications/domain/repositories/notification_repository.dart'
    as _i70;
import 'package:elajtech/features/notifications/domain/use_cases/get_notifications_use_case.dart'
    as _i233;
import 'package:elajtech/features/notifications/domain/use_cases/mark_all_notifications_read_use_case.dart'
    as _i316;
import 'package:elajtech/features/nutrition/data/repositories/nutrition_emr_repository_impl.dart'
    as _i605;
import 'package:elajtech/features/nutrition/domain/repositories/nutrition_emr_repository.dart'
    as _i205;
import 'package:elajtech/features/nutrition/domain/use_cases/save_nutrition_emr_use_case.dart'
    as _i905;
import 'package:elajtech/features/packages/data/adapters/package_payment_adapter_impl.dart'
    as _i827;
import 'package:elajtech/features/packages/data/datasources/firebase_storage_package_datasource.dart'
    as _i958;
import 'package:elajtech/features/packages/data/datasources/firestore_package_datasource.dart'
    as _i220;
import 'package:elajtech/features/packages/data/repositories/clinic_package_repository_impl.dart'
    as _i265;
import 'package:elajtech/features/packages/data/repositories/package_document_repository_impl.dart'
    as _i789;
import 'package:elajtech/features/packages/data/repositories/patient_package_repository_impl.dart'
    as _i720;
import 'package:elajtech/features/packages/data/services/package_migration_service.dart'
    as _i1052;
import 'package:elajtech/features/packages/domain/adapters/package_payment_adapter.dart'
    as _i399;
import 'package:elajtech/features/packages/domain/repositories/package_document_repository.dart'
    as _i28;
import 'package:elajtech/features/packages/domain/repositories/patient_package_repository.dart'
    as _i302;
import 'package:elajtech/features/packages/domain/usecases/create_clinic_package_usecase.dart'
    as _i413;
import 'package:elajtech/features/packages/domain/usecases/duplicate_package_usecase.dart'
    as _i254;
import 'package:elajtech/features/packages/domain/usecases/get_patient_packages_for_admin_usecase.dart'
    as _i257;
import 'package:elajtech/features/packages/domain/usecases/list_clinic_packages_for_admin_usecase.dart'
    as _i256;
import 'package:elajtech/features/packages/domain/usecases/toggle_package_status_usecase.dart'
    as _i799;
import 'package:elajtech/features/packages/domain/usecases/update_clinic_package_usecase.dart'
    as _i793;
import 'package:elajtech/features/packages/domain/usecases/update_package_service_usage_usecase.dart'
    as _i674;
import 'package:elajtech/features/packages/domain/usecases/upload_package_document_usecase.dart'
    as _i1063;
import 'package:elajtech/features/patient/home/data/repositories/medical_screening_repository_impl.dart'
    as _i902;
import 'package:elajtech/features/patient/home/domain/repositories/medical_screening_repository.dart'
    as _i1026;
import 'package:elajtech/features/prescriptions/data/repositories/prescription_repository_impl.dart'
    as _i681;
import 'package:elajtech/features/prescriptions/domain/repositories/prescription_repository.dart'
    as _i824;
import 'package:elajtech/features/prescriptions/domain/use_cases/delete_prescription_use_case.dart'
    as _i863;
import 'package:elajtech/features/prescriptions/domain/use_cases/get_patient_prescriptions_use_case.dart'
    as _i615;
import 'package:elajtech/features/prescriptions/domain/use_cases/save_prescription_use_case.dart'
    as _i166;
import 'package:elajtech/features/prescriptions/domain/use_cases/update_prescription_use_case.dart'
    as _i1010;
import 'package:elajtech/features/radiology_requests/data/repositories/radiology_request_repository_impl.dart'
    as _i174;
import 'package:elajtech/features/radiology_requests/domain/repositories/radiology_request_repository.dart'
    as _i54;
import 'package:elajtech/features/radiology_requests/domain/use_cases/get_patient_radiology_requests_use_case.dart'
    as _i914;
import 'package:elajtech/features/radiology_requests/domain/use_cases/save_radiology_request_use_case.dart'
    as _i44;
import 'package:elajtech/features/user/data/repositories/user_repository_impl.dart'
    as _i431;
import 'package:elajtech/features/user/domain/repositories/user_repository.dart'
    as _i21;
import 'package:elajtech/features/user/domain/usecases/validate_patient_fcm_token_usecase.dart'
    as _i1040;
import 'package:firebase_auth/firebase_auth.dart' as _i59;
import 'package:firebase_storage/firebase_storage.dart' as _i457;
import 'package:flutter/material.dart' as _i409;
import 'package:get_it/get_it.dart' as _i174;
import 'package:injectable/injectable.dart' as _i526;

extension GetItInjectableX on _i174.GetIt {
// initializes the registration of main-scope dependencies inside of GetIt
  _i174.GetIt init({
    String? environment,
    _i526.EnvironmentFilter? environmentFilter,
  }) {
    final gh = _i526.GetItHelper(
      this,
      environment,
      environmentFilter,
    );
    final coreModule = _$CoreModule();
    final firebaseModule = _$FirebaseModule();
    gh.lazySingleton<_i409.GlobalKey<_i409.NavigatorState>>(
        () => coreModule.navigatorKey);
    gh.lazySingleton<_i59.FirebaseAuth>(() => firebaseModule.firebaseAuth);
    gh.lazySingleton<_i974.FirebaseFirestore>(
        () => firebaseModule.firebaseFirestore);
    gh.lazySingleton<_i809.FirebaseFunctions>(
        () => firebaseModule.firebaseFunctions);
    gh.lazySingleton<_i457.FirebaseStorage>(
        () => firebaseModule.firebaseStorage);
    gh.lazySingleton<_i731.NotificationService>(
        () => _i731.NotificationService());
    gh.lazySingleton<_i554.ServerTimeService>(() => _i554.ServerTimeService());
    gh.lazySingleton<_i799.TogglePackageStatusUseCase>(
        () => _i799.TogglePackageStatusUseCase());
    gh.lazySingleton<_i793.UpdateClinicPackageUseCase>(
        () => _i793.UpdateClinicPackageUseCase());
    gh.lazySingleton<_i838.ClinicAccessResolver>(
        () => _i838.ClinicAccessResolver(
              gh<_i59.FirebaseAuth>(),
              gh<_i974.FirebaseFirestore>(),
            ));
    gh.lazySingleton<_i413.CreateClinicPackageUseCase>(() =>
        _i413.CreateClinicPackageUseCase(gh<_i838.ClinicAccessResolver>()));
    gh.lazySingleton<_i254.DuplicatePackageUseCase>(
        () => _i254.DuplicatePackageUseCase(gh<_i838.ClinicAccessResolver>()));
    gh.lazySingleton<_i256.ListClinicPackagesForAdminUseCase>(() =>
        _i256.ListClinicPackagesForAdminUseCase(
            gh<_i838.ClinicAccessResolver>()));
    gh.lazySingleton<_i56.DoctorRegistrationRepository>(
        () => _i155.DoctorRegistrationRepositoryImpl(
              gh<_i59.FirebaseAuth>(),
              gh<_i974.FirebaseFirestore>(),
            ));
    gh.lazySingleton<_i439.ConnectivityService>(
        () => _i113.ConnectivityServiceImpl());
    gh.lazySingleton<_i512.RegisterDoctorUseCase>(
        () => _i408.RegisterDoctorUseCaseImpl(
              gh<_i56.DoctorRegistrationRepository>(),
              gh<_i809.FirebaseFunctions>(),
            ));
    gh.lazySingleton<_i281.InternalMedicineEMRRepository>(() =>
        _i283.InternalMedicineEMRRepositoryImpl(
            firestore: gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i21.UserRepository>(
        () => _i431.UserRepositoryImpl(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i54.RadiologyRequestRepository>(() =>
        _i174.RadiologyRequestRepositoryImpl(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i70.NotificationRepository>(
        () => _i838.NotificationRepositoryImpl(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i341.AdminRepository>(() => _i423.AdminRepositoryImpl(
          gh<_i974.FirebaseFirestore>(),
          gh<_i809.FirebaseFunctions>(),
        ));
    gh.lazySingleton<_i1028.StorageService>(
        () => _i1028.StorageService(gh<_i457.FirebaseStorage>()));
    gh.lazySingleton<_i958.FirebaseStoragePackageDatasource>(() =>
        _i958.FirebaseStoragePackageDatasource(gh<_i457.FirebaseStorage>()));
    gh.lazySingleton<_i668.EMRRepository>(
        () => _i900.EMRRepositoryImpl(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i824.PrescriptionRepository>(
        () => _i681.PrescriptionRepositoryImpl(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i153.AnalyticsRepository>(
        () => _i85.AnalyticsRepositoryImpl(gh<_i809.FirebaseFunctions>()));
    gh.lazySingleton<_i541.AppointmentCompletionService>(() =>
        _i541.AppointmentCompletionService(gh<_i809.FirebaseFunctions>()));
    gh.lazySingleton<_i108.CloudFunctionsVersionService>(() =>
        _i108.CloudFunctionsVersionService(gh<_i809.FirebaseFunctions>()));
    gh.lazySingleton<_i1026.MedicalScreeningRepository>(() =>
        _i902.MedicalScreeningRepositoryImpl(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i205.NutritionEMRRepository>(
        () => _i605.NutritionEMRRepositoryImpl(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i612.VideoConsultationService>(() =>
        _i612.VideoConsultationService(
            gh<_i1040.ValidatePatientFcmTokenUseCase>()));
    gh.lazySingleton<_i574.DeviceRequestRepository>(
        () => _i75.DeviceRequestRepositoryImpl(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i174.GetAdminAlertsUseCase>(
        () => _i174.GetAdminAlertsUseCase(gh<_i153.AnalyticsRepository>()));
    gh.lazySingleton<_i923.GetDoctorAnalyticsDetailUseCase>(() =>
        _i923.GetDoctorAnalyticsDetailUseCase(gh<_i153.AnalyticsRepository>()));
    gh.lazySingleton<_i406.GetDoctorTimeSeriesUseCase>(() =>
        _i406.GetDoctorTimeSeriesUseCase(gh<_i153.AnalyticsRepository>()));
    gh.lazySingleton<_i1008.GetDoctorsOverviewUseCase>(() =>
        _i1008.GetDoctorsOverviewUseCase(gh<_i153.AnalyticsRepository>()));
    gh.lazySingleton<_i966.GetPatientRetentionUseCase>(() =>
        _i966.GetPatientRetentionUseCase(gh<_i153.AnalyticsRepository>()));
    gh.lazySingleton<_i967.GetPerformanceScoreUseCase>(() =>
        _i967.GetPerformanceScoreUseCase(gh<_i153.AnalyticsRepository>()));
    gh.lazySingleton<_i589.GetPlatformSummaryUseCase>(
        () => _i589.GetPlatformSummaryUseCase(gh<_i153.AnalyticsRepository>()));
    gh.lazySingleton<_i110.GetSpecialtyBreakdownUseCase>(() =>
        _i110.GetSpecialtyBreakdownUseCase(gh<_i153.AnalyticsRepository>()));
    gh.lazySingleton<_i558.LabRequestRepository>(
        () => _i1022.LabRequestRepositoryImpl(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i468.AdminApprovalRepository>(
        () => _i501.AdminApprovalRepositoryImpl(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i748.CallMonitoringService>(
        () => _i748.CallMonitoringService(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i738.DoctorApprovalMigrationService>(() =>
        _i738.DoctorApprovalMigrationService(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i602.PhysiotherapyEMRRepository>(
        () => _i602.PhysiotherapyEMRRepository(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i220.FirestorePackageDatasource>(
        () => _i220.FirestorePackageDatasource(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i1052.PackageMigrationService>(
        () => _i1052.PackageMigrationService(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i674.UpdatePackageServiceUsageUseCase>(() =>
        _i674.UpdatePackageServiceUsageUseCase(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i969.DoctorRegistrationNotifier>(() => coreModule
        .doctorRegistrationNotifier(gh<_i512.RegisterDoctorUseCase>()));
    gh.lazySingleton<_i563.NutritionEMRRepository>(
        () => _i772.NutritionEMRRepositoryImpl(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i839.TokenRefreshService>(
        () => _i839.TokenRefreshService(gh<_i59.FirebaseAuth>()));
    gh.lazySingleton<_i905.SaveNutritionEMRUseCase>(() =>
        _i905.SaveNutritionEMRUseCase(gh<_i205.NutritionEMRRepository>()));
    gh.lazySingleton<_i580.DoctorRepository>(
        () => _i601.DoctorRepositoryImpl(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i897.GetPendingDoctorsUseCase>(() =>
        _i200.GetPendingDoctorsUseCaseImpl(
            gh<_i468.AdminApprovalRepository>()));
    gh.lazySingleton<_i691.PhysiotherapyEMRRepository>(() =>
        _i980.PhysiotherapyEMRRepositoryImpl(gh<_i974.FirebaseFirestore>()));
    gh.lazySingleton<_i399.PackagePaymentAdapter>(
        () => _i827.PackagePaymentAdapterImpl(gh<_i809.FirebaseFunctions>()));
    gh.lazySingleton<_i421.ApproveDoctorUseCase>(
        () => _i670.ApproveDoctorUseCaseImpl(
              gh<_i468.AdminApprovalRepository>(),
              gh<_i809.FirebaseFunctions>(),
            ));
    gh.lazySingleton<_i730.PayoutExportRepository>(
        () => _i12.PayoutExportRepositoryImpl(gh<_i809.FirebaseFunctions>()));
    gh.lazySingleton<_i265.AndrologyPackageRepository>(() =>
        _i265.AndrologyPackageRepository(
            gh<_i220.FirestorePackageDatasource>()));
    gh.lazySingleton<_i265.PhysiotherapyPackageRepository>(() =>
        _i265.PhysiotherapyPackageRepository(
            gh<_i220.FirestorePackageDatasource>()));
    gh.lazySingleton<_i265.InternalFamilyPackageRepository>(() =>
        _i265.InternalFamilyPackageRepository(
            gh<_i220.FirestorePackageDatasource>()));
    gh.lazySingleton<_i265.NutritionPackageRepository>(() =>
        _i265.NutritionPackageRepository(
            gh<_i220.FirestorePackageDatasource>()));
    gh.lazySingleton<_i265.ChronicDiseasesPackageRepository>(() =>
        _i265.ChronicDiseasesPackageRepository(
            gh<_i220.FirestorePackageDatasource>()));
    gh.lazySingleton<_i872.GetPatientLabRequestsUseCase>(() =>
        _i872.GetPatientLabRequestsUseCase(gh<_i558.LabRequestRepository>()));
    gh.lazySingleton<_i576.SaveLabRequestUseCase>(
        () => _i576.SaveLabRequestUseCase(gh<_i558.LabRequestRepository>()));
    gh.lazySingleton<_i28.PackageDocumentRepository>(
        () => _i789.PackageDocumentRepositoryImpl(
              gh<_i220.FirestorePackageDatasource>(),
              gh<_i958.FirebaseStoragePackageDatasource>(),
            ));
    gh.lazySingleton<_i233.GetNotificationsUseCase>(
        () => _i233.GetNotificationsUseCase(gh<_i70.NotificationRepository>()));
    gh.lazySingleton<_i316.MarkAllNotificationsReadUseCase>(() =>
        _i316.MarkAllNotificationsReadUseCase(
            gh<_i70.NotificationRepository>()));
    gh.lazySingleton<_i694.ExportPayoutReportUseCase>(() =>
        _i694.ExportPayoutReportUseCase(gh<_i730.PayoutExportRepository>()));
    gh.lazySingleton<_i1020.RecordPayoutUseCase>(
        () => _i1020.RecordPayoutUseCase(gh<_i730.PayoutExportRepository>()));
    gh.lazySingleton<_i863.DeletePrescriptionUseCase>(() =>
        _i863.DeletePrescriptionUseCase(gh<_i824.PrescriptionRepository>()));
    gh.lazySingleton<_i615.GetPatientPrescriptionsUseCase>(() =>
        _i615.GetPatientPrescriptionsUseCase(
            gh<_i824.PrescriptionRepository>()));
    gh.lazySingleton<_i166.SavePrescriptionUseCase>(() =>
        _i166.SavePrescriptionUseCase(gh<_i824.PrescriptionRepository>()));
    gh.lazySingleton<_i1010.UpdatePrescriptionUseCase>(() =>
        _i1010.UpdatePrescriptionUseCase(gh<_i824.PrescriptionRepository>()));
    gh.lazySingleton<_i738.GetInternalMedicineEMRByPatientUseCase>(() =>
        _i738.GetInternalMedicineEMRByPatientUseCase(
            gh<_i281.InternalMedicineEMRRepository>()));
    gh.lazySingleton<_i15.VoIPCallService>(() => _i15.VoIPCallService(
          gh<_i748.CallMonitoringService>(),
          gh<_i974.FirebaseFirestore>(),
          gh<_i612.VideoConsultationService>(),
        ));
    gh.lazySingleton<_i914.GetPatientRadiologyRequestsUseCase>(() =>
        _i914.GetPatientRadiologyRequestsUseCase(
            gh<_i54.RadiologyRequestRepository>()));
    gh.lazySingleton<_i44.SaveRadiologyRequestUseCase>(() =>
        _i44.SaveRadiologyRequestUseCase(
            gh<_i54.RadiologyRequestRepository>()));
    gh.lazySingleton<_i1040.ValidatePatientFcmTokenUseCase>(
        () => _i1040.ValidatePatientFcmTokenUseCase(gh<_i21.UserRepository>()));
    gh.lazySingleton<_i980.AppointmentRepository>(
        () => _i1049.AppointmentRepositoryImpl(
              gh<_i974.FirebaseFirestore>(),
              gh<_i809.FirebaseFunctions>(),
              gh<_i439.ConnectivityService>(),
              gh<_i839.TokenRefreshService>(),
            ));
    gh.lazySingleton<_i256.RejectDoctorUseCase>(() =>
        _i824.RejectDoctorUseCaseImpl(gh<_i468.AdminApprovalRepository>()));
    gh.lazySingleton<_i978.GetEMRByAppointmentUseCase>(
        () => _i978.GetEMRByAppointmentUseCase(gh<_i668.EMRRepository>()));
    gh.lazySingleton<_i943.SaveEMRUseCase>(
        () => _i943.SaveEMRUseCase(gh<_i668.EMRRepository>()));
    gh.lazySingleton<_i1063.UploadPackageDocumentUseCase>(
        () => _i1063.UploadPackageDocumentUseCase(
              gh<_i28.PackageDocumentRepository>(),
              gh<_i70.NotificationRepository>(),
            ));
    gh.lazySingleton<_i213.TogglePatientActiveStatusUseCase>(() =>
        _i213.TogglePatientActiveStatusUseCase(gh<_i341.AdminRepository>()));
    gh.lazySingleton<_i737.BookAppointmentUseCase>(
        () => _i737.BookAppointmentUseCase(gh<_i980.AppointmentRepository>()));
    gh.lazySingleton<_i965.CheckConflictUseCase>(
        () => _i965.CheckConflictUseCase(gh<_i980.AppointmentRepository>()));
    gh.lazySingleton<_i836.GetPatientAppointmentsUseCase>(() =>
        _i836.GetPatientAppointmentsUseCase(gh<_i980.AppointmentRepository>()));
    gh.lazySingleton<_i302.PatientPackageRepository>(() =>
        _i720.PatientPackageRepositoryImpl(
            gh<_i220.FirestorePackageDatasource>()));
    gh.lazySingleton<_i876.GetDoctorProfileUseCase>(
        () => _i876.GetDoctorProfileUseCase(gh<_i580.DoctorRepository>()));
    gh.lazySingleton<_i990.FCMService>(() => _i990.FCMService(
          gh<_i974.FirebaseFirestore>(),
          gh<_i59.FirebaseAuth>(),
          gh<_i748.CallMonitoringService>(),
          gh<_i15.VoIPCallService>(),
        ));
    gh.lazySingleton<_i257.GetPatientPackagesForAdminUseCase>(() =>
        _i257.GetPatientPackagesForAdminUseCase(
            gh<_i302.PatientPackageRepository>()));
    gh.lazySingleton<_i1019.AuthRepository>(() => _i235.AuthRepositoryImpl(
          gh<_i59.FirebaseAuth>(),
          gh<_i974.FirebaseFirestore>(),
          gh<_i839.TokenRefreshService>(),
          gh<_i990.FCMService>(),
        ));
    gh.lazySingleton<_i327.GetCurrentUserUseCase>(
        () => _i327.GetCurrentUserUseCase(gh<_i1019.AuthRepository>()));
    gh.lazySingleton<_i29.LoginUseCase>(
        () => _i29.LoginUseCase(gh<_i1019.AuthRepository>()));
    gh.lazySingleton<_i268.LogoutUseCase>(
        () => _i268.LogoutUseCase(gh<_i1019.AuthRepository>()));
    return this;
  }
}

class _$CoreModule extends _i35.CoreModule {}

class _$FirebaseModule extends _i859.FirebaseModule {}
