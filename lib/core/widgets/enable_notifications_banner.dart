import 'package:elajtech/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// بانر «تفعيل الإشعارات» — يظهر على الويب فقط للمستخدم الذي لم يمنح الصلاحية
/// ولم يرفض البانر. الإخفاء الدائم يتم من شاشة الإشعارات (بطاقة الإعدادات).
class EnableNotificationsBanner extends StatelessWidget {
  const EnableNotificationsBanner({
    required this.onEnable,
    required this.onDismiss,
    super.key,
    this.busy = false,
    this.title,
    this.subtitle,
  });

  final VoidCallback onEnable;
  final VoidCallback onDismiss;
  final bool busy;

  /// نص العنوان — القيمة الافتراضية نص المريض الحالي.
  final String? title;

  /// نص فرعي اختياري (سطر ثانٍ) — يُعرض فقط عند تمريره.
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.notifications_active,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title ??
                            'فعّل الإشعارات لتصلك تذكيرات مواعيدك ونتائجك الطبية',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: 'إخفاء',
                  onPressed: busy ? null : onDismiss,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: busy ? null : onDismiss,
                  child: const Text('لاحقاً'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: busy ? null : onEnable,
                  icon: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.notifications_on, size: 18),
                  label: const Text('تفعيل الإشعارات'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
