import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/constants/currency_constants.dart';
import 'package:flutter/material.dart';

/// ويدجت نافذة نجاح عملية الدفع والحجز بتصميم عصري وراقٍ
///
/// **English**: Premium custom dialog shown on successful appointment booking and payment.
class PaymentSuccessDialog extends StatelessWidget {
  const PaymentSuccessDialog({
    required this.doctorName,
    required this.fee,
    required this.invoiceId,
    required this.onGoToAppointments,
    required this.onGoToHome,
    this.currency,
    super.key,
  });

  final String doctorName;
  final double fee;
  final String invoiceId;
  final VoidCallback onGoToAppointments;
  final VoidCallback onGoToHome;
  final String? currency;

  @override
  Widget build(BuildContext context) {
    final isBypassed = fee <= 0 ||
        invoiceId == 'REVIEWER_MODE_BYPASS' ||
        invoiceId == 'FREE_CONSULTATION';

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      elevation: 10,
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Premium Success Icon Badge ──
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.success.withValues(alpha: 0.12),
                ),
                child: Center(
                  child: Container(
                    width: 58,
                    height: 58,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [AppColors.success, Color(0xFF10B981)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x3D10B981),
                          blurRadius: 10,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.check,
                      size: 32,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // ── Dialog Title ──
              Text(
                'تم تأكيد الحجز بنجاح!',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0F172A),
                      fontSize: 20,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),

              // ── Subtitle ──
              Text(
                isBypassed
                    ? 'تم تأكيد موعدك بنجاح مع الطبيب.'
                    : 'لقد استلمنا دفعتك وتم تأكيد موعدك بنجاح مع الطبيب.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondaryLight,
                      height: 1.4,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),

              // ── Appointment Summary Details Card ──
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.borderLight),
                ),
                child: Column(
                  children: [
                    _buildDetailRow(context, 'الطبيب المعالج:', 'د. $doctorName'),
                    if (!isBypassed) ...[
                      const Divider(height: 16, color: AppColors.borderLight),
                      _buildDetailRow(context, 'المبلغ المدفوع:', '$fee ${CurrencyConstants.labelFor(currency)}'),
                      const Divider(height: 16, color: AppColors.borderLight),
                      _buildDetailRow(context, 'رقم الفاتورة:', invoiceId),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // ── Action Buttons ──
              // Primary Button: Go to Appointments
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: onGoToAppointments,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 1.5,
                  ),
                  child: const Text(
                    'عرض مواعيدي',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Secondary Button: Go to Home
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  onPressed: onGoToHome,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.primary, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'العودة للرئيسية',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(BuildContext context, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondaryLight,
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF0F172A),
                  fontWeight: FontWeight.bold,
                ),
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ),
      ],
    );
  }
}
