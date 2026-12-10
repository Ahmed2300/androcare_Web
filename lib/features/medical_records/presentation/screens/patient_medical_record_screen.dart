import 'dart:ui' as ui;
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/services/pdf_service.dart';
import 'package:elajtech/core/services/permission_service.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/device_requests/domain/repositories/device_request_repository.dart';
import 'package:elajtech/features/doctor/medical_records/data/repositories/physiotherapy_emr_repository.dart';
import 'package:elajtech/features/doctor/medical_records/domain/entities/physiotherapy_emr.dart';
import 'package:elajtech/features/doctor/medical_records/presentation/screens/add_emr_screen.dart';
import 'package:elajtech/features/doctor/medical_records/presentation/screens/add_internal_medicine_emr_screen.dart';
import 'package:elajtech/features/doctor/medical_requests/presentation/screens/add_medical_request_screen.dart';
import 'package:elajtech/features/doctor/prescriptions/presentation/screens/add_prescription_screen.dart';
import 'package:elajtech/features/emr/domain/repositories/emr_repository.dart';
import 'package:elajtech/features/emr/domain/repositories/internal_medicine_emr_repository.dart';
import 'package:elajtech/features/lab_requests/domain/repositories/lab_request_repository.dart';
import 'package:elajtech/features/medical_records/presentation/screens/appointment_medical_record_screen.dart';
import 'package:elajtech/features/medical_records/presentation/screens/emr_details_screen.dart';
import 'package:elajtech/features/medical_records/presentation/screens/internal_medicine_emr_details_screen.dart';
import 'package:elajtech/features/medical_records/presentation/widgets/medical_record_cards.dart';
import 'package:elajtech/features/nutrition/domain/entities/nutrition_emr_entity.dart';
import 'package:elajtech/features/nutrition/domain/repositories/nutrition_emr_repository.dart';
import 'package:elajtech/features/nutrition/presentation/screens/nutrition_clinic_screen.dart';
import 'package:elajtech/features/patient/appointments/presentation/widgets/appointment_card_widget.dart';
import 'package:elajtech/features/prescriptions/domain/repositories/prescription_repository.dart';
import 'package:elajtech/features/radiology_requests/domain/repositories/radiology_request_repository.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/models/device_request_model.dart';
import 'package:elajtech/shared/models/emr_model.dart';
import 'package:elajtech/shared/models/internal_medicine_emr_model.dart';
import 'package:elajtech/shared/models/lab_request_model.dart';
import 'package:elajtech/shared/models/prescription_model.dart';
import 'package:elajtech/shared/models/radiology_request_model.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/providers/appointments_provider.dart';
import 'package:elajtech/shared/widgets/access_denied_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

class PatientMedicalRecordScreen extends ConsumerStatefulWidget {
  const PatientMedicalRecordScreen({
    required this.patientId,
    required this.patientName,
    super.key,
  });
  final String patientId;
  final String patientName;

  @override
  ConsumerState<PatientMedicalRecordScreen> createState() =>
      _PatientMedicalRecordScreenState();
}

class _PatientMedicalRecordScreenState
    extends ConsumerState<PatientMedicalRecordScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _refreshKey = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _determineEMRType(UserModel? user) {
    if (PermissionsService.canViewNutritionEMR(user)) return 'nutrition_emr';
    if (PermissionsService.canViewPhysiotherapyEMR(user)) return 'physiotherapy_emr';
    if (PermissionsService.canViewInternalMedicineEMR(user)) return 'internal_medicine_emr';
    return 'emr';
  }

  Future<void> _navigateToAddScreen(int index, String appointmentId) async {
    if (appointmentId.isEmpty) return;

    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (context) {
          if (index == 0) {
            return AddPrescriptionScreen(
              patientId: widget.patientId,
              patientName: widget.patientName,
              appointmentId: appointmentId,
            );
          } else if (index >= 1 && index <= 3) {
            final type = index == 1
                ? MedicalRequestType.lab
                : index == 2
                    ? MedicalRequestType.radiology
                    : MedicalRequestType.device;

            return AddMedicalRequestScreen(
              requestType: type,
              patientId: widget.patientId,
              patientName: widget.patientName,
              appointmentId: appointmentId,
            );
          } else {
            final user = ref.read(authProvider).user;
            if (PermissionsService.canViewNutritionEMR(user)) {
              return NutritionClinicScreen(
                patientId: widget.patientId,
                appointmentId: appointmentId,
              );
            } else if (PermissionsService.canViewInternalMedicineEMR(user)) {
              return AddInternalMedicineEMRScreen(
                patientId: widget.patientId,
                patientName: widget.patientName,
                appointmentId: appointmentId,
              );
            } else {
              return AddEMRScreen(
                patientId: widget.patientId,
                patientName: widget.patientName,
                appointmentId: appointmentId,
              );
            }
          }
        },
      ),
    );

    setState(() {
      _refreshKey++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    if (user == null || !user.isActive) return const AccessDeniedWidget();
    if (user.userType == UserType.patient && user.id != widget.patientId) {
      return const AccessDeniedWidget();
    }

    final isDoctor = user.userType.name == 'doctor';
    final appointmentsAsync =
        ref.watch(patientAppointmentsStreamProvider(widget.patientId));

    return appointmentsAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('السجل الطبي', style: TextStyle(fontSize: 16)),
              Text(
                widget.patientName,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (err, stack) => Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('السجل الطبي', style: TextStyle(fontSize: 16)),
              Text(
                widget.patientName,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
        body: Center(child: Text('حدث خطأ: $err')),
      ),
      data: (appointmentsList) {
        AppointmentModel? completedAppointmentToday;
        if (isDoctor) {
          for (final apt in appointmentsList) {
            if (apt.patientId == widget.patientId &&
                PermissionsService.canEditRecord(apt, user.id)) {
              completedAppointmentToday = apt;
              break;
            }
          }
        }

        final canEdit = completedAppointmentToday != null;

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('السجل الطبي', style: TextStyle(fontSize: 16)),
                Text(
                  widget.patientName,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ],
            ),
            bottom: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabs: const [
                Tab(text: 'المواعيد'),
                Tab(text: 'الوصفات الطبية'),
                Tab(text: 'التحاليل'),
                Tab(text: 'الأشعة'),
                Tab(text: 'الأجهزة الطبية'),
                Tab(text: 'EMR'),
              ],
            ),
          ),
          body: TabBarView(
            controller: _tabController,
            children: [
              _AppointmentsList(
                appointments: appointmentsList,
                patientName: widget.patientName,
              ),
              _RecordList(
                key: ValueKey('$_refreshKey-prescription'),
                type: 'prescription',
                patientId: widget.patientId,
                patientName: widget.patientName,
                canEdit: isDoctor,
              ),
              _RecordList(
                key: ValueKey('$_refreshKey-lab'),
                type: 'lab',
                patientId: widget.patientId,
                patientName: widget.patientName,
                canEdit: isDoctor,
              ),
              _RecordList(
                key: ValueKey('$_refreshKey-radiology'),
                type: 'radiology',
                patientId: widget.patientId,
                patientName: widget.patientName,
                canEdit: isDoctor,
              ),
              _RecordList(
                key: ValueKey('$_refreshKey-device'),
                type: 'device',
                patientId: widget.patientId,
                patientName: widget.patientName,
                canEdit: isDoctor,
              ),
              Directionality(
                textDirection: ui.TextDirection.ltr,
                child: _RecordList(
                  key: ValueKey('$_refreshKey-emr'),
                  type: _determineEMRType(user),
                  patientId: widget.patientId,
                  patientName: widget.patientName,
                  canEdit: isDoctor,
                ),
              ),
            ],
          ),
          floatingActionButton:
              (canEdit && isDoctor && _tabController.index > 0)
                  ? FloatingActionButton.extended(
                      onPressed: () => _navigateToAddScreen(
                        _tabController.index - 1,
                        completedAppointmentToday!.id,
                      ),
                      label: const Text('إضافة جديد'),
                      icon: const Icon(Icons.add),
                      backgroundColor: AppColors.primary,
                    )
                  : null,
        );
      },
    );
  }
}

class _RecordList extends ConsumerStatefulWidget {
  const _RecordList({
    required this.type,
    required this.patientId,
    required this.patientName,
    required this.canEdit,
    super.key,
  });
  final String type;
  final String patientId;
  final String patientName;
  final bool canEdit;

  @override
  ConsumerState<_RecordList> createState() => _RecordListState();
}

class _RecordListState extends ConsumerState<_RecordList> {
  late Future<List<dynamic>> _recordsFuture;

  @override
  void initState() {
    super.initState();
    _recordsFuture = _fetchRecords();
  }

  void _loadRecords() {
    setState(() {
      _recordsFuture = _fetchRecords();
    });
  }

  Future<List<dynamic>> _fetchRecords() async {
    switch (widget.type) {
      case 'prescription':
        final result = await GetIt.I<PrescriptionRepository>()
            .getPrescriptionsForPatient(widget.patientId);
        return result.fold((l) => <dynamic>[], (r) => r);
      case 'lab':
        final result = await GetIt.I<LabRequestRepository>()
            .getLabRequestsForPatient(widget.patientId);
        return result.fold((l) => <dynamic>[], (r) => r);
      case 'radiology':
        final repository = GetIt.I<RadiologyRequestRepository>();
        final result = await repository.getRadiologyRequestsForPatient(
          widget.patientId,
        );
        return result.fold((l) => <dynamic>[], (r) => r);
      case 'device':
        final repository = GetIt.I<DeviceRequestRepository>();
        final result = await repository.getDeviceRequestsForPatient(
          widget.patientId,
        );
        return result.fold((l) => <dynamic>[], (r) => r);
      case 'emr':
        final result = await GetIt.I<EMRRepository>()
            .getEMRByPatientId(widget.patientId);
        return result.fold((l) => <dynamic>[], (r) => r);
      case 'internal_medicine_emr':
        final result = await GetIt.I<InternalMedicineEMRRepository>()
            .getEMRByPatientId(widget.patientId);
        return result.fold((l) => <dynamic>[], (r) => r);
      case 'nutrition_emr':
        final result = await GetIt.I<NutritionEMRRepository>()
            .getEMRsByPatientId(widget.patientId);
        return result.fold((l) => <dynamic>[], (r) => r);
      case 'physiotherapy_emr':
        final result = await GetIt.I<PhysiotherapyEMRRepository>()
            .getPatientPhysiotherapyHistory(widget.patientId);
        return result.fold((l) => <dynamic>[], (r) => r);
      default:
        return [];
    }
  }

  String _getDateKey(dynamic item) {
    DateTime? dt;
    if (item is PrescriptionModel) dt = item.createdAt;
    if (item is LabRequestModel) dt = item.createdAt;
    if (item is RadiologyRequestModel) dt = item.createdAt;
    if (item is DeviceRequestModel) dt = item.createdAt;
    if (item is EMRModel) dt = item.createdAt;
    if (item is InternalMedicineEMRModel) dt = item.createdAt;
    if (item is NutritionEMREntity) dt = item.updatedAt;
    if (item is PhysiotherapyEMR) dt = item.createdAt;
    if (dt == null) return 'غير محدد';
    return DateFormat('yyyy-MM-dd').format(dt);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
        key: ValueKey(widget.type),
        future: _recordsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(child: Text('حدث خطأ: ${snapshot.error}'));
          }

          final items = snapshot.data ?? [];

          if (items.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.folder_open, size: 64, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  Text(
                    'لا توجد سجلات لعرضها حالياً',
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                ],
              ),
            );
          }

          // Group by Date
          final groupedMap = <String, List<dynamic>>{};
          for (final item in items) {
            final dateKey = _getDateKey(item);
            groupedMap.putIfAbsent(dateKey, () => []).add(item);
          }

          final dateKeys = groupedMap.keys.toList()
            ..sort((a, b) => b.compareTo(a));

          return ListView.builder(
            itemCount: dateKeys.length,
            itemBuilder: (context, index) {
              final dateKey = dateKeys[index];
              final dateItems = groupedMap[dateKey]!;
              return _buildGroupedDateCard(dateKey, dateItems);
            },
          );
        },
      );

  Widget _buildGroupedDateCard(String dateKey, List<dynamic> dateItems) {
    final user = ref.watch(authProvider).user;
    final isDoctor = user?.userType == UserType.doctor;
    final canEdit = widget.canEdit;

    if (widget.type == 'emr' ||
        widget.type == 'internal_medicine_emr' ||
        widget.type == 'nutrition_emr' ||
        widget.type == 'physiotherapy_emr') {
      return Column(
        children: dateItems.map(_buildRecordCard).toList(),
      );
    }

    if (widget.type == 'prescription') {
      final prescriptions = dateItems.cast<PrescriptionModel>();
      final first = prescriptions.first;

      return PrescriptionCard(
        prescription: first,
        onDownloadPdf: () async {
          try {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('جاري إنشاء ملف PDF...')),
            );
            final pdfBytes = await PdfService.generatePrescriptionPdf(first);
            await Printing.layoutPdf(
              onLayout: (format) => pdfBytes,
              name: 'prescription_${first.id}.pdf',
            );
          } on Exception catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('حدث خطأ أثناء تنزيل الملف: $e')),
              );
            }
          }
        },
        onEdit: (canEdit && user != null && (isDoctor || user.userType == UserType.admin))
            ? () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (context) => AddPrescriptionScreen(
                      patientId: first.patientId,
                      patientName: first.patientName,
                      appointmentId: first.appointmentId,
                      existingPrescription: first,
                    ),
                  ),
                );
                _loadRecords();
              }
            : null,
        onDelete: (canEdit && user != null && (isDoctor || user.userType == UserType.admin))
            ? () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('تأكيد الحذف'),
                    content: const Text('هل أنت متأكد من حذف هذه الوصفة الطبية؟'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('إلغاء'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                        child: const Text('حذف'),
                      ),
                    ],
                  ),
                );

                if (confirm ?? false) {
                  final result = await GetIt.I<PrescriptionRepository>()
                      .deletePrescription(first.id);
                  result.fold(
                    (failure) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(failure.message)),
                        );
                      }
                    },
                    (_) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم الحذف بنجاح')),
                        );
                      }
                      _loadRecords();
                    },
                  );
                }
              }
            : null,
      );
    }

    if (widget.type == 'lab') {
      final labRequests = dateItems.cast<LabRequestModel>();
      final first = labRequests.first;
      final allTests = labRequests.expand((r) => r.testNames).toList();
      final allNotes = labRequests
          .map((r) => r.notes)
          .whereType<String>()
          .where((n) => n.isNotEmpty)
          .join(' | ');

      return MedicalRequestCard(
        title: 'طلب تحليل',
        icon: Icons.science,
        color: AppColors.secondary,
        items: allTests,
        doctorName: first.doctorName,
        date: first.createdAt,
        notes: allNotes.isEmpty ? null : allNotes,
        onEdit: (canEdit && user != null && (isDoctor || user.userType == UserType.admin))
            ? () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (context) => AddMedicalRequestScreen(
                      requestType: MedicalRequestType.lab,
                      patientId: widget.patientId,
                      patientName: widget.patientName,
                      appointmentId: first.appointmentId,
                      existingLabRequest: first,
                    ),
                  ),
                );
                _loadRecords();
              }
            : null,
        onDelete: (canEdit && user != null && (isDoctor || user.userType == UserType.admin))
            ? () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('تأكيد الحذف'),
                    content: const Text('هل أنت متأكد من حذف هذا التحليل؟'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('إلغاء'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                        child: const Text('حذف'),
                      ),
                    ],
                  ),
                );

                if (confirm ?? false) {
                  final result = await GetIt.I<LabRequestRepository>()
                      .deleteLabRequest(first.id);
                  result.fold(
                    (failure) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(failure.message)),
                        );
                      }
                    },
                    (_) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم الحذف بنجاح')),
                        );
                      }
                      _loadRecords();
                    },
                  );
                }
              }
            : null,
        onDownloadPdf: () async {
          try {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('جاري إنشاء ملف PDF...')),
            );
            final pdfBytes = await PdfService.generateLabRequestPdf(first);
            await Printing.layoutPdf(
              onLayout: (format) => pdfBytes,
              name: 'lab_request_${first.id}.pdf',
            );
          } on Exception catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('حدث خطأ أثناء تنزيل الملف: $e')),
              );
            }
          }
        },
      );
    }

    if (widget.type == 'radiology') {
      final radRequests = dateItems.cast<RadiologyRequestModel>();
      final first = radRequests.first;
      final allScans = radRequests.expand((r) => r.scanTypes).toList();
      final allNotes = radRequests
          .map((r) => r.notes)
          .whereType<String>()
          .where((n) => n.isNotEmpty)
          .join(' | ');

      return MedicalRequestCard(
        title: 'طلب أشعة',
        icon: Icons.medical_services,
        color: AppColors.warning,
        items: allScans,
        doctorName: first.doctorName,
        date: first.createdAt,
        notes: allNotes.isEmpty ? null : allNotes,
        onEdit: (canEdit && user != null && (isDoctor || user.userType == UserType.admin))
            ? () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (context) => AddMedicalRequestScreen(
                      requestType: MedicalRequestType.radiology,
                      patientId: widget.patientId,
                      patientName: widget.patientName,
                      appointmentId: first.appointmentId,
                      existingRadiologyRequest: first,
                    ),
                  ),
                );
                _loadRecords();
              }
            : null,
        onDelete: (canEdit && user != null && (isDoctor || user.userType == UserType.admin))
            ? () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('تأكيد الحذف'),
                    content: const Text('هل أنت متأكد من حذف طلب الأشعة؟'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('إلغاء'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                        child: const Text('حذف'),
                      ),
                    ],
                  ),
                );

                if (confirm ?? false) {
                  final result = await GetIt.I<RadiologyRequestRepository>()
                      .deleteRadiologyRequest(first.id);
                  result.fold(
                    (failure) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(failure.message)),
                        );
                      }
                    },
                    (_) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم الحذف بنجاح')),
                        );
                      }
                      _loadRecords();
                    },
                  );
                }
              }
            : null,
        onDownloadPdf: () async {
          try {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('جاري إنشاء ملف PDF...')),
            );
            final pdfBytes =
                await PdfService.generateRadiologyRequestPdf(first);
            await Printing.layoutPdf(
              onLayout: (format) => pdfBytes,
              name: 'radiology_request_${first.id}.pdf',
            );
          } on Exception catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('حدث خطأ أثناء تنزيل الملف: $e')),
              );
            }
          }
        },
      );
    }

    if (widget.type == 'device') {
      final devRequests = dateItems.cast<DeviceRequestModel>();
      final first = devRequests.first;
      final allDevices = devRequests.expand((r) => r.deviceNames).toList();
      final allNotes = devRequests
          .map((r) => r.notes)
          .whereType<String>()
          .where((n) => n.isNotEmpty)
          .join(' | ');

      return MedicalRequestCard(
        title: 'طلب جهاز',
        icon: Icons.monitor_heart,
        color: AppColors.error,
        items: allDevices,
        doctorName: first.doctorName,
        date: first.createdAt,
        notes: allNotes.isEmpty ? null : allNotes,
        onEdit: (canEdit && user != null && (isDoctor || user.userType == UserType.admin))
            ? () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (context) => AddMedicalRequestScreen(
                      requestType: MedicalRequestType.device,
                      patientId: widget.patientId,
                      patientName: widget.patientName,
                      appointmentId: first.appointmentId,
                      existingDeviceRequest: first,
                    ),
                  ),
                );
                _loadRecords();
              }
            : null,
        onDelete: (canEdit && user != null && (isDoctor || user.userType == UserType.admin))
            ? () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('تأكيد الحذف'),
                    content: const Text('هل أنت متأكد من حذف هذا الجهاز؟'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('إلغاء'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                        child: const Text('حذف'),
                      ),
                    ],
                  ),
                );

                if (confirm ?? false) {
                  final result = await GetIt.I<DeviceRequestRepository>()
                      .deleteDeviceRequest(first.id);
                  result.fold(
                    (failure) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(failure.message)),
                        );
                      }
                    },
                    (_) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم الحذف بنجاح')),
                        );
                      }
                      _loadRecords();
                    },
                  );
                }
              }
            : null,
        onDownloadPdf: () async {
          try {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('جاري إنشاء ملف PDF...')),
            );
            final pdfBytes = await PdfService.generateDeviceRequestPdf(first);
            await Printing.layoutPdf(
              onLayout: (format) => pdfBytes,
              name: 'device_request_${first.id}.pdf',
            );
          } on Exception catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('حدث خطأ أثناء تنزيل الملف: $e')),
              );
            }
          }
        },
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildRecordCard(dynamic item) {
    if (item is EMRModel) {
      return Card(
        child: ListTile(
          title: const Text('Andrology EMR Record'),
          subtitle: Text('Diagnosis: ${item.impressionDiagnosis}'),
          trailing: const Icon(Icons.arrow_forward_ios),
          onTap: () async {
            await Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (context) => EMRDetailsScreen(emr: item),
              ),
            );
          },
        ),
      );
    }
    if (item is InternalMedicineEMRModel) {
      return Card(
        child: ListTile(
          title: const Text('Internal Medicine EMR Record'),
          subtitle: Text(
            'ICD-10: ${item.icd10Codes.isNotEmpty ? item.icd10Codes.join(", ") : "None"}',
          ),
          trailing: const Icon(Icons.arrow_forward_ios),
          onTap: () async {
            await Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (context) =>
                    InternalMedicineEMRDetailsScreen(emr: item),
              ),
            );
          },
        ),
      );
    }
    if (item is PhysiotherapyEMR) {
      return Card(
        child: ListTile(
          title: const Text('Physiotherapy EMR Record'),
          subtitle: Text(
            'Primary Diagnosis: ${item.primaryDiagnosis ?? "None"}',
          ),
          trailing: const Icon(Icons.arrow_forward_ios),
          onTap: () async {
            await Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (context) => AddEMRScreen(
                  patientId: widget.patientId,
                  patientName: widget.patientName,
                  appointmentId: item.appointmentId,
                ),
              ),
            );
          },
        ),
      );
    }
    if (item is NutritionEMREntity) {
      final completionPercentage =
          item.completionPercentage.toStringAsFixed(0);
      final lastUpdatedDate = item.updatedAt.toString().split(' ')[0];
      final completionValue = item.completionPercentage / 100.0;

      return RepaintBoundary(
        child: Card(
          elevation: 2,
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: InkWell(
            onTap: () async {
              await Navigator.push<void>(
                context,
                MaterialPageRoute<void>(
                  builder: (context) => NutritionClinicScreen(
                    patientId: widget.patientId,
                    appointmentId: item.appointmentId,
                  ),
                ),
              );

              if (mounted) {
                _loadRecords();
              }
            },
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.description_outlined,
                          color: AppColors.primary,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Nutrition EMR Record',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimaryLight,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Last Updated: $lastUpdatedDate',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondaryLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.arrow_forward_ios,
                        size: 16,
                        color: AppColors.textSecondaryLight,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Completion Status',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textSecondaryLight,
                            ),
                          ),
                          Text(
                            '$completionPercentage%',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: completionValue,
                          minHeight: 6,
                          backgroundColor: AppColors.borderLight,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            completionValue == 1.0
                                ? Colors.green
                                : AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class _AppointmentsList extends StatelessWidget {
  const _AppointmentsList({
    required this.appointments,
    required this.patientName,
  });
  final List<AppointmentModel> appointments;
  final String patientName;

  @override
  Widget build(BuildContext context) {
    if (appointments.isEmpty) {
      return const Center(
        child: Text('لا توجد مواعيد سابقة لهذا المريض'),
      );
    }

    final sortedAppointments = List<AppointmentModel>.from(appointments)
      ..sort((a, b) => b.effectiveEndOrFullDateTime.compareTo(a.effectiveEndOrFullDateTime));

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: sortedAppointments.length,
      itemBuilder: (context, index) {
        final appointment = sortedAppointments[index];
        return AppointmentCardWidget(
          appointment: appointment,
          isDoctorView: true,
          onMedicalRecordTap: () async {
            await Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (context) => AppointmentMedicalRecordScreen(
                  appointment: appointment,
                  patientName: patientName,
                ),
              ),
            );
          },
        );
      },
    );
  }
}
