import 'package:elajtech/core/theme/light_theme.dart';
import 'package:elajtech/shared/widgets/apple/apple_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => MaterialApp(
      theme: LightTheme.theme,
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('AppleStatCard يعرض القيمة والعنوان ويستجيب للنقر',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _host(
        AppleStatCard(
          icon: Icons.calendar_month_rounded,
          title: 'المواعيد القادمة',
          value: '7',
          accentColor: const Color(0xFF0284C7),
          badgeBgColor: const Color(0xFFE0F2FE),
          onTap: () => tapped = true,
        ),
      ),
    );
    expect(find.text('7'), findsOneWidget);
    expect(find.text('المواعيد القادمة'), findsOneWidget);
    await tester.tap(find.byType(AppleStatCard));
    expect(tapped, isTrue);
  });

  testWidgets('AppleHeroBanner يعرض العنوان ونص الشارة', (tester) async {
    await tester.pumpWidget(
      _host(
        const AppleHeroBanner(
          title: 'مرحباً د. أحمد',
          chipText: 'لديك 3 مواعيد اليوم',
          chipIcon: Icons.calendar_today_rounded,
        ),
      ),
    );
    expect(find.text('مرحباً د. أحمد'), findsOneWidget);
    expect(find.text('لديك 3 مواعيد اليوم'), findsOneWidget);
  });

  testWidgets('AppleSectionHeader يعرض العدد ورابط عرض الكل', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _host(
        AppleSectionHeader(
          title: 'مواعيد اليوم',
          count: 4,
          onViewAll: () => tapped = true,
        ),
      ),
    );
    expect(find.text('مواعيد اليوم'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('عرض الكل'), findsOneWidget);
    await tester.tap(find.text('عرض الكل'));
    expect(tapped, isTrue);
  });

  testWidgets('AppleEmptyState يعرض المحتوى والزر', (tester) async {
    await tester.pumpWidget(
      _host(
        AppleEmptyState(
          icon: Icons.event_available_rounded,
          title: 'لا توجد مواعيد',
          message: 'جميع المواعيد مكتملة',
          actionLabel: 'استعراض',
          onAction: () {},
        ),
      ),
    );
    expect(find.text('لا توجد مواعيد'), findsOneWidget);
    expect(find.byType(ElevatedButton), findsOneWidget);
  });

  testWidgets('AppleListCard يعرض العناصر وth يستجيب للنقر', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _host(
        AppleListCard(
          avatar: const Text('أ'),
          title: 'اسم المريض',
          subtitle: 'زيارة عيادة',
          trailing: const Text('10:30'),
          onTap: () => tapped = true,
        ),
      ),
    );
    expect(find.text('اسم المريض'), findsOneWidget);
    await tester.tap(find.text('اسم المريض'));
    expect(tapped, isTrue);
  });
}
