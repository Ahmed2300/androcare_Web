import 'package:elajtech/core/theme/apple_design.dart';
import 'package:flutter/material.dart';

/// ترويسة قسم Apple Clean: عنوان + شارة عدد اختيارية + رابط "عرض الكل" اختياري.
/// منقولة حرفياً من صف ترويسة "مواعيد اليوم" في لوحة الطبيب.
class AppleSectionHeader extends StatelessWidget {
  const AppleSectionHeader({
    required this.title,
    super.key,
    this.count,
    this.viewAllLabel = 'عرض الكل',
    this.onViewAll,
  });

  final String title;
  final int? count;
  final String viewAllLabel;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.3,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: AppleColors.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppleRadius.chip),
                ),
                child: Text(
                  '$count',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppleColors.accent,
                  ),
                ),
              ),
            ],
          ],
        ),
        if (onViewAll != null)
          InkWell(
            onTap: onViewAll,
            borderRadius: BorderRadius.circular(AppleRadius.chip),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  Text(
                    viewAllLabel,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppleColors.accent,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 12,
                    color: AppleColors.accent,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
