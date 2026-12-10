import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/core/theme/light_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // testWidgets (لا test عادي) — بناء الثيم يستدعي GoogleFonts.cairo() التي
  // تطلق جلب خط غير مكتمل؛ بيئة fake async هنا تبتلعه كما في بقية اختبارات
  // الودجتس بالمستودع، بينما في test عادي يعلّق/يرمي.
  ThemeData buildTheme() {
    TestWidgetsFlutterBinding.ensureInitialized();
    return LightTheme.theme;
  }

  group('LightTheme — مظهر Apple Clean العام', () {
    testWidgets('خلفية الشاشات والمحايدات', (tester) async {
      final theme = buildTheme();
      expect(theme.scaffoldBackgroundColor, AppleColors.scaffoldBg);
      expect(AppColors.textPrimaryLight, const Color(0xFF1F2937));
      expect(AppColors.textSecondaryLight, const Color(0xFF64748B));
      expect(AppColors.surfaceLight, const Color(0xFFF8FAFC));
      // الأساسي لا يتغير أبداً
      expect(AppColors.primary, const Color(0xFF4A90E2));
    });

    testWidgets('البطاقات: بيضاء بحد وظل صفري وزاوية AppleRadius.cardDefault', (tester) async {
      final card = buildTheme().cardTheme;
      expect(card.color, Colors.white);
      expect(card.elevation, 0);
      expect(card.shadowColor, Colors.transparent);
      final shape = card.shape! as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(AppleRadius.cardDefault));
      expect(shape.side.color, const Color(0xFFE5E7EB));
      expect(shape.side.width, 1.0);
    });

    testWidgets('شريط التنقل السفلي: أبيض بظل ناعم ومحدد أزرق ملكي وخط Cairo', (tester) async {
      final nav = buildTheme().bottomNavigationBarTheme;
      expect(nav.backgroundColor, Colors.white);
      expect(nav.elevation, 0);
      expect(nav.selectedItemColor, const Color(0xFF2563EB));
      expect(nav.unselectedItemColor, const Color(0xFF94A3B8));
      // قيد "خط Cairo ثابت": لا يجوز أن تسقط تسميات التنقل إلى الخط الافتراضي
      expect(nav.selectedLabelStyle!.fontFamily, contains('Cairo'));
    });

    testWidgets('الحقول تبقى على الحادوة slate (مطابقة أصلاً)', (tester) async {
      expect(buildTheme().inputDecorationTheme.fillColor, const Color(0xFFF8FAFC));
    });
  });
}
