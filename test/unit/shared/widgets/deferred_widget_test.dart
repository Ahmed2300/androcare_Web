import 'dart:async';

import 'package:elajtech/shared/widgets/app_loading_screen.dart';
import 'package:elajtech/shared/widgets/deferred_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DeferredWidget', () {
    testWidgets('shows AppLoadingScreen while loadLibrary is pending', (
      tester,
    ) async {
      final completer = Completer<void>();

      await tester.pumpWidget(
        MaterialApp(
          home: DeferredWidget(
            loadLibrary: () => completer.future,
            builder: () => const Text('Loaded Screen'),
          ),
        ),
      );

      expect(find.byType(AppLoadingScreen), findsOneWidget);
      expect(find.text('Loaded Screen'), findsNothing);

      completer.complete();
      await tester.pumpAndSettle();

      expect(find.text('Loaded Screen'), findsOneWidget);
      expect(find.byType(AppLoadingScreen), findsNothing);
    });

    testWidgets('shows localized error UI and retries loadLibrary on tap', (
      tester,
    ) async {
      var attempts = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: DeferredWidget(
            loadLibrary: () async {
              attempts++;
              if (attempts == 1) {
                throw Exception('network_error');
              }
            },
            builder: () => const Text('Recovered Screen'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('تعذر تحميل الصفحة، تحقق من اتصالك بالإنترنت'), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsOneWidget);
      expect(attempts, 1);

      await tester.tap(find.text('إعادة المحاولة'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(find.text('Recovered Screen'), findsOneWidget);
    });
  });
}
