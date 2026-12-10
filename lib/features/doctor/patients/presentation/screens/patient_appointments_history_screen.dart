import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/features/appointments/domain/repositories/appointment_repository.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/medical_records/presentation/screens/appointment_medical_record_screen.dart';
import 'package:elajtech/features/patient/appointments/presentation/widgets/appointment_card_widget.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/widgets/access_denied_widget.dart';
import 'package:elajtech/shared/widgets/feature_error_boundary.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';

/// Patient Appointments History Screen — شاشة سجل مواعيد المريض
///
/// Displays a full-screen list of appointments for a specific patient.
/// Opened from the doctor's/admin's "My Patients" screen when tapping
/// a patient card or the history icon.
///
/// Each appointment card shows:
/// - Date in `yyyy/MM/dd` format
/// - Status badge (completed/cancelled/confirmed/pending)
/// - Time slot with clock icon
/// - Doctor name with person icon
/// - Specialization with medical icon
///
/// Tapping an appointment navigates to the appointment medical record screen
/// to view notes, prescriptions, etc. for that specific appointment.
class PatientAppointmentsHistoryScreen extends ConsumerStatefulWidget {
  const PatientAppointmentsHistoryScreen({
    required this.patientId,
    required this.patientName,
    super.key,
  });

  /// The Firestore document ID of the patient whose appointments to display.
  final String patientId;

  /// The patient's full name, used in the AppBar and passed to detail screens.
  final String patientName;

  @override
  ConsumerState<PatientAppointmentsHistoryScreen> createState() =>
      _PatientAppointmentsHistoryScreenState();
}

class _PatientAppointmentsHistoryScreenState
    extends ConsumerState<PatientAppointmentsHistoryScreen> {
  late Future<List<AppointmentModel>> _appointmentsFuture;
  AppointmentStatus? _selectedStatus;
  String? _selectedDoctorId;

  @override
  void initState() {
    super.initState();
    _loadAppointments();
  }

  DropdownMenuItem<AppointmentStatus?> _buildStatusDropdownItem(
    AppointmentStatus? status,
    String label,
  ) {
    return DropdownMenuItem<AppointmentStatus?>(
      value: status,
      child: Text(
        label,
        style: const TextStyle(fontSize: 14, color: AppColors.textPrimaryLight),
      ),
    );
  }

  /// Fetches appointments for the current patient from the repository.
  void _loadAppointments() {
    if (kDebugMode) {
      debugPrint(
        '📋 [PatientAppointmentsHistoryScreen] Loading appointments for '
        'patientId: ${widget.patientId.substring(0, 6)}...',
      );
    }
    setState(() {
      _appointmentsFuture = GetIt.I<AppointmentRepository>()
          .getAppointmentsForPatient(widget.patientId)
          .then(
            (result) => result.fold(
              (failure) => throw Exception(failure.message),
              (list) => list,
            ),
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    // ── Auth Safety: verify the caller is authenticated and active ──
    final user = ref.watch(authProvider).user;
    if (user == null || !user.isActive) return const AccessDeniedWidget();
    // Only doctors and admins may view another patient's appointments.
    if (user.userType == UserType.patient && user.id != widget.patientId) {
      return const AccessDeniedWidget();
    }

    return FeatureErrorBoundary(
      screenName: 'PatientAppointmentsHistoryScreen',
      builder: (context) => Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('سجل المواعيد', style: TextStyle(fontSize: 16)),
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
      body: FutureBuilder<List<AppointmentModel>>(
        future: _appointmentsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 48,
                    color: AppColors.error,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'حدث خطأ: ${snapshot.error}',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _loadAppointments,
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            );
          }

          final appointments = snapshot.data ?? [];

          if (appointments.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 64,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'لا توجد مواعيد سابقة لهذا المريض',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            );
          }

          final doctorsMap = <String, String>{};
          for (final apt in appointments) {
            if (apt.doctorId.isNotEmpty && apt.doctorName.isNotEmpty) {
              doctorsMap[apt.doctorId] = apt.doctorName;
            }
          }
          final doctors = doctorsMap.entries.toList();

          final filteredAppointments = appointments.where((apt) {
            if (_selectedDoctorId != null && apt.doctorId != _selectedDoctorId) {
              return false;
            }
            if (_selectedStatus != null) {
              var displayStatus = apt.status;
              if (apt.isExpired) {
                if (displayStatus == AppointmentStatus.calling ||
                    displayStatus == AppointmentStatus.missed ||
                    displayStatus == AppointmentStatus.confirmed ||
                    displayStatus == AppointmentStatus.scheduled) {
                  displayStatus = AppointmentStatus.missed;
                } else if (displayStatus == AppointmentStatus.inProgress) {
                  displayStatus = AppointmentStatus.notCompleted;
                }
              }
              if (displayStatus != _selectedStatus && apt.status != _selectedStatus) {
                return false;
              }
            }
            return true;
          }).toList()..sort((a, b) => b.effectiveEndOrFullDateTime.compareTo(a.effectiveEndOrFullDateTime));

          return RefreshIndicator(
            onRefresh: () async => _loadAppointments(),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      if (doctors.isNotEmpty) ...[
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String?>(
                                value: doctorsMap.containsKey(_selectedDoctorId)
                                    ? _selectedDoctorId
                                    : null,
                                isExpanded: true,
                                icon: const Icon(Icons.person_outline, size: 18, color: AppColors.primary),
                                hint: const Text(
                                  'كل الأطباء',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                                items: [
                                  const DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text(
                                      'كل الأطباء',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                    ),
                                  ),
                                  ...doctors.map(
                                    (entry) => DropdownMenuItem<String?>(
                                      value: entry.key,
                                      child: Text(
                                        entry.value,
                                        style: const TextStyle(fontSize: 13),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                                onChanged: (value) {
                                  setState(() {
                                    _selectedDoctorId = value;
                                  });
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<AppointmentStatus?>(
                              value: _selectedStatus,
                              isExpanded: true,
                              icon: const Icon(Icons.filter_list, size: 18, color: AppColors.primary),
                              items: [
                                _buildStatusDropdownItem(null, 'كل المواعيد'),
                                _buildStatusDropdownItem(AppointmentStatus.completed, 'مكتمل'),
                                _buildStatusDropdownItem(AppointmentStatus.confirmed, 'مؤكد'),
                                _buildStatusDropdownItem(AppointmentStatus.scheduled, 'مجدول'),
                                _buildStatusDropdownItem(AppointmentStatus.pending, 'قيد الانتظار'),
                                _buildStatusDropdownItem(AppointmentStatus.cancelled, 'ملغي'),
                                _buildStatusDropdownItem(AppointmentStatus.missed, 'فائت'),
                                _buildStatusDropdownItem(AppointmentStatus.notCompleted, 'غير مكتمل'),
                              ],
                              onChanged: (value) {
                                setState(() {
                                  _selectedStatus = value;
                                });
                              },
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: filteredAppointments.isEmpty
                      ? Center(
                          child: Text(
                            'لا توجد مواعيد تطابق الفلتر المحدد',
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 16),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: filteredAppointments.length,
                          itemBuilder: (context, index) {
                            final appointment = filteredAppointments[index];
                            return AppointmentCardWidget(
                              appointment: appointment,
                              isDoctorView: true,
                              isPastTab: true,
                              onMedicalRecordTap: () async {
                                await Navigator.push<void>(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (context) => AppointmentMedicalRecordScreen(
                                      appointment: appointment,
                                      patientName: widget.patientName,
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
}
