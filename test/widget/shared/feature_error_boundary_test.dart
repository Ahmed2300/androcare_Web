import 'package:elajtech/shared/widgets/feature_error_boundary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows localized fallback when a feature builder throws', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FeatureErrorBoundary(
          screenName: 'TestScreen',
          builder: (_) => throw StateError('broken child'),
        ),
      ),
    );

    expect(
      find.text('حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });
}
