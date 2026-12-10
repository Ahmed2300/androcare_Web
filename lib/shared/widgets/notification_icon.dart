import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/notifications/domain/repositories/notification_repository.dart';
import 'package:elajtech/features/patient/notifications/presentation/screens/notifications_screen.dart';
import 'package:elajtech/shared/models/notification_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';

/// Notification icon with a real-time unread count badge.
///
/// Designed with Apple Clean aesthetics:
/// - Real-time reactive stream of unread notifications from [NotificationRepository]
/// - Clean circular touch surface option
/// - High-contrast unread count badge with crisp border
/// - Automatic user ID resolution from [authProvider] if [userId] is omitted
class NotificationIcon extends ConsumerWidget {
  const NotificationIcon({
    this.userId,
    this.color,
    this.backgroundColor,
    this.borderColor,
    this.badgeColor,
    this.iconSize = 22.0,
    this.tooltip = 'الإشعارات',
    this.showBackground = false,
    super.key,
  });

  /// Optional user ID. If null, safely resolved via [authProvider].
  final String? userId;

  /// Icon foreground color. Defaults to theme icon color.
  final Color? color;

  /// Background circle color if [showBackground] is true.
  final Color? backgroundColor;

  /// Badge outline border color. Defaults to theme scaffold background.
  final Color? borderColor;

  /// Custom badge color. Defaults to [AppColors.error].
  final Color? badgeColor;

  /// Size of the bell icon.
  final double iconSize;

  /// Tooltip message.
  final String tooltip;

  /// Whether to show a circular background behind the icon.
  final bool showBackground;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Auth-safety: never use ! on authProvider user
    final effectiveUserId = userId ?? ref.watch(authProvider).user?.id;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = color ?? Theme.of(context).iconTheme.color ?? AppColors.textPrimaryLight;

    final iconWidget = StreamBuilder<List<NotificationModel>>(
      stream: effectiveUserId != null && effectiveUserId.isNotEmpty
          ? GetIt.I<NotificationRepository>().getNotificationsStream(effectiveUserId)
          : Stream.value(const <NotificationModel>[]),
      builder: (context, snapshot) {
        var unreadCount = 0;
        if (snapshot.hasData) {
          unreadCount = snapshot.data!.where((element) => !element.isRead).length;
        }

        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            IconButton(
              icon: Icon(
                unreadCount > 0
                    ? Icons.notifications_rounded
                    : Icons.notifications_outlined,
                size: iconSize,
                color: iconColor,
              ),
              tooltip: tooltip,
              splashRadius: 22,
              onPressed: () async {
                await Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (context) => const NotificationsScreen(),
                  ),
                );
              },
            ),
            if (unreadCount > 0)
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: unreadCount > 9 ? 4 : 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor ?? AppColors.error,
                    borderRadius: BorderRadius.circular(AppleRadius.chip),
                    border: Border.all(
                      color: borderColor ??
                          (showBackground
                              ? (backgroundColor ??
                                  (isDark
                                      ? AppleColors.darkCard
                                      : Colors.white))
                              : Theme.of(context).scaffoldBackgroundColor),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (badgeColor ?? AppColors.error).withValues(alpha: 0.35),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 18,
                    minHeight: 18,
                  ),
                  child: Center(
                    child: Text(
                      unreadCount > 99 ? '99+' : unreadCount > 9 ? '+9' : '$unreadCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        height: 1,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );

    if (showBackground) {
      return Container(
        decoration: BoxDecoration(
          color: backgroundColor ??
              (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.04)),
          shape: BoxShape.circle,
        ),
        child: iconWidget,
      );
    }

    return iconWidget;
  }
}
