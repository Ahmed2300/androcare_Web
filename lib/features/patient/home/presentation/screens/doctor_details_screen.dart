import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/core/utils/timezone_helper.dart';
import 'package:elajtech/features/auth/presentation/helpers/guest_auth_guard.dart';
import 'package:elajtech/features/patient/appointments/presentation/screens/book_appointment_screen.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/widgets/custom_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DoctorDetailsScreen extends ConsumerWidget {
  const DoctorDetailsScreen({required this.doctor, super.key});
  final UserModel doctor;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    backgroundColor: AppleColors.scaffoldBg,
    body: CustomScrollView(
      slivers: [
        // App Bar with Image
        SliverAppBar(
          expandedHeight: 240,
          pinned: true,
          backgroundColor: AppleColors.heroBlue,
          flexibleSpace: FlexibleSpaceBar(
            background: Container(
              decoration: const BoxDecoration(gradient: AppleGradients.hero),
              child: Center(
                child: Column(
                  children: [
                    const SizedBox(height: 50),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: CircleAvatar(
                        radius: 50,
                        backgroundColor: Colors.white,
                        backgroundImage: doctor.profileImage != null && doctor.profileImage!.isNotEmpty
                            ? NetworkImage(doctor.profileImage!)
                            : null,
                        child: doctor.profileImage == null || doctor.profileImage!.isEmpty
                            ? const Icon(
                                Icons.person,
                                size: 50,
                                color: AppleColors.heroBlue,
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            title: Text(doctor.fullName),
            centerTitle: true,
          ),
        ),

        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Basic Info Card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppleColors.card,
                    borderRadius: BorderRadius.circular(AppleRadius.card),
                    border: Border.all(color: AppleColors.border),
                    boxShadow: AppleShadows.card(),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: AppleColors.accent.withValues(
                              alpha: 0.1,
                            ),
                            child: const Icon(
                              Icons.star,
                              color: AppColors.secondary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'التقييم العام',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppleColors.textTertiary,
                                ),
                              ),
                              Row(
                                children: [
                                  const Text(
                                    '4.8',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.star,
                                    size: 16,
                                    color: Colors.amber[700],
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const Spacer(),
                          Container(
                            height: 40,
                            width: 1,
                            color: AppleColors.border,
                          ),
                          const Spacer(),
                          // Experience
                          CircleAvatar(
                            backgroundColor: AppleColors.accent.withValues(
                              alpha: 0.1,
                            ),
                            child: const Icon(
                              Icons.work_outline,
                              color: AppleColors.accent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'الخبرة',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppleColors.textTertiary,
                                ),
                              ),
                              Text(
                                '${doctor.yearsOfExperience ?? 0} سنوات',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Biography
                const Text(
                  'نبذة عن الطبيب',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text(
                  doctor.biography ?? 'لا توجد نبذة متاحة',
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.6,
                    color: AppleColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),

                // Clinic Information
                if (doctor.clinicName != null ||
                    doctor.clinicAddress != null) ...[
                  const Text(
                    'معلومات العيادة',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppleColors.card,
                      borderRadius: BorderRadius.circular(AppleRadius.chip),
                      border: Border.all(color: AppleColors.border),
                    ),
                    child: Column(
                      children: [
                        if (doctor.clinicName != null)
                          Row(
                            children: [
                              const Icon(
                                Icons.local_hospital,
                                color: AppleColors.accent,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  doctor.clinicName!,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        if (doctor.clinicName != null &&
                            doctor.clinicAddress != null)
                          const Divider(height: 24, color: AppleColors.borderSoft),
                        if (doctor.clinicAddress != null)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.location_on,
                                color: AppleColors.textTertiary,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  doctor.clinicAddress!,
                                  style: const TextStyle(
                                    color: AppleColors.textSecondary,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],

                // Specializations
                if (doctor.specializations != null &&
                    doctor.specializations!.isNotEmpty) ...[
                  const Text(
                    'التخصصات',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: doctor.specializations!.map((spec) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppleColors.accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppleRadius.pill),
                          border: Border.all(
                            color: AppleColors.accent.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Text(
                          spec,
                          style: const TextStyle(
                            color: AppleColors.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),
                ],

                // Working Hours
                if (doctor.workingHours != null &&
                    doctor.workingHours!.isNotEmpty) ...[
                  const Text(
                    'مواعيد العمل',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...TimeZoneHelper.formatWorkingHoursForViewer(
                    workingHours: doctor.workingHours,
                    doctorTimezone: TimeZoneHelper.resolveUserTimezone(
                      timezone: doctor.timezone,
                      phoneNumber: doctor.phoneNumber,
                    ),
                  ).entries.map((entry) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.access_time,
                            size: 16,
                            color: AppleColors.textTertiary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${entry.key}: ',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              entry.value,
                              style: const TextStyle(color: AppleColors.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 24),
                ],

                // Consultation Types
                const Text(
                  'أنواع الاستشارات المتاحة',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (doctor.consultationTypes?.contains('clinic') ?? false)
                      const Expanded(
                        child: _ConsultationTypeCard(
                          icon: Icons.apartment,
                          title: 'في العيادة',
                          color: AppleColors.emerald,
                        ),
                      ),
                    if ((doctor.consultationTypes?.contains('clinic') ??
                            false) &&
                        (doctor.consultationTypes?.contains('video') ?? false))
                      const SizedBox(width: 12),
                    if (doctor.consultationTypes?.contains('video') ?? false)
                      const Expanded(
                        child: _ConsultationTypeCard(
                          icon: Icons.videocam,
                          title: 'استشارة فيديو',
                          color: AppleColors.sky,
                        ),
                      ),
                    if (doctor.consultationTypes == null ||
                        doctor.consultationTypes!.isEmpty)
                      const Expanded(
                        child: Text(
                          'غير محدد',
                          style: TextStyle(color: AppleColors.textTertiary),
                        ),
                      ),
                  ],
                ),

                const SizedBox(height: 32),

                // Book Appointment Button
                CustomButton(
                  text: 'حجز موعد',
                  onPressed: () async {
                    final allowed = await ensureAuthenticated(
                      context,
                      ref,
                      reasonMessage:
                          'يرجى تسجيل الدخول أو إنشاء حساب لإتمام حجز الموعد',
                    );
                    if (!allowed || !context.mounted) return;

                    final types = doctor.consultationTypes ?? [];
                    final hasVideo = types.contains('video');
                    final hasClinic = types.contains('clinic');

                    if (hasVideo && hasClinic) {
                      // Show selection dialog
                      await showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('اختر نوع الاستشارة'),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ListTile(
                                leading: const Icon(
                                  Icons.videocam,
                                  color: AppleColors.sky,
                                ),
                                title: const Text('استشارة فيديو'),
                                onTap: () async {
                                  Navigator.pop(context);
                                  await Navigator.push<void>(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (context) =>
                                          BookAppointmentScreen(
                                            doctor: doctor,
                                            isVideoConsultation: true,
                                          ),
                                    ),
                                  );
                                },
                              ),
                              ListTile(
                                leading: const Icon(
                                  Icons.apartment,
                                  color: AppleColors.emerald,
                                ),
                                title: const Text('زيارة عيادة'),
                                onTap: () async {
                                  Navigator.pop(context);
                                  await Navigator.push<void>(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (context) =>
                                          BookAppointmentScreen(
                                            doctor: doctor,
                                            isVideoConsultation: false,
                                          ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    } else if (hasVideo) {
                      await Navigator.push<void>(
                        context,
                        MaterialPageRoute<void>(
                          builder: (context) => BookAppointmentScreen(
                            doctor: doctor,
                            isVideoConsultation: true,
                          ),
                        ),
                      );
                    } else if (hasClinic) {
                      await Navigator.push<void>(
                        context,
                        MaterialPageRoute<void>(
                          builder: (context) => BookAppointmentScreen(
                            doctor: doctor,
                            isVideoConsultation: false,
                          ),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('هذا الطبيب غير متاح لحجز المواعيد حالياً'),
                          backgroundColor: AppleColors.danger,
                        ),
                      );
                    }
                  },
                  icon: Icons.calendar_today,
                ),
                const SizedBox(
                  height: 150,
                ), // مساحة آمنة للشريط السفلي (80px height + padding)
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _ConsultationTypeCard extends StatelessWidget {
  const _ConsultationTypeCard({
    required this.icon,
    required this.title,
    required this.color,
  });
  final IconData icon;
  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: color.withValues(alpha: 0.2)),
    ),
    child: Column(
      children: [
        Icon(icon, color: color, size: 32),
        const SizedBox(height: 8),
        Text(
          title,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}
