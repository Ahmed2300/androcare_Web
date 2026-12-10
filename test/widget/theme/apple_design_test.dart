import 'package:elajtech/core/theme/apple_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppleDesign tokens — لغة تصميم لوحة الطبيب مثبتة بالقيم', () {
    test('الألوان المحايدة تطابق لوحة الطبيب', () {
      expect(AppleColors.scaffoldBg, const Color(0xFFF8FAFC));
      expect(AppleColors.card, Colors.white);
      expect(AppleColors.border, const Color(0xFFE5E7EB));
      expect(AppleColors.borderSoft, const Color(0xFFE2E8F0));
      expect(AppleColors.textPrimary, const Color(0xFF1F2937));
      expect(AppleColors.textSecondary, const Color(0xFF64748B));
      expect(AppleColors.textTertiary, const Color(0xFF6B7280));
      expect(AppleColors.textHint, const Color(0xFF94A3B8));
    });

    test('اللون التفاعلي = AppColors.primary دون تغيير', () {
      expect(AppleColors.accent, const Color(0xFF4A90E2));
    });

    test('تدرج البانر الملكي ولهجات الحالة', () {
      expect(AppleColors.heroBlue, const Color(0xFF2563EB));
      expect(AppleColors.heroBlueMid, const Color(0xFF3B82F6));
      expect(AppleColors.heroBlueDeep, const Color(0xFF1D4ED8));
      expect(AppleColors.sky, const Color(0xFF0284C7));
      expect(AppleColors.skyBg, const Color(0xFFE0F2FE));
      expect(AppleColors.emerald, const Color(0xFF16A34A));
      expect(AppleColors.emeraldBg, const Color(0xFFDCFCE7));
      expect(AppleColors.danger, const Color(0xFFDC2626));
      expect(AppleColors.dangerBg, const Color(0xFFFEE2E2));
      expect(AppleColors.sunnyYellow, const Color(0xFFFDE047));
    });

    test('الزوايا والظلال والتدرج', () {
      expect(AppleRadius.cardDefault, 16);
      expect(AppleRadius.card, 20);
      expect(AppleRadius.listCard, 18);
      expect(AppleRadius.hero, 24);
      expect(AppleRadius.badge, 14);
      expect(AppleRadius.chip, 12);
      expect(AppleRadius.pill, 30);

      expect(AppleGradients.hero.colors, const [
        Color(0xFF2563EB),
        Color(0xFF3B82F6),
        Color(0xFF1D4ED8),
      ]);
      expect(AppleGradients.hero.begin, Alignment.topRight);
      expect(AppleGradients.hero.end, Alignment.bottomLeft);

      final hero = AppleShadows.hero();
      expect(hero.single.blurRadius, 20);
      expect(hero.single.offset, const Offset(0, 8));

      final empty = AppleShadows.emptyState();
      expect(empty.single.blurRadius, 20);
      expect(empty.single.offset, const Offset(0, 4));
      expect(empty.single.color.a, closeTo(0.03, 0.001));

      final card = AppleShadows.card();
      expect(card.single.blurRadius, 16);
      expect(card.single.color.a, closeTo(0.03, 0.001));
    });
  });
}
