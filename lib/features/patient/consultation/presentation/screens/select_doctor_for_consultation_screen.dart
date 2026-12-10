import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/features/auth/presentation/helpers/guest_auth_guard.dart';
import 'package:elajtech/features/patient/appointments/presentation/screens/book_appointment_screen.dart';
import 'package:elajtech/features/patient/home/presentation/widgets/doctor_card.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/providers/registered_doctors_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Select Doctor for Video Consultation Screen - شاشة اختيار طبيب للاستشارة
class SelectDoctorForConsultationScreen extends ConsumerStatefulWidget {
  const SelectDoctorForConsultationScreen({super.key});

  @override
  ConsumerState<SelectDoctorForConsultationScreen> createState() =>
      _SelectDoctorForConsultationScreenState();
}

class _SelectDoctorForConsultationScreenState
    extends ConsumerState<SelectDoctorForConsultationScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _normalize(String value) {
    return value
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll('ال', '')
        .replaceAll(RegExp(r'ه$'), 'ة')
        .toLowerCase();
  }

  List<String> _doctorSearchableFields(UserModel doctor) {
    return <String>[
      ...(doctor.specializations ?? const <String>[]),
      if (doctor.specialty != null && doctor.specialty!.trim().isNotEmpty)
        doctor.specialty!,
      if (doctor.clinicType != null && doctor.clinicType!.trim().isNotEmpty)
        doctor.clinicType!,
    ];
  }

  List<UserModel> _filterDoctors(List<UserModel> doctors) {
    final videoDoctors = doctors.where((d) => d.consultationTypes?.contains('video') ?? false).toList();
    if (_searchQuery.trim().isEmpty) {
      return videoDoctors;
    }

    final query = _normalize(_searchQuery);
    return videoDoctors.where((doctor) {
      final name = _normalize(doctor.fullName);
      final searchableFields = _doctorSearchableFields(doctor);
      return name.contains(query) ||
          searchableFields.any((field) => _normalize(field).contains(query));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final doctorsAsync = ref.watch(doctorsListProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('اختر الطبيب للاستشارة')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
              },
              decoration: InputDecoration(
                hintText: 'ابحث عن طبيب بالاسم أو التخصص...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: _searchController.clear,
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          Expanded(
            child: doctorsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline, size: 64, color: AppColors.error),
                    const SizedBox(height: 16),
                    Text(
                      'حدث خطأ في تحميل الأطباء',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: () => ref.refresh(doctorsListProvider),
                      child: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              ),
              data: (doctors) {
                final displayedDoctors = _filterDoctors(doctors);
                
                return displayedDoctors.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.video_call,
                            size: 80,
                            color: AppColors.textSecondaryLight,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            doctors.isEmpty
                                ? 'لا يوجد أطباء متاحون للاستشارة'
                                : 'لا يوجد أطباء مطابقون لنتيجة البحث',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              color: AppColors.textSecondaryLight,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                padding: const EdgeInsets.all(24),
                itemCount: displayedDoctors.length,
                itemBuilder: (context, index) {
                  final doctor = displayedDoctors[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: InkWell(
                      onTap: () async {
                        final allowed = await ensureAuthenticated(
                          context,
                          ref,
                          reasonMessage:
                              'يرجى تسجيل الدخول أو إنشاء حساب لإتمام حجز الموعد',
                        );
                        if (!allowed || !context.mounted) return;

                        await Navigator.push<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (context) => BookAppointmentScreen(
                              doctor: doctor,
                              isVideoConsultation: true,
                            ),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: DoctorCard(doctor: doctor),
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
  }
}
