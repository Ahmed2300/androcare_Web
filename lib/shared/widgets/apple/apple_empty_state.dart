import 'package:elajtech/core/theme/apple_design.dart';
import 'package:flutter/material.dart';

/// بطاقة حالة فارغة Apple Clean بأيقونة دائرية متدرجة وزر إجراء اختياري.
/// منقولة حرفياً من `_AppleEmptyStateCard` في لوحة الطبيب.
class AppleEmptyState extends StatelessWidget {
  const AppleEmptyState({
    required this.icon,
    required this.title,
    required this.message,
    super.key,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDarkMode ? AppleColors.darkCard : AppleColors.card;
    final borderColor =
        isDarkMode ? Colors.white.withValues(alpha: 0.08) : AppleColors.border;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppleRadius.hero),
        border: Border.all(color: borderColor),
        boxShadow: isDarkMode ? const [] : AppleShadows.emptyState(),
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  AppleColors.sky.withValues(alpha: 0.15),
                  const Color(0xFF38BDF8).withValues(alpha: 0.08),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Icon(icon, size: 34, color: AppleColors.sky),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDarkMode ? Colors.white : AppleColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDarkMode ? Colors.white60 : AppleColors.textTertiary,
              height: 1.4,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.calendar_month_rounded, size: 16),
              label: Text(
                actionLabel!,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleColors.accent,
                foregroundColor: Colors.white,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppleRadius.pill),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
