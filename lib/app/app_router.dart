import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/features/auth/presentation/screens/auth_wrapper.dart';
import 'package:flutter/material.dart';

/// Top-level navigation configuration for the existing app shell.
///
/// إعدادات التنقل الرئيسية لغلاف التطبيق الحالي.
///
/// Usage / الاستخدام:
/// ```dart
/// MaterialApp(navigatorKey: appNavigatorKey, home: appHome);
/// ```
final GlobalKey<NavigatorState> appNavigatorKey =
    getIt<GlobalKey<NavigatorState>>();

/// Existing root destination for authentication-gated presentation.
///
/// الوجهة الجذرية الحالية لعرض الواجهة بناءً على حالة المصادقة.
///
/// Usage / الاستخدام:
/// ```dart
/// MaterialApp(home: appHome);
/// ```
const Widget appHome = AuthWrapper();
