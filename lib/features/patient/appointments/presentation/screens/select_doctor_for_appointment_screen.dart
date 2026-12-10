import 'dart:async';

import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/services/assessment_referral_tracking_service.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/features/auth/presentation/helpers/guest_auth_guard.dart';
import 'package:elajtech/features/patient/appointments/presentation/screens/book_appointment_screen.dart';
import 'package:elajtech/features/patient/home/presentation/widgets/doctor_card.dart';
import 'package:elajtech/features/patient/self_assessment/data/models/quiz_models.dart';
import 'package:elajtech/shared/constants/clinic_types.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/providers/registered_doctors_provider.dart';
import 'package:elajtech/shared/widgets/apple/apple_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Select Doctor for Appointment Screen - شاشة اختيار طبيب للحجز
class SelectDoctorForAppointmentScreen extends ConsumerStatefulWidget {
  const SelectDoctorForAppointmentScreen({
    super.key,
    this.title,
    this.specializationHints = const [],
    this.referralContext,
  });

  final String? title;
  final List<String> specializationHints;
  final AssessmentReferralContext? referralContext;

  @override
  ConsumerState<SelectDoctorForAppointmentScreen> createState() =>
      _SelectDoctorForAppointmentScreenState();
}

class _SelectDoctorForAppointmentScreenState
    extends ConsumerState<SelectDoctorForAppointmentScreen> {
  bool _showAllDoctorsFallback = false;
  late final AssessmentReferralTrackingService _trackingService;
  bool _didAdvance = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _trackingService = AssessmentReferralTrackingService.maybeCreate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final referralContext = widget.referralContext;
      if (referralContext == null) {
        return;
      }

      unawaited(
        _trackingService.logEvent(
          context: referralContext,
          eventName: 'doctor_selection_viewed',
          stage: 'doctor_selection',
        ),
      );
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    final referralContext = widget.referralContext;
    if (referralContext != null && !_didAdvance) {
      unawaited(
        _trackingService.logEvent(
          context: referralContext,
          eventName: 'referral_abandoned',
          stage: 'doctor_selection',
          status: 'abandoned',
        ),
      );
    }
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
      if (doctor.clinicType != null && ClinicTypes.isValid(doctor.clinicType))
        ClinicTypes.arabicLabel(doctor.clinicType!),
      if (doctor.clinicType != null && ClinicTypes.isValid(doctor.clinicType))
        ClinicTypes.englishLabel(doctor.clinicType!),
    ];
  }

  bool _matchesReferralTarget(UserModel doctor) {
    if (widget.referralContext?.referralTargetKey !=
        AssessmentReferralContext.maleFertilityInfertilityProstateTargetKey) {
      return false;
    }

    if (doctor.clinicType == ClinicTypes.andrologyInfertilityProstate) {
      return true;
    }

    const targetFields = <String>[
      'طب الذكورة',
      'تأخر الإنجاب والعقم لدى الرجال',
      'تأخر الإنجاب',
      'العقم',
      'صحة البروستات',
      'البروستات',
      'عيادة الذكورة والعقم والبروستات',
      'andrology',
      'infertility',
      'prostate',
    ];

    final normalizedTargets = targetFields.map(_normalize).toList();
    return _doctorSearchableFields(
      doctor,
    ).map(_normalize).any((field) => normalizedTargets.any(field.contains));
  }

  List<UserModel> _filterDoctors(List<UserModel> doctors) {
    // Only show doctors who support at least one consultation type
    List<UserModel> filtered = doctors.where((d) {
      final types = d.consultationTypes ?? [];
      return types.contains('video') || types.contains('clinic');
    }).toList();

    if (!_showAllDoctorsFallback) {
      if (widget.referralContext?.referralTargetKey ==
          AssessmentReferralContext.maleFertilityInfertilityProstateTargetKey) {
        filtered = filtered.where(_matchesReferralTarget).toList();
      } else if (widget.specializationHints.isNotEmpty) {
        final normalizedHints = widget.specializationHints.map(_normalize).toList();
        filtered = filtered.where((doctor) {
          final searchableFields = _doctorSearchableFields(doctor);
          return searchableFields.any((field) {
            final normalizedField = _normalize(field);
            return normalizedHints.any(normalizedField.contains);
          });
        }).toList();
      }
    }

    if (_searchQuery.trim().isNotEmpty) {
      final query = _normalize(_searchQuery);
      filtered = filtered.where((doctor) {
        final name = _normalize(doctor.fullName);
        final searchableFields = _doctorSearchableFields(doctor);
        return name.contains(query) ||
            searchableFields.any((field) => _normalize(field).contains(query));
      }).toList();
    }

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final doctorsAsync = ref.watch(doctorsListProvider);

    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? 'اختر الطبيب')),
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
                  borderRadius: BorderRadius.circular(AppleRadius.chip),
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
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: AppleEmptyState(
                      icon: Icons.person_search,
                      title: doctors.isEmpty
                          ? 'لا يوجد أطباء مسجلين حالياً'
                          : 'لا يوجد أطباء مطابقون لهذا التخصص حالياً',
                      message: doctors.isEmpty
                          ? 'انتظر حتى يتم تسجيل أطباء جدد'
                          : 'يمكنك المحاولة لاحقاً أو عرض جميع الأطباء المتاحين.',
                      actionLabel:
                          doctors.isNotEmpty && !_showAllDoctorsFallback
                              ? 'عرض جميع الأطباء المتاحين'
                              : null,
                      onAction: doctors.isNotEmpty && !_showAllDoctorsFallback
                          ? () {
                              setState(() {
                                _showAllDoctorsFallback = true;
                              });
                            }
                          : null,
                    ),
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

                          final navigator = Navigator.of(context);
                          final referralContext = widget.referralContext;
                          if (referralContext != null) {
                            _didAdvance = true;
                            await _trackingService.logEvent(
                              context: referralContext,
                              eventName: 'doctor_selected',
                              stage: 'doctor_selection',
                              metadata: {
                                'doctorId': doctor.id,
                                'doctorName': doctor.fullName,
                              },
                            );
                          }
                          if (!context.mounted) {
                            return;
                          }

                          final types = doctor.consultationTypes ?? [];
                          final hasVideo = types.contains('video');
                          final hasClinic = types.contains('clinic');

                          if (hasVideo && hasClinic) {
                            if (!context.mounted) return;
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
                                        color: AppColors.secondary,
                                      ),
                                      title: const Text('استشارة فيديو'),
                                      onTap: () async {
                                        Navigator.pop(context);
                                        await navigator.push<void>(
                                          MaterialPageRoute<void>(
                                            builder: (context) => BookAppointmentScreen(
                                              doctor: doctor,
                                              isVideoConsultation: true,
                                              referralContext: widget.referralContext,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                    ListTile(
                                      leading: const Icon(
                                        Icons.apartment,
                                        color: AppColors.primary,
                                      ),
                                      title: const Text('زيارة عيادة'),
                                      onTap: () async {
                                        Navigator.pop(context);
                                        await navigator.push<void>(
                                          MaterialPageRoute<void>(
                                            builder: (context) => BookAppointmentScreen(
                                              doctor: doctor,
                                              isVideoConsultation: false,
                                              referralContext: widget.referralContext,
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
                            await navigator.push<void>(
                              MaterialPageRoute<void>(
                                builder: (context) => BookAppointmentScreen(
                                  doctor: doctor,
                                  isVideoConsultation: true,
                                  referralContext: widget.referralContext,
                                ),
                              ),
                            );
                          } else if (hasClinic) {
                            await navigator.push<void>(
                              MaterialPageRoute<void>(
                                builder: (context) => BookAppointmentScreen(
                                  doctor: doctor,
                                  isVideoConsultation: false,
                                  referralContext: widget.referralContext,
                                ),
                              ),
                            );
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('هذا الطبيب غير متاح لحجز المواعيد حالياً'),
                                backgroundColor: AppColors.error,
                              ),
                            );
                          }
                        },
                        borderRadius:
                            BorderRadius.circular(AppleRadius.listCard),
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
