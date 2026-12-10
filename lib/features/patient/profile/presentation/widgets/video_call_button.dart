import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:url_launcher/url_launcher.dart';

/// Video Call Button Widget with Real-time Firestore Updates
///
/// Uses StreamBuilder to watch meetingLink changes in Firestore.
/// Shows disabled button "بانتظار بدء الطبيب للمكالمة" when pending.
/// Switches to active button automatically when Agora data is available.
class VideoCallButton extends StatelessWidget {
  const VideoCallButton({required this.appointment, super.key});

  final AppointmentModel appointment;

  bool _isValidMeetingLink(String? link) {
    if (link == null || link.isEmpty) return false;
    if (link == 'pending') return false;
    return link.startsWith('http://') || link.startsWith('https://');
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<DocumentSnapshot>(
    stream: GetIt.instance<FirebaseFirestore>()
        .collection('appointments')
        .doc(appointment.id)
        .snapshots(),
    builder: (context, snapshot) {
      var meetingLink = appointment.meetingLink;

      if (snapshot.hasData && snapshot.data!.exists) {
        final data = snapshot.data!.data() as Map<String, dynamic>?;
        meetingLink = data?['meetingLink'] as String?;
      }

      final isReady = _isValidMeetingLink(meetingLink);

      return SizedBox(
        width: double.infinity,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: isReady
              ? OutlinedButton.icon(
                  key: const ValueKey('active'),
                  onPressed: () async {
                    final url = Uri.parse(meetingLink!);
                    if (await canLaunchUrl(url)) {
                      await launchUrl(
                        url,
                        mode: LaunchMode.externalApplication,
                      );
                    } else {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'تعذر فتح الرابط، تأكد من بيانات المكالمة',
                            ),
                            backgroundColor: AppColors.warning,
                          ),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.videocam, size: 18),
                  label: const Text('الانضمام للاجتماع'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.success,
                    side: const BorderSide(color: AppColors.success),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                )
              : OutlinedButton.icon(
                  key: const ValueKey('pending'),
                  onPressed: null,
                  icon: const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.textSecondaryLight,
                    ),
                  ),
                  label: const Text('بانتظار بدء الطبيب للمكالمة'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textSecondaryLight,
                    side: const BorderSide(color: AppColors.borderLight),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
        ),
      );
    },
  );
}
