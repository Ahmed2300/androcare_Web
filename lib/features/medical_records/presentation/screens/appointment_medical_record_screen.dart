import 'dart:async';
import 'dart:ui' as ui;
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/services/permission_service.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/device_requests/domain/repositories/device_request_repository.dart';
import 'package:elajtech/features/doctor/medical_records/data/repositories/physiotherapy_emr_repository.dart';
import 'package:elajtech/features/doctor/medical_records/domain/entities/physiotherapy_emr.dart';
import 'package:elajtech/features/nutrition/domain/entities/nutrition_emr_entity.dart';
import 'package:elajtech/features/nutrition/domain/repositories/nutrition_emr_repository.dart';
import 'package:elajtech/features/doctor/medical_records/presentation/screens/add_emr_screen.dart';
import 'package:elajtech/features/doctor/medical_records/presentation/screens/add_internal_medicine_emr_screen.dart';
import 'package:elajtech/features/doctor/medical_requests/presentation/screens/add_medical_request_screen.dart';
import 'package:elajtech/features/doctor/prescriptions/presentation/screens/add_prescription_screen.dart';
import 'package:elajtech/features/emr/domain/repositories/emr_repository.dart';
import 'package:elajtech/features/emr/domain/repositories/internal_medicine_emr_repository.dart';
import 'package:elajtech/features/lab_requests/domain/repositories/lab_request_repository.dart';
import 'package:elajtech/features/medical_records/presentation/screens/emr_details_screen.dart';
import 'package:elajtech/features/medical_records/presentation/screens/internal_medicine_emr_details_screen.dart';
import 'package:elajtech/features/medical_records/presentation/widgets/medical_record_cards.dart';
import 'package:elajtech/features/nutrition/presentation/screens/nutrition_clinic_screen.dart';
import 'package:elajtech/features/prescriptions/domain/repositories/prescription_repository.dart';
import 'package:elajtech/features/radiology_requests/domain/repositories/radiology_request_repository.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/models/device_request_model.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/widgets/access_denied_widget.dart';
import 'package:elajtech/shared/widgets/app_loading_screen.dart';
import 'package:elajtech/shared/models/emr_model.dart';
import 'package:elajtech/shared/models/internal_medicine_emr_model.dart';
import 'package:elajtech/shared/models/lab_request_model.dart';
import 'package:elajtech/shared/models/prescription_model.dart';
import 'package:elajtech/shared/models/radiology_request_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:intl/intl.dart';

class AppointmentMedicalRecordScreen extends ConsumerStatefulWidget {
  const AppointmentMedicalRecordScreen({
    required this.appointment,
    required this.patientName,
    super.key,
  });
  final AppointmentModel appointment;
  final String patientName;

  @override
  ConsumerState<AppointmentMedicalRecordScreen> createState() =>
      _AppointmentMedicalRecordScreenState();
}

class _AppointmentMedicalRecordScreenState
    extends ConsumerState<AppointmentMedicalRecordScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _canViewAndrologyEMR = false;
  bool _canViewInternalMedicineEMR = false;
  bool _canViewNutritionEMR = false;
  bool _canViewPhysiotherapyEMR = false;
  int _refreshKey = 0;

  @override
  void initState() {
    super.initState();

    final user = ref.read(authProvider).user;

    // Check permissions
    _canViewAndrologyEMR = PermissionsService.canViewEMR(user);
    _canViewInternalMedicineEMR = PermissionsService.canViewInternalMedicineEMR(
      user,
    );
    _canViewNutritionEMR = PermissionsService.canViewNutritionEMR(user);
    _canViewPhysiotherapyEMR = PermissionsService.canViewPhysiotherapyEMR(user);

    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _navigateToAddScreen(int index) async {
    if (widget.appointment.id.isEmpty) return;

    final user = ref.read(authProvider).user;
    if (user == null ||
        (user.userType != UserType.admin &&
            !PermissionsService.canEditRecord(widget.appointment, user.id))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('غير مصرح لك بإضافة أو تعديل سجلات هذا الموعد'),
        ),
      );
      return;
    }

    if (index == 0) {
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (context) => AddPrescriptionScreen(
            patientId: widget.appointment.patientId,
            patientName: widget.patientName,
            appointmentId: widget.appointment.id,
          ),
        ),
      );
    } else if (index >= 1 && index <= 3) {
      final type = index == 1
          ? MedicalRequestType.lab
          : index == 2
          ? MedicalRequestType.radiology
          : MedicalRequestType.device;

      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (context) => AddMedicalRequestScreen(
            requestType: type,
            patientId: widget.appointment.patientId,
            patientName: widget.patientName,
            appointmentId: widget.appointment.id,
          ),
        ),
      );
    } else if (index == 4) {
      if (_canViewNutritionEMR) {
        await Navigator.push<void>(
          context,
          MaterialPageRoute<void>(
            builder: (context) => NutritionClinicScreen(
              patientId: widget.appointment.patientId,
              appointmentId: widget.appointment.id,
            ),
          ),
        );
      } else if (_canViewPhysiotherapyEMR || _canViewAndrologyEMR) {
        await Navigator.push<void>(
          context,
          MaterialPageRoute<void>(
            builder: (context) => AddEMRScreen(
              patientId: widget.appointment.patientId,
              patientName: widget.patientName,
              appointmentId: widget.appointment.id,
            ),
          ),
        );
      } else if (_canViewInternalMedicineEMR) {
        await Navigator.push<void>(
          context,
          MaterialPageRoute<void>(
            builder: (context) => AddInternalMedicineEMRScreen(
              patientId: widget.appointment.patientId,
              patientName: widget.patientName,
              appointmentId: widget.appointment.id,
            ),
          ),
        );
      }
    }

    if (mounted) {
      setState(() {
        _refreshKey++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    if (authState.isLoading) {
      return const AppLoadingScreen();
    }

    final user = authState.user;

    if (user == null || !user.isActive || user.userType != UserType.doctor) {
      return const AccessDeniedWidget();
    }

    final canEdit = user.userType == UserType.admin ||
        PermissionsService.canEditRecord(widget.appointment, user.id);

    final tabs = <Tab>[
      const Tab(text: 'الوصفات الطبية'),
      const Tab(text: 'التحاليل'),
      const Tab(text: 'الأشعة'),
      const Tab(text: 'الأجهزة'),
      const Tab(text: 'EMR'),
    ];

    final tabViews = <Widget>[
      _AppointmentRecordList(
        key: ValueKey('$_refreshKey-prescription'),
        type: 'prescription',
        appointmentId: widget.appointment.id,
        patientId: widget.appointment.patientId,
        patientName: widget.patientName,
        canEdit: canEdit,
      ),
      _AppointmentRecordList(
        key: ValueKey('$_refreshKey-lab'),
        type: 'lab',
        appointmentId: widget.appointment.id,
        patientId: widget.appointment.patientId,
        patientName: widget.patientName,
        canEdit: canEdit,
      ),
      _AppointmentRecordList(
        key: ValueKey('$_refreshKey-radiology'),
        type: 'radiology',
        appointmentId: widget.appointment.id,
        patientId: widget.appointment.patientId,
        patientName: widget.patientName,
        canEdit: canEdit,
      ),
      _AppointmentRecordList(
        key: ValueKey('$_refreshKey-device'),
        type: 'device',
        appointmentId: widget.appointment.id,
        patientId: widget.appointment.patientId,
        patientName: widget.patientName,
        canEdit: canEdit,
      ),
      Directionality(
        textDirection: ui.TextDirection.ltr,
        child: _AppointmentRecordList(
          key: ValueKey('$_refreshKey-emr'),
          type: _determineEMRType(),
          appointmentId: widget.appointment.id,
          patientId: widget.appointment.patientId,
          patientName: widget.patientName,
          canEdit: canEdit,
        ),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('السجل الطبي للموعد', style: TextStyle(fontSize: 16)),
            Text(
              '${widget.patientName} - ${widget.appointment.appointmentDate.toString().split(' ')[0]}',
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
          tabs: tabs,
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: tabViews,
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: () => _navigateToAddScreen(_tabController.index),
              label: const Text('إضافة جديد'),
              icon: const Icon(Icons.add),
              backgroundColor: AppColors.primary,
            )
          : null,
    );
  }

  String _determineEMRType() {
    if (_canViewNutritionEMR) return 'nutrition_emr';
    if (_canViewPhysiotherapyEMR) return 'physiotherapy_emr';
    if (_canViewAndrologyEMR) return 'emr';
    if (_canViewInternalMedicineEMR) return 'internal_medicine_emr';
    return 'emr';
  }
}

class _AppointmentRecordList extends ConsumerStatefulWidget {
  const _AppointmentRecordList({
    required this.type,
    required this.appointmentId,
    required this.patientId,
    required this.patientName,
    required this.canEdit,
    super.key,
  });
  final String type;
  final String appointmentId;
  final String patientId;
  final String patientName;
  final bool canEdit;

  @override
  ConsumerState<_AppointmentRecordList> createState() =>
      _AppointmentRecordListState();
}

class _AppointmentRecordListState
    extends ConsumerState<_AppointmentRecordList> {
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
    try {
      switch (widget.type) {
        case 'prescription':
          final result = await GetIt.I<PrescriptionRepository>()
              .getPrescriptionsByAppointmentId(widget.appointmentId);
          return result.fold((l) => <dynamic>[], (r) => r);
        case 'lab':
          final result = await GetIt.I<LabRequestRepository>()
              .getLabRequestsByAppointmentId(widget.appointmentId);
          return result.fold((l) => <dynamic>[], (r) => r);
        case 'radiology':
          final result = await GetIt.I<RadiologyRequestRepository>()
              .getRadiologyRequestsByAppointmentId(widget.appointmentId);
          return result.fold((l) => <dynamic>[], (r) => r);
        case 'device':
          final result = await GetIt.I<DeviceRequestRepository>()
              .getDeviceRequestsByAppointmentId(widget.appointmentId);
          return result.fold((l) => <dynamic>[], (r) => r);
        case 'emr':
          final result = await GetIt.I<EMRRepository>()
              .getEMRByAppointmentId(widget.appointmentId);
          return result.fold(
            (l) => <dynamic>[],
            (r) => r != null ? <dynamic>[r] : <dynamic>[],
          );
        case 'internal_medicine_emr':
          final result = await GetIt.I<InternalMedicineEMRRepository>()
              .getEMRByAppointmentId(widget.appointmentId);
          return result.fold(
            (l) => <dynamic>[],
            (r) => r != null ? <dynamic>[r] : <dynamic>[],
          );
        case 'nutrition_emr':
          final result = await GetIt.I<NutritionEMRRepository>()
              .getEMRByAppointmentId(widget.appointmentId);
          return result.fold(
            (l) => <dynamic>[],
            (r) => r != null ? <dynamic>[r] : <dynamic>[],
          );
        case 'physiotherapy_emr':
          final result = await GetIt.I<PhysiotherapyEMRRepository>()
              .getPhysiotherapyEMRByVisit(widget.appointmentId);
          return result.fold(
            (l) => <dynamic>[],
            (r) => r != null ? <dynamic>[r] : <dynamic>[],
          );
        default:
          return [];
      }
    } on Exception catch (e) {
      debugPrint('Error loading records: $e');
      return [];
    }
  }

  String _getDateKey(dynamic item) {
    DateTime? dt;
    if (item is PrescriptionModel) {
      dt = item.createdAt;
    } else if (item is LabRequestModel) {
      dt = item.createdAt;
    } else if (item is RadiologyRequestModel) {
      dt = item.createdAt;
    } else if (item is DeviceRequestModel) {
      dt = item.createdAt;
    } else if (item is EMRModel) {
      dt = item.createdAt;
    } else if (item is InternalMedicineEMRModel) {
      dt = item.createdAt;
    } else if (item is NutritionEMREntity) {
      dt = item.updatedAt;
    } else if (item is PhysiotherapyEMR) {
      dt = item.createdAt;
    }

    if (dt == null) return 'غير محدد';
    return DateFormat('yyyy-MM-dd').format(dt);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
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
            return const Center(child: Text('لا توجد سجلات'));
          }

          // Group items by Date (yyyy-MM-dd)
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

              return RepaintBoundary(
                key: ValueKey('${widget.type}_$dateKey'),
                child: _buildGroupedDateCard(dateKey, dateItems),
              );
            },
          );
        },
      );

  Widget _buildGroupedDateCard(String dateKey, List<dynamic> dateItems) {
    final authState = ref.watch(authProvider);
    final user = authState.user;
    final isDoctor = user?.userType == UserType.doctor;
    final canEdit = widget.canEdit;

    if (widget.type == 'prescription') {
      final prescriptions = dateItems.cast<PrescriptionModel>();
      final first = prescriptions.first;

      return Card(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Column(
          children: [
            // Header
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(12),
                  topRight: Radius.circular(12),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.assignment_outlined, color: Colors.white),
                  const SizedBox(width: 8),
                  const Text(
                    'وصفة طبية',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    dateKey,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.local_hospital,
                        color: Colors.grey,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'د. ${first.doctorName}',
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                  const Divider(),
                  ...prescriptions.map((PrescriptionModel p) {
                    final showEdit =
                        canEdit && user != null && (isDoctor || user.userType == UserType.admin);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'التشخيص: ${p.diagnosis}',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87,
                                ),
                              ),
                              if (showEdit)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                        Icons.edit,
                                        color: AppColors.primary,
                                        size: 20,
                                      ),
                                      onPressed: () {
                                        unawaited(
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute<void>(
                                              builder: (context) =>
                                                  AddPrescriptionScreen(
                                                patientId: widget.patientId,
                                                patientName: widget.patientName,
                                                appointmentId:
                                                    widget.appointmentId,
                                                existingPrescription: p,
                                              ),
                                            ),
                                          ).then((_) => _loadRecords()),
                                        );
                                      },
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: Colors.red,
                                        size: 20,
                                      ),
                                      onPressed: () {
                                        unawaited(_confirmDeletePrescription(p.id));
                                      },
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'الأدوية:',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ...p.medicines.map(_buildMedicineTile),
                          if (p.notes != null && p.notes!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'ملاحظات: ${p.notes}',
                              style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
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

      final isOwner = canEdit && user != null && (isDoctor || user.userType == UserType.admin);

      return MedicalRequestCard(
        title: 'طلب تحليل',
        icon: Icons.biotech_outlined,
        color: AppColors.primary,
        items: allTests,
        notes: allNotes.isEmpty ? null : allNotes,
        doctorName: first.doctorName,
        date: first.createdAt,
        onEdit: isOwner
            ? () {
                unawaited(
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (context) => AddMedicalRequestScreen(
                        requestType: MedicalRequestType.lab,
                        patientId: widget.patientId,
                        patientName: widget.patientName,
                        appointmentId: widget.appointmentId,
                        existingLabRequest: first,
                      ),
                    ),
                  ).then((_) => _loadRecords()),
                );
              }
            : null,
        onDelete: isOwner
            ? () {
                unawaited(_confirmDeleteLabRequest(first.id));
              }
            : null,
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

      final isOwner = canEdit && user != null && (isDoctor || user.userType == UserType.admin);

      return MedicalRequestCard(
        title: 'طلب أشعة',
        icon: Icons.rate_review_outlined,
        color: AppColors.secondary,
        items: allScans,
        notes: allNotes.isEmpty ? null : allNotes,
        doctorName: first.doctorName,
        date: first.createdAt,
        onEdit: isOwner
            ? () {
                unawaited(
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (context) => AddMedicalRequestScreen(
                        requestType: MedicalRequestType.radiology,
                        patientId: widget.patientId,
                        patientName: widget.patientName,
                        appointmentId: widget.appointmentId,
                        existingRadiologyRequest: first,
                      ),
                    ),
                  ).then((_) => _loadRecords()),
                );
              }
            : null,
        onDelete: isOwner
            ? () {
                unawaited(_confirmDeleteRadiologyRequest(first.id));
              }
            : null,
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

      final isOwner = canEdit && user != null && (isDoctor || user.userType == UserType.admin);

      return MedicalRequestCard(
        title: 'طلب جهاز',
        icon: Icons.devices_other,
        color: Colors.indigo,
        items: allDevices,
        notes: allNotes.isEmpty ? null : allNotes,
        doctorName: first.doctorName,
        date: first.createdAt,
        onEdit: isOwner
            ? () {
                unawaited(
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (context) => AddMedicalRequestScreen(
                        requestType: MedicalRequestType.device,
                        patientId: widget.patientId,
                        patientName: widget.patientName,
                        appointmentId: widget.appointmentId,
                        existingDeviceRequest: first,
                      ),
                    ),
                  ).then((_) => _loadRecords()),
                );
              }
            : null,
        onDelete: isOwner
            ? () {
                unawaited(_confirmDeleteDeviceRequest(first.id));
              }
            : null,
      );
    }

    // Default: EMR records or individual fallback
    return Column(
      children: dateItems.map(_buildRecordCard).toList(),
    );
  }

  Widget _buildMedicineTile(Medicine med) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.medication,
              size: 20,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  med.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.access_time, size: 14, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Text(
                      med.frequency,
                      style: TextStyle(
                        color: Colors.grey[700],
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Icon(Icons.date_range, size: 14, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Text(
                      med.duration,
                      style: TextStyle(
                        color: Colors.grey[700],
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                if (med.notes != null && med.notes!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    med.notes!,
                    style: TextStyle(
                      color: Colors.orange[700],
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeletePrescription(String id) async {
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
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirm ?? false) {
      final result =
          await GetIt.I<PrescriptionRepository>().deletePrescription(id);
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
              const SnackBar(content: Text('تم حذف الوصفة بنجاح')),
            );
          }
          _loadRecords();
        },
      );
    }
  }

  Future<void> _confirmDeleteLabRequest(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: const Text('هل أنت متأكد من حذف هذا التحليل الطبي؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirm ?? false) {
      final result = await GetIt.I<LabRequestRepository>().deleteLabRequest(id);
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
              const SnackBar(content: Text('تم حذف طلب التحليل بنجاح')),
            );
          }
          _loadRecords();
        },
      );
    }
  }

  Future<void> _confirmDeleteRadiologyRequest(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: const Text('هل أنت متأكد من حذف هذا الطلب للأسعة؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirm ?? false) {
      final result = await GetIt.I<RadiologyRequestRepository>()
          .deleteRadiologyRequest(id);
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
              const SnackBar(content: Text('تم حذف طلب الأشعة بنجاح')),
            );
          }
          _loadRecords();
        },
      );
    }
  }

  Future<void> _confirmDeleteDeviceRequest(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: const Text('هل أنت متأكد من حذف هذا الجهاز الطبي؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirm ?? false) {
      final result =
          await GetIt.I<DeviceRequestRepository>().deleteDeviceRequest(id);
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
              const SnackBar(content: Text('تم حذف طلب الجهاز بنجاح')),
            );
          }
          _loadRecords();
        },
      );
    }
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
                  appointmentId: widget.appointmentId,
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
                    appointmentId: widget.appointmentId,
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
