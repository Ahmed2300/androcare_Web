import 'dart:async';
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/features/appointments/presentation/screens/doctor_appointments_screen.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/notifications/domain/repositories/notification_repository.dart';
import 'package:elajtech/features/patient/navigation/presentation/helpers/patient_navigation_helper.dart';
import 'package:elajtech/shared/models/notification_model.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:intl/intl.dart';

/// Notification Card Widget - بطاقة الإشعار
class NotificationCard extends ConsumerWidget {
  const NotificationCard({required this.notification, super.key});
  final NotificationModel notification;

  IconData _getIconForType(NotificationType type) {
    switch (type) {
      case NotificationType.appointment:
        return Icons.calendar_today;
      case NotificationType.consultation:
        return Icons.videocam;
      case NotificationType.prescription:
        return Icons.medication;
      case NotificationType.reminder:
        return Icons.alarm;
      case NotificationType.general:
        return Icons.info;
    }
  }

  Color _getColorForType(NotificationType type) {
    switch (type) {
      case NotificationType.appointment:
        return AppColors.primary;
      case NotificationType.consultation:
        return AppColors.info;
      case NotificationType.prescription:
        return AppColors.success;
      case NotificationType.reminder:
        return AppColors.warning;
      case NotificationType.general:
        return AppColors.textSecondaryLight;
    }
  }

  String _getTimeAgo(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays > 0) {
      return 'منذ ${difference.inDays} ${difference.inDays == 1 ? 'يوم' : 'أيام'}';
    } else if (difference.inHours > 0) {
      return 'منذ ${difference.inHours} ${difference.inHours == 1 ? 'ساعة' : 'ساعات'}';
    } else if (difference.inMinutes > 0) {
      return 'منذ ${difference.inMinutes} ${difference.inMinutes == 1 ? 'دقيقة' : 'دقائق'}';
    } else {
      return 'الآن';
    }
  }

  String _formatDateTime(DateTime dateTime) {
    try {
      return DateFormat('dd/MM/yyyy hh:mm a', 'ar').format(dateTime);
    } on Object catch (_) {
      try {
        return DateFormat('dd/MM/yyyy hh:mm a').format(dateTime);
      } on Object catch (_) {
        return '${dateTime.day}/${dateTime.month}/${dateTime.year}';
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = _getColorForType(notification.type);

    return InkWell(
      onTap: () {
        final authState = ref.read(authProvider);
        final user = authState.user;

        // Mark as read in Firestore
        if (!notification.isRead) {
          unawaited(
            GetIt.I<NotificationRepository>().markNotificationAsRead(
              notification.id,
            ),
          );
        }

        if (user == null) return;

        if (user.userType == UserType.patient) {
          switch (notification.type) {
            case NotificationType.appointment:
            case NotificationType.consultation:
            case NotificationType.reminder:
              unawaited(PatientNavigationHelper.openAppointments(context));
            case NotificationType.prescription:
              unawaited(
                PatientNavigationHelper.openMedicalRecords(
                  context,
                  initialIndex: 1, // Prescriptions tab
                ),
              );
            case NotificationType.general:
              final data = notification.data;
              if (data != null &&
                  (data.containsKey('patientPackageId') ||
                      data.containsKey('packageId') ||
                      data['type'] == 'package_document')) {
                unawaited(PatientNavigationHelper.openMyPackages(context));
              } else {
                unawaited(
                  PatientNavigationHelper.openMedicalRecords(
                    context,
                  ),
                );
              }
          }
        } else if (user.userType == UserType.doctor) {
          switch (notification.type) {
            case NotificationType.appointment:
            case NotificationType.consultation:
            case NotificationType.reminder:
              unawaited(
                Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const DoctorAppointmentsScreen(),
                  ),
                ),
              );
            case NotificationType.prescription:
            case NotificationType.general:
              // Do nothing
          }
        }
      },
      borderRadius: BorderRadius.circular(AppleRadius.listCard),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: notification.isRead
              ? AppleColors.card
              : color.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(AppleRadius.listCard),
          border: Border.all(
            color: notification.isRead
                ? AppleColors.border
                : AppleColors.accent.withValues(alpha: 0.35),
            width: notification.isRead ? 1 : 1.5,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Icon
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _getIconForType(notification.type),
                color: color,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),

            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title & Time
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          notification.title,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (!notification.isRead)
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Body
                  Text(
                    notification.body,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondaryLight,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Time Ago
                  Text(
                    '${_formatDateTime(notification.createdAt)} • ${_getTimeAgo(notification.createdAt)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondaryLight,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
