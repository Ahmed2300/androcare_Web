import 'package:flutter/material.dart';

/// Apple Clean Design Tokens
/// لغة التصميم الموحدة للتطبيق — مستخرجة حرفياً من لوحة الطبيب
/// (lib/features/doctor/dashboard/presentation/screens/doctor_dashboard_screen.dart).
/// أي تغيير هنا يغير هوية التطبيق كلها — عدّل بعد موافقة المالك فقط.
///
/// ملاحظة: اللون التفاعلي هو AppColors.primary نفسه (0xFF4A90E2) كما
/// تستخدمه لوحة الطبيب في الشارات والروابط؛ لا تغيّره من هنا.
class AppleColors {
  AppleColors._();

  // ── المحايدات (سطوح) ──
  static const Color scaffoldBg = Color(0xFFF8FAFC);
  static const Color card = Colors.white;
  static const Color border = Color(0xFFE5E7EB);
  static const Color borderSoft = Color(0xFFE2E8F0);

  // ── النصوص ──
  static const Color textPrimary = Color(0xFF1F2937);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textTertiary = Color(0xFF6B7280);
  static const Color textHint = Color(0xFF94A3B8);

  // ── اللون التفاعلي (نفس AppColors.primary عمداً) ──
  static const Color accent = Color(0xFF4A90E2);

  // ── تدرج البانر الملكي ──
  static const Color heroBlue = Color(0xFF2563EB);
  static const Color heroBlueMid = Color(0xFF3B82F6);
  static const Color heroBlueDeep = Color(0xFF1D4ED8);

  // ── لهجات الحالة (كما في بطاقات إحصاء الطبيب) ──
  static const Color sky = Color(0xFF0284C7);
  static const Color skyBg = Color(0xFFE0F2FE);
  static const Color emerald = Color(0xFF16A34A);
  static const Color emeraldBg = Color(0xFFDCFCE7);
  static const Color sunnyYellow = Color(0xFFFDE047);

  // ── حالة سلبيّة (ملغى/خطأ) — امتداد بنفس أسلوب لهجات اللوحة ──
  static const Color danger = Color(0xFFDC2626);
  static const Color dangerBg = Color(0xFFFEE2E2);

  // ── بدائل الوضع الداكن (كما في فروع isDarkMode بلوحة الطبيب — غير مفعلة عالمياً) ──
  static const Color darkScaffoldBg = Color(0xFF121212);
  static const Color darkCard = Color(0xFF1E1E1E);
}

/// زوايا Apple Clean
class AppleRadius {
  AppleRadius._();
  static const double cardDefault = 16; // CardTheme العام (عناصر Material الافتراضية)
  static const double card = 20; // بطاقات إحصاء
  static const double listCard = 18; // بطاقات القوائم (المواعيد)
  static const double hero = 24; // البانر والبطاقات الكبيرة
  static const double badge = 14; // حاوية الأيقونة 44x44
  static const double chip = 12; // شارات العدد والوقت
  static const double pill = 30; // الأزرار والتبويبات الحبّية
}

/// ظلال فائقة النعومة
class AppleShadows {
  AppleShadows._();

  static List<BoxShadow> card({double alpha = 0.03}) => [
    BoxShadow(
      color: Colors.black.withValues(alpha: alpha),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
  ];

  static List<BoxShadow> listCard() => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.02),
      blurRadius: 12,
      offset: const Offset(0, 3),
    ),
  ];

  /// ظل بطاقة الحالة الفارغة — مطابق حرفياً لـ `_AppleEmptyStateCard:601-607`
  static List<BoxShadow> emptyState() => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.03),
      blurRadius: 20,
      offset: const Offset(0, 4),
    ),
  ];

  static List<BoxShadow> hero() => [
    BoxShadow(
      color: AppleColors.heroBlue.withValues(alpha: 0.25),
      blurRadius: 20,
      offset: const Offset(0, 8),
    ),
  ];
}

/// التدرجات
class AppleGradients {
  AppleGradients._();

  static const LinearGradient hero = LinearGradient(
    colors: [AppleColors.heroBlue, AppleColors.heroBlueMid, AppleColors.heroBlueDeep],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );
}
