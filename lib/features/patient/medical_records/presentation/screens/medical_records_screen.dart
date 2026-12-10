import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/core/models/paginated_result.dart';
import 'package:elajtech/core/services/pdf_service.dart';
import 'package:elajtech/features/appointments/domain/repositories/appointment_repository.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/device_requests/domain/repositories/device_request_repository.dart';
import 'package:elajtech/features/lab_requests/domain/repositories/lab_request_repository.dart';
import 'package:elajtech/features/medical_records/presentation/widgets/medical_record_cards.dart';
import 'package:elajtech/features/prescriptions/domain/repositories/prescription_repository.dart';
import 'package:elajtech/features/radiology_requests/domain/repositories/radiology_request_repository.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/providers/registered_doctors_provider.dart';
import 'package:elajtech/shared/models/device_request_model.dart';
import 'package:elajtech/shared/models/lab_request_model.dart';
import 'package:elajtech/shared/models/prescription_model.dart';
import 'package:elajtech/shared/models/radiology_request_model.dart';
import 'package:elajtech/shared/widgets/appointments/appointment_history_card.dart';
import 'package:elajtech/shared/widgets/notification_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:printing/printing.dart';

const _medicalRecordsCacheDuration = Duration(minutes: 2);
const _medicalRecordsPageSize = 10;

void _cacheProviderFor(Ref<Object?> ref, Duration duration) {
  final link = ref.keepAlive();
  final timer = Timer(duration, link.close);
  ref.onDispose(timer.cancel);
}

PaginatedResult<T> _unwrapOrThrow<T>(
  Either<Failure, PaginatedResult<T>> result,
) {
  return result.fold(
    (failure) => throw Exception(
      failure.message.isNotEmpty
          ? failure.message
          : 'تعذر تحميل السجل الطبي حالياً',
    ),
    (list) => list,
  );
}

final AutoDisposeFutureProviderFamily<List<PrescriptionModel>, String>
    prescriptionByAppointmentProvider =
    FutureProvider.autoDispose.family<List<PrescriptionModel>, String>((
  ref,
  appointmentId,
) async {
  _cacheProviderFor(ref, _medicalRecordsCacheDuration);
  final repository = GetIt.I<PrescriptionRepository>();
  final result =
      await repository.getPrescriptionsByAppointmentId(appointmentId);
  return result.fold(
    (failure) => throw Exception(
      failure.message.isNotEmpty
          ? failure.message
          : 'تعذر تحميل الوصفة الطبية حالياً',
    ),
    (list) => list,
  );
});

final AutoDisposeFutureProviderFamily<List<LabRequestModel>, String>
    labRequestByAppointmentProvider =
    FutureProvider.autoDispose.family<List<LabRequestModel>, String>((
  ref,
  appointmentId,
) async {
  _cacheProviderFor(ref, _medicalRecordsCacheDuration);
  final repository = GetIt.I<LabRequestRepository>();
  final result = await repository.getLabRequestsByAppointmentId(appointmentId);
  return result.fold(
    (failure) => throw Exception(
      failure.message.isNotEmpty ? failure.message : 'تعذر تحميل التحاليل حالياً',
    ),
    (list) => list,
  );
});

final AutoDisposeFutureProviderFamily<List<RadiologyRequestModel>, String>
    radiologyRequestByAppointmentProvider =
    FutureProvider.autoDispose.family<List<RadiologyRequestModel>, String>((
  ref,
  appointmentId,
) async {
  _cacheProviderFor(ref, _medicalRecordsCacheDuration);
  final repository = GetIt.I<RadiologyRequestRepository>();
  final result =
      await repository.getRadiologyRequestsByAppointmentId(appointmentId);
  return result.fold(
    (failure) => throw Exception(
      failure.message.isNotEmpty
          ? failure.message
          : 'تعذر تحميل الأشعة حالياً',
    ),
    (list) => list,
  );
});

final AutoDisposeFutureProviderFamily<List<DeviceRequestModel>, String>
    deviceRequestByAppointmentProvider =
    FutureProvider.autoDispose.family<List<DeviceRequestModel>, String>((
  ref,
  appointmentId,
) async {
  _cacheProviderFor(ref, _medicalRecordsCacheDuration);
  final repository = GetIt.I<DeviceRequestRepository>();
  final result =
      await repository.getDeviceRequestsByAppointmentId(appointmentId);
  return result.fold(
    (failure) => throw Exception(
      failure.message.isNotEmpty
          ? failure.message
          : 'تعذر تحميل الأجهزة الطبية حالياً',
    ),
    (list) => list,
  );
});

// appointmentsPageLimitProvider was removed because appointments are now loaded fully without paging.

final AutoDisposeStateProvider<int> prescriptionsPageLimitProvider =
    StateProvider.autoDispose<int>((ref) {
      _cacheProviderFor(ref, _medicalRecordsCacheDuration);
      return _medicalRecordsPageSize;
    });

final AutoDisposeStateProvider<int> labRequestsPageLimitProvider =
    StateProvider.autoDispose<int>((ref) {
      _cacheProviderFor(ref, _medicalRecordsCacheDuration);
      return _medicalRecordsPageSize;
    });

final AutoDisposeStateProvider<int> radiologyRequestsPageLimitProvider =
    StateProvider.autoDispose<int>((ref) {
      _cacheProviderFor(ref, _medicalRecordsCacheDuration);
      return _medicalRecordsPageSize;
    });

final AutoDisposeStateProvider<int> deviceRequestsPageLimitProvider =
    StateProvider.autoDispose<int>((ref) {
      _cacheProviderFor(ref, _medicalRecordsCacheDuration);
      return _medicalRecordsPageSize;
    });

// Providers
final AutoDisposeFutureProvider<PaginatedResult<PrescriptionModel>>
patientPrescriptionsProvider =
    FutureProvider.autoDispose<PaginatedResult<PrescriptionModel>>((ref) async {
      _cacheProviderFor(ref, _medicalRecordsCacheDuration);
      final limit = ref.watch(prescriptionsPageLimitProvider);
      final user = ref.watch(authProvider).user;
      if (user == null) {
        return const PaginatedResult(items: [], hasMore: false);
      }
      final repository = GetIt.I<PrescriptionRepository>();
      final result = await repository.getPrescriptionsForPatientPage(
        user.id,
        limit: limit,
      );
      return _unwrapOrThrow(result);
    });

final AutoDisposeFutureProvider<PaginatedResult<LabRequestModel>>
patientLabRequestsProvider =
    FutureProvider.autoDispose<PaginatedResult<LabRequestModel>>((ref) async {
      _cacheProviderFor(ref, _medicalRecordsCacheDuration);
      final limit = ref.watch(labRequestsPageLimitProvider);
      final user = ref.watch(authProvider).user;
      if (user == null) {
        return const PaginatedResult(items: [], hasMore: false);
      }
      final repository = GetIt.I<LabRequestRepository>();
      final result = await repository.getLabRequestsForPatientPage(
        user.id,
        limit: limit,
      );
      return _unwrapOrThrow(result);
    });

final AutoDisposeFutureProvider<PaginatedResult<RadiologyRequestModel>>
patientRadiologyRequestsProvider =
    FutureProvider.autoDispose<PaginatedResult<RadiologyRequestModel>>((
      ref,
    ) async {
      _cacheProviderFor(ref, _medicalRecordsCacheDuration);
      final limit = ref.watch(radiologyRequestsPageLimitProvider);
      final user = ref.watch(authProvider).user;
      if (user == null) {
        return const PaginatedResult(items: [], hasMore: false);
      }
      final repository = GetIt.I<RadiologyRequestRepository>();
      final result = await repository.getRadiologyRequestsForPatientPage(
        user.id,
        limit: limit,
      );
      return _unwrapOrThrow(result);
    });

final AutoDisposeFutureProvider<PaginatedResult<DeviceRequestModel>>
patientDeviceRequestsProvider =
    FutureProvider.autoDispose<PaginatedResult<DeviceRequestModel>>((
      ref,
    ) async {
      _cacheProviderFor(ref, _medicalRecordsCacheDuration);
      final limit = ref.watch(deviceRequestsPageLimitProvider);
      final user = ref.watch(authProvider).user;
      if (user == null) {
        return const PaginatedResult(items: [], hasMore: false);
      }
      final repository = GetIt.I<DeviceRequestRepository>();
      final result = await repository.getDeviceRequestsForPatientPage(
        user.id,
        limit: limit,
      );
      return _unwrapOrThrow(result);
    });

final AutoDisposeFutureProvider<List<AppointmentModel>>
appointmentsProvider =
    FutureProvider.autoDispose<List<AppointmentModel>>(
      (ref) async {
        _cacheProviderFor(ref, _medicalRecordsCacheDuration);
        final user = ref.watch(authProvider).user;
        if (user == null) {
          return [];
        }
        final repository = GetIt.I<AppointmentRepository>();
        final result = await repository.getAppointmentsForPatient(user.id);
        
        return result.fold(
          (failure) => throw Exception(
            failure.message.isNotEmpty
                ? failure.message
                : 'تعذر تحميل السجل الطبي حالياً',
          ),
          (list) {
            final now = DateTime.now();
            final pastAppointments = list.where((apt) {
              if (apt.status == AppointmentStatus.completed ||
                  apt.status == AppointmentStatus.cancelled ||
                  apt.status == AppointmentStatus.missed ||
                  apt.status == AppointmentStatus.declined ||
                  apt.status == AppointmentStatus.endedPendingConfirmation ||
                  apt.status == AppointmentStatus.notCompleted) {
                return true;
              }
              return apt.fullDateTime.isBefore(now);
            }).toList()..sort((a, b) => b.effectiveEndOrFullDateTime.compareTo(a.effectiveEndOrFullDateTime));
            return pastAppointments;
          },
        );
      },
    );

final AutoDisposeStateProvider<String?> selectedDoctorIdProvider =
    StateProvider.autoDispose<String?>((ref) => null);

final AutoDisposeStateProvider<AppointmentStatus?> selectedAppointmentStatusProvider =
    StateProvider.autoDispose<AppointmentStatus?>((ref) => null);

final AutoDisposeProvider<List<MapEntry<String, String>>> uniqueDoctorsProvider =
    Provider.autoDispose<List<MapEntry<String, String>>>((ref) {
  final doctorsList = ref.watch(doctorsListProvider).valueOrNull ?? [];
  final sorted = doctorsList
      .map((d) => MapEntry(d.id, d.fullName))
      .toList()
    ..sort((a, b) => a.value.compareTo(b.value));
  return sorted;
});

class MedicalRecordsScreen extends ConsumerStatefulWidget {
  const MedicalRecordsScreen({super.key, this.initialIndex = 0});
  final int initialIndex;

  @override
  ConsumerState<MedicalRecordsScreen> createState() =>
      _MedicalRecordsScreenState();
}

class _MedicalRecordsScreenState extends ConsumerState<MedicalRecordsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late final Set<int> _activatedTabs;

  @override
  void initState() {
    super.initState();
    final initialTabIndex = widget.initialIndex.clamp(0, 4);
    _activatedTabs = <int>{initialTabIndex};
    _tabController = TabController(
      length: 5,
      vsync: this,
      initialIndex: initialTabIndex,
    )..addListener(_handleTabChange);
  }

  void _handleTabChange() {
    setState(() {
      _activatedTabs.add(_tabController.index);
    });
  }

  DropdownMenuItem<AppointmentStatus?> _buildStatusDropdownItem(
    AppointmentStatus status,
    String label,
  ) {
    return DropdownMenuItem<AppointmentStatus?>(
      value: status,
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_handleTabChange)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final doctors = ref.watch(uniqueDoctorsProvider);
    final selectedDoctorId = ref.watch(selectedDoctorIdProvider);
    final selectedStatus = ref.watch(selectedAppointmentStatusProvider);
    final isAppointmentsTab = _tabController.index == 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('السجل الطبي'),
        leading: Navigator.canPop(context)
            ? const BackButton()
            : const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: NotificationIcon(showBackground: true),
              ),
        actions: Navigator.canPop(context)
            ? const [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: NotificationIcon(showBackground: true),
                ),
              ]
            : null,
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: 'المواعيد'),
            Tab(text: 'الوصفات الطبية'),
            Tab(text: 'التحاليل'),
            Tab(text: 'الأشعة'),
            Tab(text: 'الأجهزة'),
          ],
        ),
      ),
      body: Column(
        children: [
          if (doctors.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              AppleRadius.chip,
                            ),
                            border: Border.all(color: AppleColors.borderSoft),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String?>(
                              value: doctors.any(
                                (entry) => entry.key == selectedDoctorId,
                              )
                                  ? selectedDoctorId
                                  : null,
                              isExpanded: true,
                              hint: const Text(
                                'تصفية حسب الطبيب',
                                style: TextStyle(
                                  color: AppleColors.accent,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  child: Text(
                                    'كل الأطباء',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                ),
                                ...doctors.map(
                                  (entry) => DropdownMenuItem<String?>(
                                    value: entry.key,
                                    child: Text(
                                      entry.value,
                                      style: const TextStyle(fontSize: 12),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) {
                                ref
                                    .read(selectedDoctorIdProvider.notifier)
                                    .state = value;
                              },
                            ),
                          ),
                        ),
                      ),
                      if (isAppointmentsTab) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                AppleRadius.chip,
                              ),
                              border: Border.all(
                                color: AppleColors.borderSoft,
                              ),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<AppointmentStatus?>(
                                value: selectedStatus,
                                isExpanded: true,
                                hint: const Text(
                                  'كل الحالات',
                                  style: TextStyle(
                                    color: AppleColors.accent,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                                items: [
                                  const DropdownMenuItem<AppointmentStatus?>(
                                    child: Text(
                                      'كل الحالات',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                    ),
                                  ),
                                  _buildStatusDropdownItem(AppointmentStatus.completed, 'مكتمل'),
                                  _buildStatusDropdownItem(AppointmentStatus.confirmed, 'مؤكد'),
                                  _buildStatusDropdownItem(AppointmentStatus.scheduled, 'مجدول'),
                                  _buildStatusDropdownItem(AppointmentStatus.pending, 'قيد الانتظار'),
                                  _buildStatusDropdownItem(AppointmentStatus.cancelled, 'ملغي'),
                                  _buildStatusDropdownItem(AppointmentStatus.missed, 'فائت'),
                                  _buildStatusDropdownItem(AppointmentStatus.notCompleted, 'غير مكتمل'),
                                ],
                                onChanged: (value) {
                                  ref
                                      .read(selectedAppointmentStatusProvider.notifier)
                                      .state = value;
                                },
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _AppointmentsTab(isActive: _activatedTabs.contains(0)),
                _PrescriptionsTab(isActive: _activatedTabs.contains(1)),
                _LabTestsTab(isActive: _activatedTabs.contains(2)),
                _ImagingTab(isActive: _activatedTabs.contains(3)),
                _MedicalDevicesTab(isActive: _activatedTabs.contains(4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AppointmentsTab extends ConsumerWidget {
  const _AppointmentsTab({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isActive) {
      return const _DeferredTabPlaceholder(
        message: 'اختر هذا التبويب لتحميل سجل المواعيد',
      );
    }

    final appointmentsAsync = ref.watch(appointmentsProvider);

    return appointmentsAsync.when(
      loading: () => const _MedicalRecordsLoadingState(
        message: 'جاري تحميل المواعيد...',
      ),
      error: (err, stack) => _MedicalRecordsErrorState(
        message: 'تعذر تحميل المواعيد',
        onRetry: () => ref.invalidate(appointmentsProvider),
      ),
      data: (appointments) {
        final selectedDoctorId = ref.watch(selectedDoctorIdProvider);
        final selectedStatus = ref.watch(selectedAppointmentStatusProvider);
        final filteredByDoctor = selectedDoctorId == null
            ? appointments.toList()
            : appointments
                .where((item) => item.doctorId == selectedDoctorId)
                .toList();

        final filteredItems = selectedStatus == null
            ? filteredByDoctor
            : filteredByDoctor
                .where((item) => item.status == selectedStatus)
                .toList();

        // Sort appointments descending by exact combined date and time
        // ignore: cascade_invocations
        filteredItems.sort((a, b) => b.effectiveEndOrFullDateTime.compareTo(a.effectiveEndOrFullDateTime));

        if (filteredItems.isEmpty) {
          return _MedicalRecordsEmptyState(
            message: selectedDoctorId == null
                ? 'لا يوجد مواعيد سابقة'
                : 'لا يوجد مواعيد سابقة مع هذا الطبيب',
            onRefresh: () async {
              final _ = await ref.refresh(appointmentsProvider.future);
            },
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            final _ = await ref.refresh(appointmentsProvider.future);
          },
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: 100,
            ),
            itemCount: filteredItems.length,
            separatorBuilder: (context, index) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final appointment = filteredItems[index];
              return AppointmentHistoryCard(
                appointment: appointment,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => _AppointmentMedicalRecordScreen(
                      appointment: appointment,
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _PrescriptionsTab extends ConsumerWidget {
  const _PrescriptionsTab({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isActive) {
      return const _DeferredTabPlaceholder(
        message: 'افتح الوصفات الطبية عند الحاجة لتسريع التحميل',
      );
    }

    final prescriptionsAsync = ref.watch(patientPrescriptionsProvider);

    return prescriptionsAsync.when(
      loading: () => const _MedicalRecordsLoadingState(
        message: 'جاري تحميل الوصفات الطبية...',
      ),
      error: (err, stack) => _MedicalRecordsErrorState(
        message: 'تعذر تحميل الوصفات الطبية',
        onRetry: () => ref.invalidate(patientPrescriptionsProvider),
      ),
      data: (prescriptions) {
        final selectedDoctorId = ref.watch(selectedDoctorIdProvider);
        final filteredItems = selectedDoctorId == null
            ? prescriptions.items
            : prescriptions.items
                .where((item) => item.doctorId == selectedDoctorId)
                .toList();

        if (filteredItems.isEmpty) {
          return _MedicalRecordsEmptyState(
            message: selectedDoctorId == null
                ? 'لا يوجد وصفات طبية'
                : 'لا يوجد وصفات طبية من هذا الطبيب',
            onRefresh: () async {
              ref.read(prescriptionsPageLimitProvider.notifier).state =
                  _medicalRecordsPageSize;
              final _ = await ref.refresh(patientPrescriptionsProvider.future);
            },
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            ref.read(prescriptionsPageLimitProvider.notifier).state =
                _medicalRecordsPageSize;
            final _ = await ref.refresh(patientPrescriptionsProvider.future);
          },
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: 100,
            ),
            itemCount:
                filteredItems.length + (prescriptions.hasMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == filteredItems.length) {
                return _LoadMoreButton(
                  onPressed: () {
                    ref.read(prescriptionsPageLimitProvider.notifier).state +=
                        _medicalRecordsPageSize;
                  },
                );
              }
              final prescription = filteredItems[index];
              return PrescriptionCard(
                prescription: prescription,
                onDownloadPdf: () async {
                  try {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('جاري إنشاء ملف PDF...')),
                    );
                    final pdfBytes = await PdfService.generatePrescriptionPdf(
                      prescription,
                    );
                    await Printing.layoutPdf(
                      onLayout: (format) => pdfBytes,
                      name: 'prescription_${prescription.id}.pdf',
                    );
                  } on Exception catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
                    }
                  }
                },
              );
            },
          ),
        );
      },
    );
  }
}

class _LabTestsTab extends ConsumerWidget {
  const _LabTestsTab({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isActive) {
      return const _DeferredTabPlaceholder(
        message: 'افتح التحاليل عند الحاجة لتحميلها بشكل مستقل',
      );
    }

    final labsAsync = ref.watch(patientLabRequestsProvider);

    return labsAsync.when(
      loading: () => const _MedicalRecordsLoadingState(
        message: 'جاري تحميل التحاليل...',
      ),
      error: (err, stack) => _MedicalRecordsErrorState(
        message: 'تعذر تحميل طلبات التحاليل',
        onRetry: () => ref.invalidate(patientLabRequestsProvider),
      ),
      data: (requests) {
        final selectedDoctorId = ref.watch(selectedDoctorIdProvider);
        final filteredItems = selectedDoctorId == null
            ? requests.items
            : requests.items
                .where((item) => item.doctorId == selectedDoctorId)
                .toList();

        if (filteredItems.isEmpty) {
          return _MedicalRecordsEmptyState(
            message: selectedDoctorId == null
                ? 'لا يوجد طلبات تحليل'
                : 'لا يوجد طلبات تحليل من هذا الطبيب',
            onRefresh: () async {
              ref.read(labRequestsPageLimitProvider.notifier).state =
                  _medicalRecordsPageSize;
              final _ = await ref.refresh(patientLabRequestsProvider.future);
            },
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            ref.read(labRequestsPageLimitProvider.notifier).state =
                _medicalRecordsPageSize;
            final _ = await ref.refresh(patientLabRequestsProvider.future);
          },
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: 100,
            ),
            itemCount: filteredItems.length + (requests.hasMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == filteredItems.length) {
                return _LoadMoreButton(
                  onPressed: () {
                    ref.read(labRequestsPageLimitProvider.notifier).state +=
                        _medicalRecordsPageSize;
                  },
                );
              }
              final req = filteredItems[index];
              return MedicalRequestCard(
                title: 'طلب تحليل',
                icon: Icons.biotech_outlined,
                color: AppColors.primary,
                items: req.testNames,
                notes: req.notes,
                doctorName: req.doctorName,
                date: req.createdAt,
                onDownloadPdf: () async {
                  try {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('جاري إنشاء ملف PDF...')),
                    );
                    final pdfBytes = await PdfService.generateLabRequestPdf(
                      req,
                    );
                    await Printing.layoutPdf(
                      onLayout: (format) => pdfBytes,
                      name: 'lab_request_${req.id}.pdf',
                    );
                  } on Exception catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
                    }
                  }
                },
              );
            },
          ),
        );
      },
    );
  }
}

class _ImagingTab extends ConsumerWidget {
  const _ImagingTab({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isActive) {
      return const _DeferredTabPlaceholder(
        message: 'سيتم تحميل الأشعة فقط عند فتح هذا التبويب',
      );
    }

    final radiologyAsync = ref.watch(patientRadiologyRequestsProvider);

    return radiologyAsync.when(
      loading: () => const _MedicalRecordsLoadingState(
        message: 'جاري تحميل طلبات الأشعة...',
      ),
      error: (err, stack) => _MedicalRecordsErrorState(
        message: 'تعذر تحميل طلبات الأشعة',
        onRetry: () => ref.invalidate(patientRadiologyRequestsProvider),
      ),
      data: (requests) {
        final selectedDoctorId = ref.watch(selectedDoctorIdProvider);
        final filteredItems = selectedDoctorId == null
            ? requests.items
            : requests.items
                .where((item) => item.doctorId == selectedDoctorId)
                .toList();

        if (filteredItems.isEmpty) {
          return _MedicalRecordsEmptyState(
            message: selectedDoctorId == null
                ? 'لا يوجد طلبات أشعة'
                : 'لا يوجد طلبات أشعة من هذا الطبيب',
            onRefresh: () async {
              ref.read(radiologyRequestsPageLimitProvider.notifier).state =
                  _medicalRecordsPageSize;
              final _ = await ref.refresh(
                patientRadiologyRequestsProvider.future,
              );
            },
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            ref.read(radiologyRequestsPageLimitProvider.notifier).state =
                _medicalRecordsPageSize;
            final _ = await ref.refresh(
              patientRadiologyRequestsProvider.future,
            );
          },
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: 100,
            ),
            itemCount: filteredItems.length + (requests.hasMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == filteredItems.length) {
                return _LoadMoreButton(
                  onPressed: () {
                    ref
                            .read(radiologyRequestsPageLimitProvider.notifier)
                            .state +=
                        _medicalRecordsPageSize;
                  },
                );
              }
              final req = filteredItems[index];
              return MedicalRequestCard(
                title: 'طلب أشعة',
                icon: Icons.rate_review_outlined,
                color: AppColors.secondary,
                items: req.scanTypes,
                notes: req.notes,
                doctorName: req.doctorName,
                date: req.createdAt,
                onDownloadPdf: () async {
                  try {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('جاري إنشاء ملف PDF...')),
                    );
                    final pdfBytes =
                        await PdfService.generateRadiologyRequestPdf(req);
                    await Printing.layoutPdf(
                      onLayout: (format) => pdfBytes,
                      name: 'radiology_request_${req.id}.pdf',
                    );
                  } on Exception catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
                    }
                  }
                },
              );
            },
          ),
        );
      },
    );
  }
}

class _MedicalDevicesTab extends ConsumerWidget {
  const _MedicalDevicesTab({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isActive) {
      return const _DeferredTabPlaceholder(
        message: 'سيتم تحميل الأجهزة الطبية عند فتح التبويب فقط',
      );
    }

    final devicesAsync = ref.watch(patientDeviceRequestsProvider);

    return devicesAsync.when(
      loading: () => const _MedicalRecordsLoadingState(
        message: 'جاري تحميل الأجهزة الطبية...',
      ),
      error: (err, stack) => _MedicalRecordsErrorState(
        message: 'تعذر تحميل طلبات الأجهزة',
        onRetry: () => ref.invalidate(patientDeviceRequestsProvider),
      ),
      data: (requests) {
        final selectedDoctorId = ref.watch(selectedDoctorIdProvider);
        final filteredItems = selectedDoctorId == null
            ? requests.items
            : requests.items
                .where((item) => item.doctorId == selectedDoctorId)
                .toList();

        if (filteredItems.isEmpty) {
          return _MedicalRecordsEmptyState(
            message: selectedDoctorId == null
                ? 'لا يوجد طلبات أجهزة'
                : 'لا يوجد طلبات أجهزة من هذا الطبيب',
            onRefresh: () async {
              ref.read(deviceRequestsPageLimitProvider.notifier).state =
                  _medicalRecordsPageSize;
              final _ = await ref.refresh(patientDeviceRequestsProvider.future);
            },
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            ref.read(deviceRequestsPageLimitProvider.notifier).state =
                _medicalRecordsPageSize;
            final _ = await ref.refresh(patientDeviceRequestsProvider.future);
          },
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: 100,
            ),
            itemCount: filteredItems.length + (requests.hasMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == filteredItems.length) {
                return _LoadMoreButton(
                  onPressed: () {
                    ref.read(deviceRequestsPageLimitProvider.notifier).state +=
                        _medicalRecordsPageSize;
                  },
                );
              }
              final req = filteredItems[index];
              return MedicalRequestCard(
                title: 'طلب جهاز',
                icon: Icons.devices_other,
                color: Colors.indigo,
                items: req.deviceNames,
                notes: req.notes,
                doctorName: req.doctorName,
                date: req.createdAt,
                onDownloadPdf: () async {
                  try {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('جاري إنشاء ملف PDF...')),
                    );
                    final pdfBytes = await PdfService.generateDeviceRequestPdf(
                      req,
                    );
                    await Printing.layoutPdf(
                      onLayout: (format) => pdfBytes,
                      name: 'device_request_${req.id}.pdf',
                    );
                  } on Exception catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
                    }
                  }
                },
              );
            },
          ),
        );
      },
    );
  }
}

class _DeferredTabPlaceholder extends StatelessWidget {
  const _DeferredTabPlaceholder({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.bolt_outlined,
              size: 42,
              color: AppColors.primary.withValues(alpha: 0.8),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MedicalRecordsLoadingState extends StatelessWidget {
  const _MedicalRecordsLoadingState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: 4,
      separatorBuilder: (_, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondaryLight,
              ),
            ),
          );
        }

        return Container(
          height: 110,
          decoration: BoxDecoration(
            color: AppleColors.scaffoldBg,
            borderRadius: BorderRadius.circular(AppleRadius.listCard),
            border: Border.all(color: AppleColors.border),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 14,
                  width: 120,
                  decoration: BoxDecoration(
                    color: AppleColors.border,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  height: 12,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppleColors.border,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 12,
                  width: 180,
                  decoration: BoxDecoration(
                    color: AppleColors.borderSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MedicalRecordsErrorState extends StatelessWidget {
  const _MedicalRecordsErrorState({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: AppColors.error),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'يمكنك المحاولة مرة أخرى دون إعادة تحميل بقية السجل الطبي.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MedicalRecordsEmptyState extends StatelessWidget {
  const _MedicalRecordsEmptyState({
    required this.message,
    required this.onRefresh,
  });

  final String message;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        children: [
          const SizedBox(height: 60),
          const Icon(
            Icons.inventory_2_outlined,
            size: 48,
            color: AppColors.textSecondaryLight,
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'اسحب لأسفل للتحديث أو عد لاحقاً إذا تمت إضافة بيانات جديدة.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadMoreButton extends StatelessWidget {
  const _LoadMoreButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.expand_more),
        label: const Text('تحميل المزيد'),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Appointment Medical Record Screen (Tabbed View for Single Appointment)
// ─────────────────────────────────────────────────────────────────────────────

/// [_AppointmentMedicalRecordScreen] displays all medical records (prescription,
/// lab requests, radiology requests, and device requests) linked to a single
/// completed appointment in a clean tabbed layout.
///
/// [_AppointmentMedicalRecordScreen] يعرض جميع السجلات الطبية (الوصفة الطبية،
/// طلبات التحاليل، طلبات الأشعة، وطلبات الأجهزة) المرتبطة بموعد مكتمل محدد
/// في تخطيط تبويبات منسق.
class _AppointmentMedicalRecordScreen extends ConsumerWidget {
  const _AppointmentMedicalRecordScreen({required this.appointment});

  final AppointmentModel appointment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'سجل موعد د. ${appointment.doctorName}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          centerTitle: true,
          elevation: 0,
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'الوصفة الطبية'),
              Tab(text: 'التحاليل'),
              Tab(text: 'الأشعة'),
              Tab(text: 'الأجهزة'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _PrescriptionSubTab(appointmentId: appointment.id),
            _LabsSubTab(appointmentId: appointment.id),
            _RadiologySubTab(appointmentId: appointment.id),
            _DevicesSubTab(appointmentId: appointment.id),
          ],
        ),
      ),
    );
  }
}

class _PrescriptionSubTab extends ConsumerWidget {
  const _PrescriptionSubTab({required this.appointmentId});
  final String appointmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prescriptionsAsync =
        ref.watch(prescriptionByAppointmentProvider(appointmentId));

    return prescriptionsAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(),
      ),
      error: (err, _) => Center(
        child: Text('حدث خطأ: $err'),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const _AppointmentEmptyState(
            message: 'لا توجد وصفة طبية لهذا الموعد',
            icon: Icons.medical_services_outlined,
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final prescription = list[index];
            return PrescriptionCard(
              prescription: prescription,
              onDownloadPdf: () async {
                try {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('جاري إنشاء ملف PDF...'),
                    ),
                  );
                  final pdfBytes =
                      await PdfService.generatePrescriptionPdf(prescription);
                  await Printing.layoutPdf(
                    onLayout: (format) => pdfBytes,
                    name: 'prescription_${prescription.id}.pdf',
                  );
                } on Exception catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('حدث خطأ أثناء إنشاء الملف: $e'),
                      ),
                    );
                  }
                }
              },
            );
          },
        );
      },
    );
  }
}

class _LabsSubTab extends ConsumerWidget {
  const _LabsSubTab({required this.appointmentId});
  final String appointmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labsAsync = ref.watch(labRequestByAppointmentProvider(appointmentId));

    return labsAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(),
      ),
      error: (err, _) => Center(
        child: Text('حدث خطأ: $err'),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const _AppointmentEmptyState(
            message: 'لا توجد طلبات تحاليل لهذا الموعد',
            icon: Icons.biotech_outlined,
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final req = list[index];
            return MedicalRequestCard(
              title: 'طلب تحليل',
              icon: Icons.biotech_outlined,
              color: AppColors.primary,
              items: req.testNames,
              notes: req.notes,
              doctorName: req.doctorName,
              date: req.createdAt,
              onDownloadPdf: () async {
                try {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('جاري إنشاء ملف PDF...')),
                  );
                  final pdfBytes = await PdfService.generateLabRequestPdf(req);
                  await Printing.layoutPdf(
                    onLayout: (format) => pdfBytes,
                    name: 'lab_request_${req.id}.pdf',
                  );
                } on Exception catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('حدث خطأ: $e')),
                    );
                  }
                }
              },
            );
          },
        );
      },
    );
  }
}

class _RadiologySubTab extends ConsumerWidget {
  const _RadiologySubTab({required this.appointmentId});
  final String appointmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final radiologyAsync =
        ref.watch(radiologyRequestByAppointmentProvider(appointmentId));

    return radiologyAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(),
      ),
      error: (err, _) => Center(
        child: Text('حدث خطأ: $err'),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const _AppointmentEmptyState(
            message: 'لا توجد طلبات أشعة لهذا الموعد',
            icon: Icons.rate_review_outlined,
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final req = list[index];
            return MedicalRequestCard(
              title: 'طلب أشعة',
              icon: Icons.rate_review_outlined,
              color: AppColors.secondary,
              items: req.scanTypes,
              notes: req.notes,
              doctorName: req.doctorName,
              date: req.createdAt,
              onDownloadPdf: () async {
                try {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('جاري إنشاء ملف PDF...')),
                  );
                  final pdfBytes =
                      await PdfService.generateRadiologyRequestPdf(req);
                  await Printing.layoutPdf(
                    onLayout: (format) => pdfBytes,
                    name: 'radiology_request_${req.id}.pdf',
                  );
                } on Exception catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('حدث خطأ: $e')),
                    );
                  }
                }
              },
            );
          },
        );
      },
    );
  }
}

class _DevicesSubTab extends ConsumerWidget {
  const _DevicesSubTab({required this.appointmentId});
  final String appointmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devicesAsync =
        ref.watch(deviceRequestByAppointmentProvider(appointmentId));

    return devicesAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(),
      ),
      error: (err, _) => Center(
        child: Text('حدث خطأ: $err'),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const _AppointmentEmptyState(
            message: 'لا توجد طلبات أجهزة طبية لهذا الموعد',
            icon: Icons.devices_other,
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final req = list[index];
            return MedicalRequestCard(
              title: 'طلب جهاز',
              icon: Icons.devices_other,
              color: Colors.indigo,
              items: req.deviceNames,
              notes: req.notes,
              doctorName: req.doctorName,
              date: req.createdAt,
              onDownloadPdf: () async {
                try {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('جاري إنشاء ملف PDF...')),
                  );
                  final pdfBytes =
                      await PdfService.generateDeviceRequestPdf(req);
                  await Printing.layoutPdf(
                    onLayout: (format) => pdfBytes,
                    name: 'device_request_${req.id}.pdf',
                  );
                } on Exception catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('حدث خطأ: $e')),
                    );
                  }
                }
              },
            );
          },
        );
      },
    );
  }
}

class _AppointmentEmptyState extends StatelessWidget {
  const _AppointmentEmptyState({
    required this.message,
    required this.icon,
  });

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 64,
                color: AppColors.primary.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'لم يتم تسجيل هذا النوع من البيانات في هذا الموعد.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
