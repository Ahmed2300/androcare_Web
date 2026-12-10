import 'package:animate_do/animate_do.dart';
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/features/admin/analytics/domain/entities/admin_alert.dart';
import 'package:elajtech/features/admin/analytics/domain/entities/date_range.dart';
import 'package:elajtech/features/admin/analytics/presentation/providers/alerts_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

/// # AdminAlertsWidget
/// 
/// ## English Technical Description
/// A dashboard widget that displays smart alerts for administrative analytics.
/// It displays alerts of different categories (performance, activity, financial)
/// and provides action triggers to mark alerts as read/acknowledged.
/// Features a modern card design, customized skeletal loading states, and 
/// smooth fade-in entry animations to prevent cumulative layout shift (CLS).
/// 
/// ### Example Usage:
/// ```dart
/// const AdminAlertsWidget()
/// ```
/// 
/// ## الوصف الفني باللغة العربية
/// ودجت لوحة التحكم التي تعرض التنبيهات الذكية للتحليلات الإدارية.
/// تعرض التنبيهات من فئات مختلفة (الأداء، النشاط، المالي) وتوفر أزرار إجراءات
/// لتعيين التنبيهات كمقروءة/مُطلَع عليها. تتميز بتصميم بطاقات حديث، حالات تحميل
/// هيكلية مخصصة، وحركات ظهور سلسة لمنع التغيير المفاجئ في التخطيط (CLS).
/// 
/// ### مثال الاستخدام:
/// ```dart
/// const AdminAlertsWidget()
/// ```
class AdminAlertsWidget extends ConsumerWidget {
  /// Creates an instance of [AdminAlertsWidget].
  const AdminAlertsWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(alertsProvider);
    final notifier = ref.read(alertsProvider.notifier);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header Row
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.notifications_active_outlined,
                          color: AppColors.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'التنبيهات الذكية',
                        style: GoogleFonts.cairo(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimaryLight,
                        ),
                      ),
                      if (state.unreadCount > 0) ...[
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.error.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            state.unreadCount.toString(),
                            style: GoogleFonts.cairo(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.error,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: state.isLoading ? null : notifier.load,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        Icons.refresh_rounded,
                        color: state.isLoading ? Colors.grey : AppColors.primary,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (state.hasStaleData)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'قد لا تكون البيانات محدثة',
                      style: GoogleFonts.cairo(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.warning,
                      ),
                    ),
                  ],
                ),
              ),
            if (state.isLoading)
              const _SkeletalAlertLoader()
            else if (state.error != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  state.error!,
                  style: GoogleFonts.cairo(
                    fontSize: 14,
                    color: AppColors.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            else if (state.alerts.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.notifications_off_outlined,
                        size: 48,
                        color: Colors.grey.shade400,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'لا توجد تنبيهات نشطة حالياً',
                        style: GoogleFonts.cairo(
                          fontSize: 14,
                          color: Colors.grey.shade600,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...state.alerts.asMap().entries.map(
                (entry) {
                  final index = entry.key;
                  final alert = entry.value;
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: index == state.alerts.length - 1 ? 0 : 12,
                    ),
                    child: FadeInDown(
                      duration: const Duration(milliseconds: 300),
                      delay: Duration(milliseconds: index * 50),
                      child: _AlertCard(
                        alert: alert,
                        onAcknowledge: () => notifier.acknowledge(alert.id),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// # _AlertCard
/// 
/// ## English Technical Description
/// A private custom card widget representing a single administrative alert.
/// Features stylized badges, comparative metric bars, and an mark-as-read trigger.
/// 
/// ## الوصف الفني باللغة العربية
/// ودجت بطاقة مخصصة تعرض تفاصيل تنبيه إداري فردي.
/// تتميز بشارات ملونة، شريط مقارنة للمؤشرات الرقمية، وزر تأكيد القراءة.
class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.alert, required this.onAcknowledge});

  final AdminAlert alert;
  final VoidCallback onAcknowledge;

  @override
  Widget build(BuildContext context) {
    final themeData = _themeForType(alert.type);

    return Container(
      decoration: BoxDecoration(
        color: alert.isRead ? Colors.white : themeData.accentColor.withValues(alpha: 0.015),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: alert.isRead 
              ? Colors.grey.withValues(alpha: 0.12) 
              : themeData.accentColor.withValues(alpha: 0.2),
          width: alert.isRead ? 1 : 1.5,
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row: Type Badge + Time
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: themeData.backgroundColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      themeData.icon,
                      size: 14,
                      color: themeData.accentColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      themeData.label,
                      style: GoogleFonts.cairo(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: themeData.accentColor,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                _formatRelativeTime(alert.createdAt),
                style: GoogleFonts.cairo(
                  fontSize: 12,
                  color: Colors.grey.shade500,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Title & Message
          Text(
            alert.title,
            style: GoogleFonts.cairo(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            alert.message,
            style: GoogleFonts.cairo(
              fontSize: 13,
              color: Colors.grey.shade700,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),

          // Doctor Info Row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.person_outline_rounded,
                  size: 14,
                  color: Colors.grey.shade600,
                ),
                const SizedBox(width: 6),
                Text(
                  alert.doctorName,
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Comparison Metrics Panel
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade100),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'القيمة الحالية',
                        style: GoogleFonts.cairo(
                          fontSize: 10,
                          color: Colors.grey.shade500,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        alert.triggerValue,
                        style: GoogleFonts.cairo(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: themeData.accentColor,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 24,
                  width: 1,
                  color: Colors.grey.shade200,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'الحد المسموح',
                        style: GoogleFonts.cairo(
                          fontSize: 10,
                          color: Colors.grey.shade500,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        alert.threshold,
                        style: GoogleFonts.cairo(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Acknowledge Button / Status
          Align(
            alignment: Alignment.centerLeft,
            child: alert.isRead
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 14,
                          color: Colors.green,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'تم الاطلاع',
                          style: GoogleFonts.cairo(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.green.shade800,
                          ),
                        ),
                      ],
                    ),
                  )
                : OutlinedButton.icon(
                    onPressed: onAcknowledge,
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                    label: const Text('تم القراءة'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(
                        color: AppColors.primary,
                        width: 1.2,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      textStyle: GoogleFonts.cairo(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  _AlertThemeData _themeForType(AlertType type) {
    switch (type) {
      case AlertType.performance:
        return const _AlertThemeData(
          label: 'أداء',
          icon: Icons.trending_down_rounded,
          backgroundColor: Color(0xFFFFEBEE),
          accentColor: Color(0xFFD32F2F),
        );
      case AlertType.activity:
        return const _AlertThemeData(
          label: 'نشاط',
          icon: Icons.hourglass_empty_rounded,
          backgroundColor: Color(0xFFFFF3E0),
          accentColor: Color(0xFFE65100),
        );
      case AlertType.financial:
        return const _AlertThemeData(
          label: 'مالي',
          icon: Icons.payments_outlined,
          backgroundColor: Color(0xFFE8F5E9),
          accentColor: Color(0xFF2E7D32),
        );
    }
  }

  String _formatRelativeTime(DateTime dateTime) {
    final difference = DateTime.now().difference(dateTime);
    if (difference.inDays > 365) {
      return 'منذ أكثر من سنة';
    } else if (difference.inDays > 30) {
      final months = (difference.inDays / 30).floor();
      if (months == 1) return 'منذ شهر';
      if (months == 2) return 'منذ شهرين';
      if (months >= 3 && months <= 10) return 'منذ $months أشهر';
      return 'منذ $months شهراً';
    } else if (difference.inDays > 0) {
      final days = difference.inDays;
      if (days == 1) return 'منذ يوم';
      if (days == 2) return 'منذ يومين';
      if (days >= 3 && days <= 10) return 'منذ $days أيام';
      return 'منذ $days يوماً';
    } else if (difference.inHours > 0) {
      final hours = difference.inHours;
      if (hours == 1) return 'منذ ساعة';
      if (hours == 2) return 'منذ ساعتين';
      if (hours >= 3 && hours <= 10) return 'منذ $hours ساعات';
      return 'منذ $hours ساعة';
    } else if (difference.inMinutes > 0) {
      final minutes = difference.inMinutes;
      if (minutes == 1) return 'منذ دقيقة';
      if (minutes == 2) return 'منذ دقيقتين';
      if (minutes >= 3 && minutes <= 10) return 'منذ $minutes دقائق';
      return 'منذ $minutes دقيقة';
    } else {
      return 'الآن';
    }
  }
}

class _AlertThemeData {
  const _AlertThemeData({
    required this.label,
    required this.icon,
    required this.backgroundColor,
    required this.accentColor,
  });

  final String label;
  final IconData icon;
  final Color backgroundColor;
  final Color accentColor;
}

/// # _SkeletalAlertLoader
/// 
/// ## English Technical Description
/// A private stateful widget that displays a beautiful pulsing placeholder 
/// animation when alerts data is loading, preventing layout shifts.
/// 
/// ## الوصف الفني باللغة العربية
/// ودجت حالة خاصة تعرض حركة تحميل هيكلية ناعمة ونابضة أثناء جلب بيانات التنبيهات،
/// لمنع حدوث أي تغييرات مفاجئة في تخطيط الصفحة.
class _SkeletalAlertLoader extends StatefulWidget {
  const _SkeletalAlertLoader();

  @override
  State<_SkeletalAlertLoader> createState() => _SkeletalAlertLoaderState();
}

class _SkeletalAlertLoaderState extends State<_SkeletalAlertLoader>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.4, end: 0.85).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Opacity(
          opacity: _animation.value,
          child: child,
        );
      },
      child: Column(
        children: List.generate(
          1,
          (index) => Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 70,
                      height: 22,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    Container(
                      width: 80,
                      height: 14,
                      color: Colors.grey.shade200,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  width: 140,
                  height: 16,
                  color: Colors.grey.shade200,
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  height: 14,
                  color: Colors.grey.shade200,
                ),
                const SizedBox(height: 12),
                Container(
                  width: 90,
                  height: 24,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
