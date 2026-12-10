import 'dart:async';
import 'package:elajtech/app/app_bootstrapper.dart';
import 'package:elajtech/app/my_app.dart';
import 'package:elajtech/features/admin/presentation/widgets/admin_error_fallback.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> main() async {
  await runZonedGuarded(() async {
    ErrorWidget.builder = (FlutterErrorDetails details) {
      return AdminErrorFallback(error: details.exception);
    };
    await bootstrapApp(app: const ProviderScope(child: MyApp()));
  }, (error, stack) {
    if (kDebugMode) {
      debugPrint('🚨 [main.dart:runZonedGuarded] Uncaught error: $error\n$stack');
    }
  });
}
