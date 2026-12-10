import 'package:elajtech/core/theme/apple_design.dart';
import 'package:flutter/material.dart';

/// بطاقة قائمة Apple Clean: دائرة صورة رمزية + عنوان + سطر وصفي/تعريفي + عنصر زائدة.
/// منقولة حرفياً من `_AppleAppointmentCard` في لوحة الطبيب مع تعميم المحتوى.
///
/// `metaIconColor` معامل إضافي عن الواجهة المرجعية الأصلية في الخطة: بطاقة
/// موعد الطبيب تلوّن أيقونة النوع (فيديو/عيادة) شرطياً بلهجة مختلفة، وهذا
/// اللون لا يمكن حمله داخل `IconData` — إضافته هي الالتفاف الصغير الذي
/// تسمح به الخطة (Step 4) للحفاظ على التطابق البصري الحرفي.
class AppleListCard extends StatelessWidget {
  const AppleListCard({
    required this.avatar,
    required this.title,
    super.key,
    this.subtitle,
    this.metaIcon,
    this.metaText,
    this.metaIconColor = AppleColors.textTertiary,
    this.trailing,
    this.onTap,
    this.avatarBg = const Color(0x1F4A90E2),
    this.avatarFg = const Color(0xFF4A90E2),
  });

  final Widget avatar;
  final String title;
  final String? subtitle;
  final IconData? metaIcon;
  final String? metaText;
  final Color metaIconColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color avatarBg;
  final Color avatarFg;

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDarkMode ? AppleColors.darkCard : AppleColors.card;
    final borderColor =
        isDarkMode ? Colors.white.withValues(alpha: 0.08) : AppleColors.border;

    Widget? meta;
    if (metaIcon != null && metaText != null) {
      meta = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(metaIcon, size: 13, color: metaIconColor),
          const SizedBox(width: 4),
          Text(
            metaText!,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: isDarkMode ? Colors.white60 : AppleColors.textTertiary,
            ),
          ),
        ],
      );
    } else if (subtitle != null) {
      meta = Text(
        subtitle!,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: isDarkMode ? Colors.white60 : AppleColors.textTertiary,
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppleRadius.listCard),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppleRadius.listCard),
            border: Border.all(color: borderColor),
            boxShadow: isDarkMode ? const [] : AppleShadows.listCard(),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration:
                    BoxDecoration(color: avatarBg, shape: BoxShape.circle),
                child: Center(
                  child: DefaultTextStyle(
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: avatarFg,
                    ),
                    child: avatar,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color:
                            isDarkMode ? Colors.white : AppleColors.textPrimary,
                      ),
                    ),
                    if (meta != null) ...[
                      const SizedBox(height: 4),
                      meta,
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}
