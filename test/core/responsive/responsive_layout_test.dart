import 'package:elajtech/core/responsive/responsive_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ResponsiveBreakpoints tests', () {
    testWidgets('correctly identifies mobile width (< 600)', (tester) async {
      tester.view.physicalSize = const Size(500, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late bool isMobile;
      late bool isTablet;
      late bool isDesktop;
      late String responsiveVal;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              isMobile = ResponsiveBreakpoints.isMobile(context);
              isTablet = ResponsiveBreakpoints.isTablet(context);
              isDesktop = ResponsiveBreakpoints.isDesktop(context);
              responsiveVal = ResponsiveBreakpoints.value<String>(
                context,
                mobile: 'mobile',
                tablet: 'tablet',
                desktop: 'desktop',
              );
              return const SizedBox();
            },
          ),
        ),
      );

      expect(isMobile, isTrue);
      expect(isTablet, isFalse);
      expect(isDesktop, isFalse);
      expect(responsiveVal, equals('mobile'));
    });

    testWidgets('correctly identifies tablet width (600 <= w < 900)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late bool isMobile;
      late bool isTablet;
      late bool isDesktop;
      late String responsiveVal;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              isMobile = ResponsiveBreakpoints.isMobile(context);
              isTablet = ResponsiveBreakpoints.isTablet(context);
              isDesktop = ResponsiveBreakpoints.isDesktop(context);
              responsiveVal = ResponsiveBreakpoints.value<String>(
                context,
                mobile: 'mobile',
                tablet: 'tablet',
                desktop: 'desktop',
              );
              return const SizedBox();
            },
          ),
        ),
      );

      expect(isMobile, isFalse);
      expect(isTablet, isTrue);
      expect(isDesktop, isFalse);
      expect(responsiveVal, equals('tablet'));
    });

    testWidgets('correctly identifies desktop width (>= 900)', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late bool isMobile;
      late bool isTablet;
      late bool isDesktop;
      late String responsiveVal;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              isMobile = ResponsiveBreakpoints.isMobile(context);
              isTablet = ResponsiveBreakpoints.isTablet(context);
              isDesktop = ResponsiveBreakpoints.isDesktop(context);
              responsiveVal = ResponsiveBreakpoints.value<String>(
                context,
                mobile: 'mobile',
                tablet: 'tablet',
                desktop: 'desktop',
              );
              return const SizedBox();
            },
          ),
        ),
      );

      expect(isMobile, isFalse);
      expect(isTablet, isFalse);
      expect(isDesktop, isTrue);
      expect(responsiveVal, equals('desktop'));
    });
  });

  group('ResponsiveWebWrapper widget tests', () {
    testWidgets('renders child on non-web platforms without crashing', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ResponsiveWebWrapper(
            child: Scaffold(body: Text('Test Content')),
          ),
        ),
      );

      expect(find.text('Test Content'), findsOneWidget);
    });
  });
}
