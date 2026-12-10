import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// Responsive design breakpoints and screen-size helpers following project standards.
///
/// نقاط التجاوب المعتمدة ومساعدات قياس الشاشة المتوافقة مع معايير المشروع.
///
/// Standard breakpoints:
/// - Mobile: < 600px
/// - Tablet: 600px - 900px
/// - Desktop: 900px - 1200px
/// - Large Desktop: >= 1200px
///
/// Usage / الاستخدام:
/// ```dart
/// if (ResponsiveBreakpoints.isMobile(context)) {
///   // Mobile layout
/// }
/// ```
abstract final class ResponsiveBreakpoints {
  /// Maximum width for mobile devices / الحد الأقصى للهواتف الذكية.
  static const double mobile = 600;

  /// Maximum width for tablets / الحد الأقصى للأجهزة اللوحية.
  static const double tablet = 900;

  /// Maximum width for desktop displays / الحد الأقصى لشاشات سطح المكتب.
  static const double desktop = 1200;

  /// Returns true if the screen width corresponds to a mobile device (< 600px).
  ///
  /// يُرجع true إذا كان عرض الشاشة يمثل هاتفاً ذكياً.
  static bool isMobile(BuildContext context) =>
      MediaQuery.sizeOf(context).width < mobile;

  /// Returns true if the screen width corresponds to a tablet (600px <= w < 900px).
  ///
  /// يُرجع true إذا كان عرض الشاشة يمثل جهازاً لوحياً.
  static bool isTablet(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return width >= mobile && width < tablet;
  }

  /// Returns true if the screen width corresponds to a desktop (>= 900px).
  ///
  /// يُرجع true إذا كان عرض الشاشة يمثل شاشة كمبيوتر.
  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tablet;

  /// Selects a responsive value based on current breakpoint.
  ///
  /// يختار القيمة المناسبة بناءً على نوع الشاشة الحالي.
  static T value<T>(
    BuildContext context, {
    required T mobile,
    T? tablet,
    T? desktop,
  }) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= tabletBreakpoint && desktop != null) {
      return desktop;
    }
    if (width >= mobileBreakpoint && tablet != null) {
      return tablet;
    }
    return mobile;
  }

  /// Alias for tablet constant for value helper readability.
  static const double tabletBreakpoint = tablet;

  /// Alias for mobile constant for value helper readability.
  static const double mobileBreakpoint = mobile;
}

/// Responsive web wrapper that centers and frames the application shell on wide screens.
///
/// غلاف ويب متجاوب يوسّط ويؤطر واجهة التطبيق على الشاشات العريضة (أجهزة لوحية وسطح المكتب).
///
/// On mobile or narrow viewports (< 600px), it renders edge-to-edge full width.
/// On desktop and wide screens, it smoothly centers the viewport with subtle borders,
/// soft shadow, and adapts MediaQuery so all nested widgets scale correctly.
///
/// Usage / الاستخدام:
/// ```dart
/// MaterialApp(
///   builder: (context, child) => ResponsiveWebWrapper(child: child!),
///   ...
/// );
/// ```
class ResponsiveWebWrapper extends StatelessWidget {
  /// Creates a responsive container for web platforms.
  const ResponsiveWebWrapper({
    required this.child,
    this.maxContentWidth,
    super.key,
  });

  /// Global notifier allowing full-bleed full-screen experiences (such as Video Calls)
  /// to break out of the desktop constrained container.
  static final ValueNotifier<bool> fullBleed = ValueNotifier<bool>(false);

  /// The child widget (typically the app Navigator / shell).
  final Widget child;

  /// Optional override for maximum content width on wide screens.
  /// إذا لم يُحدّد، يتم حسابه تلقائياً بناءً على حجم الشاشة.
  final double? maxContentWidth;

  @override
  Widget build(BuildContext context) {
    // On native mobile platforms (Android/iOS), render untouched.
    if (!kIsWeb) return child;

    return ValueListenableBuilder<bool>(
      valueListenable: fullBleed,
      builder: (context, isFullBleed, _) {
        if (isFullBleed) return child;

        return LayoutBuilder(
          builder: (context, constraints) {
            final screenWidth = constraints.maxWidth;

            // On mobile-sized screens (< 600px), full bleed edge-to-edge.
            if (screenWidth < ResponsiveBreakpoints.mobile) {
              return child;
            }

        // Calculate optimal content width for tablet & desktop.
        // Tablet: 680px, Desktop: 780px, Large desktop: 860px.
        final effectiveMaxWidth = maxContentWidth ??
            (screenWidth >= ResponsiveBreakpoints.desktop
                ? 860.0
                : screenWidth >= ResponsiveBreakpoints.tablet
                    ? 780.0
                    : 680.0);

        final constrainedWidth = math.min(screenWidth, effectiveMaxWidth);
        final isDark = Theme.of(context).brightness == Brightness.dark;

        // Desktop background color framing the app container
        final backdropColor = isDark
            ? const Color(0xFF0F172A)
            : const Color(0xFFF1F5F9);

        final borderColor = isDark
            ? const Color(0xFF334155)
            : const Color(0xFFE2E8F0);

        return ColoredBox(
          color: backdropColor,
          child: Align(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: effectiveMaxWidth,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.25 : 0.06,
                      ),
                      blurRadius: 24,
                      offset: const Offset(0, 4),
                    ),
                  ],
                  border: Border.symmetric(
                    vertical: BorderSide(color: borderColor),
                  ),
                ),
                child: ClipRect(
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      size: Size(
                        constrainedWidth,
                        MediaQuery.of(context).size.height,
                      ),
                    ),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  },
);
  }
}
