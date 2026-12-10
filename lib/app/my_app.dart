import 'package:elajtech/app/app_router.dart';
import 'package:elajtech/core/constants/app_strings.dart';
import 'package:elajtech/core/responsive/responsive_layout.dart';
import 'package:elajtech/core/theme/light_theme.dart';
import 'package:elajtech/core/utils/app_shortcuts.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Root application shell for theme, localization, title, and navigation wiring.
///
/// غلاف التطبيق الرئيسي المسؤول عن الثيم والترجمة والعنوان وربط التنقل.
///
/// Usage / الاستخدام:
/// ```dart
/// const ProviderScope(child: MyApp());
/// ```
class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: AppStrings.appName,
    theme: LightTheme.theme,
    themeMode: ThemeMode.light,
    locale: const Locale('ar', 'SA'),
    supportedLocales: const [
      Locale('ar', 'SA'), // Arabic
      Locale('en', 'US'), // English
    ],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: appHome,
    navigatorKey: appNavigatorKey,
    shortcuts: buildAppShortcuts(isWeb: kIsWeb),
    actions: buildAppActions(isWeb: kIsWeb),
    builder: (context, child) {
      if (child == null) return const SizedBox.shrink();
      return ResponsiveWebWrapper(child: child);
    },
  );
}
