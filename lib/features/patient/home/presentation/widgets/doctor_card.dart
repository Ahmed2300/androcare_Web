import 'package:elajtech/shared/widgets/app_network_image.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/features/patient/home/presentation/screens/doctor_details_screen.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter/material.dart';

/// Doctor Card Widget - بطاقة الطبيب
class DoctorCard extends StatelessWidget {
  const DoctorCard({required this.doctor, super.key});
  final UserModel doctor;

  @override
  Widget build(BuildContext context) {
    // Helper helpers
    final isAvailableForVideo =
        doctor.consultationTypes?.contains('video') ?? false;
    final isAvailableInClinic =
        doctor.consultationTypes?.contains('clinic') ?? false;
    final specializationsFormatted =
        doctor.specializations?.join('، ') ?? 'عام';
    final yearsOfExperience = doctor.yearsOfExperience ?? 0;

    return InkWell(
      onTap: () async {
        await Navigator.push<void>(
          context,
          MaterialPageRoute<void>(
            builder: (context) => DoctorDetailsScreen(doctor: doctor),
          ),
        );
      },
      borderRadius: BorderRadius.circular(AppleRadius.listCard),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppleColors.card,
          borderRadius: BorderRadius.circular(AppleRadius.listCard),
          border: Border.all(color: AppleColors.border),
          boxShadow: AppleShadows.listCard(),
        ),
        child: Row(
          children: [
            // Doctor Image
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppleColors.accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppleRadius.badge),
              ),
              child: doctor.profileImage != null && doctor.profileImage!.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(AppleRadius.badge),
                      child: AppNetworkImage(
                        imageUrl: doctor.profileImage!,
                        fit: BoxFit.cover,
                        width: 80,
                        height: 80,
                        placeholder: const Icon(
                          Icons.person,
                          size: 40,
                          color: AppleColors.accent,
                        ),
                        errorWidget: const Icon(
                          Icons.person,
                          size: 40,
                          color: AppleColors.accent,
                        ),
                      ),
                    )
                  : const Icon(
                      Icons.person,
                      size: 40,
                      color: AppleColors.accent,
                    ),
            ),
            const SizedBox(width: 16),

            // Doctor Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Name
                  Text(
                    doctor.fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),

                  // Specialization
                  Text(
                    specializationsFormatted,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppleColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Experience & Rating
                  Row(
                    children: [
                      // Experience
                      const Icon(
                        Icons.work_outline,
                        size: 16,
                        color: AppleColors.textTertiary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '$yearsOfExperience سنة خبرة',
                          style: Theme.of(context).textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 16),

                      // Rating (Mocked for now as per design)
                      const Icon(Icons.star, size: 16, color: Colors.amber),
                      const SizedBox(width: 4),
                      Text(
                        '4.8 (120)',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Availability Badges
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (isAvailableForVideo)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppleColors.skyBg,
                            borderRadius:
                                BorderRadius.circular(AppleRadius.chip),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.videocam,
                                size: 12,
                                color: AppleColors.sky,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'فيديو',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: AppleColors.sky,
                                      fontSize: 10,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      if (isAvailableInClinic)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppleColors.emeraldBg,
                            borderRadius:
                                BorderRadius.circular(AppleRadius.chip),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.local_hospital,
                                size: 12,
                                color: AppleColors.emerald,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'عيادة',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: AppleColors.emerald,
                                      fontSize: 10,
                                    ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            // Arrow Icon
            const Icon(
              Icons.arrow_forward_ios,
              size: 16,
              color: AppleColors.textHint,
            ),
          ],
        ),
      ),
    );
  }
}
