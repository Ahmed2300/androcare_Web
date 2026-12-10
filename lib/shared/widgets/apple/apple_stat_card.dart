import 'package:elajtech/core/theme/apple_design.dart';
import 'package:flutter/material.dart';

/// بطاقة إحصائية Apple Clean بأيقونة ملونة وقيمة كبيرة.
/// منقولة حرفياً من `_AppleStatCard` في لوحة الطبيب.
class AppleStatCard extends StatelessWidget {
  const AppleStatCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.accentColor,
    required this.badgeBgColor,
    super.key,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final Color accentColor;
  final Color badgeBgColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDarkMode ? AppleColors.darkCard : AppleColors.card;
    final borderColor =
        isDarkMode ? Colors.white.withValues(alpha: 0.08) : AppleColors.border;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppleRadius.card),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppleRadius.card),
            border: Border.all(color: borderColor),
            boxShadow: isDarkMode ? const [] : AppleShadows.card(),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isDarkMode
                          ? accentColor.withValues(alpha: 0.2)
                          : badgeBgColor,
                      borderRadius: BorderRadius.circular(AppleRadius.badge),
                    ),
                    child: Icon(icon, color: accentColor, size: 22),
                  ),
                  Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 14,
                    color: isDarkMode ? Colors.white38 : Colors.black26,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                value,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: isDarkMode ? Colors.white : AppleColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDarkMode ? Colors.white60 : AppleColors.textTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
