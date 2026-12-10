/// PackageDetailsPage — شاشة تفاصيل الباقة وزر الشراء
///
/// تعرض هذه الشاشة تفاصيل باقة سريرية كاملة وتُتيح للمريض شراءها.
/// تستمع إلى [packageDetailsProvider] و[purchasePackageProvider] و[connectivityProvider].
///
/// **English**: Full package details screen with purchase flow integration.
/// Watches [packageDetailsProvider], [purchasePackageProvider], and
/// [connectivityProvider] to drive button state and offline messaging.
/// Automatically handles simulated test purchases (T010).
///
/// **Arabic**: شاشة تفاصيل الباقة مع دمج تدفق عملية الشراء.
/// تراقب الحالة لإدارة زر الشراء وحالة عدم الاتصال، وتدعم الشراء التجريبي (T010).
///
/// **Spec**: tasks.md T038, spec.md §9.4, tasks.md T010.
library;

import 'dart:async';
import 'package:elajtech/core/constants/currency_constants.dart';
import 'package:elajtech/core/network/connectivity_provider.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/features/auth/presentation/helpers/guest_auth_guard.dart';
import 'package:elajtech/features/packages/domain/entities/package_entity.dart';
import 'package:elajtech/features/packages/domain/entities/package_service_item.dart';
import 'package:elajtech/features/packages/domain/failures/package_failures.dart'
    show ClinicUnavailableFailure;
import 'package:elajtech/features/packages/presentation/pages/my_packages_page.dart';
import 'package:elajtech/features/packages/presentation/providers/packages_provider.dart';
import 'package:elajtech/features/packages/presentation/widgets/purchase_confirmation_dialog.dart';
import 'package:elajtech/features/patient/appointments/presentation/screens/payment_webview_screen.dart';
import 'package:elajtech/shared/providers/payment_settings_provider.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Full-detail view of a clinic package with purchase button.
///
/// **English**
/// States:
/// - Loading: full-page spinner.
/// - Error ([ClinicUnavailableFailure]): red banner + buy button hidden.
/// - Loaded: package details + buy button with state driven by [purchasePackageProvider].
/// - Offline: buy button disabled + Arabic tooltip "لا يوجد اتصال بالإنترنت".
///
/// **Arabic**
/// تعرض تفاصيل الباقة وتُدير زر الشراء حسب حالة الاتصال والشراء.
///
/// **Usage / الاستخدام**:
/// ```dart
/// Navigator.push(context, MaterialPageRoute(
///   builder: (_) => PackageDetailsPage(
///     clinicId: 'andrology',
///     packageId: 'pkg_001',
///   ),
/// ));
/// ```
class PackageDetailsPage extends ConsumerWidget {
  /// Creates a [PackageDetailsPage].
  const PackageDetailsPage({
    required this.clinicId,
    required this.packageId,
    super.key,
  });

  /// The owning clinic — معرف العيادة.
  final String clinicId;

  /// The package to display — معرف الباقة.
  final String packageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Listen for successful purchase to navigate
    ref.listen(purchasePackageProvider, (previous, next) {
      if (next.purchaseState == PurchaseState.success) {
        if (next.paymentUrl != null) {
          final currentPkg =
              ref.read(packageDetailsProvider((clinicId, packageId))).value;
          unawaited(
            Navigator.of(context)
                .push<String>(
              MaterialPageRoute(
                builder: (_) => PaymentWebViewScreen(
                  initialUrl: next.paymentUrl!,
                  patientPackageId: next.purchasedPatientPackageId,
                  serviceTitle: currentPkg?.name ?? 'باقة علاجية',
                  fee: currentPkg?.price,
                  currency: currentPkg?.currency,
                ),
              ),
            )
                .then((resultStr) async {
              // Whether the WebView intercepted a success URL or was manually closed,
              // we must verify the payment status securely via the Cloud Function.
              // This avoids race conditions with the webhook and bypasses Firestore
              // permission denied errors for local client updates.

              if (context.mounted) {
                unawaited(
                  showDialog<void>(
                    context: context,
                    barrierDismissible: false,
                    builder: (ctx) => const Center(
                      child: CircularProgressIndicator(),
                    ),
                  ),
                );
              }

              try {
                final functions =
                    FirebaseFunctions.instanceFor(region: 'europe-west1');
                final result = await functions
                    .httpsCallable('verifyPackageFawaterkPayment')
                    .call<Map<String, dynamic>>({
                  'patientPackageId': next.purchasedPatientPackageId,
                });

                if (context.mounted) {
                  Navigator.of(context).pop(); // Dismiss loading

                  if (result.data['status'] == 'ACTIVE') {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم تأكيد الدفع وتفعيل الباقة بنجاح!'),
                      ),
                    );
                    unawaited(
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(
                          builder: (_) => const MyPackagesPage(),
                        ),
                      ),
                    );
                  } else {
                    if (resultStr != null && resultStr.contains('success')) {
                      // Edge case: URL was success but API says pending/failed. Wait for webhook.
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'جاري تأكيد الدفع، يرجى الانتظار وتحديث الصفحة لاحقاً',
                          ),
                        ),
                      );
                      unawaited(
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute<void>(
                            builder: (_) => const MyPackagesPage(),
                          ),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'تم إلغاء عملية الدفع أو لم تكتمل',
                          ),
                        ),
                      );
                    }
                  }
                }
              } on Exception catch (e) {
                if (context.mounted) {
                  Navigator.of(context).pop(); // Dismiss loading
                  debugPrint('⚠️ [PackageDetailsPage] Verification error: $e');
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'حدث خطأ أثناء التحقق من الدفع، يرجى مراجعة صفحة باقاتي لاحقاً',
                      ),
                    ),
                  );
                  unawaited(
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => const MyPackagesPage(),
                      ),
                    ),
                  );
                }
              }
            }),
          );
        } else {
          unawaited(
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(builder: (_) => const MyPackagesPage()),
            ),
          );
        }
      }
    });

    final packageAsync = ref.watch(
      packageDetailsProvider((clinicId, packageId)),
    );
    final isOnline = ref.watch(connectivityProvider).valueOrNull ?? true;
    final purchaseState = ref.watch(purchasePackageProvider);
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLow,
      appBar: AppBar(
        title: const Text(
          'تفاصيل الباقة',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
      ),
      body: packageAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorBanner(
          message: error.toString().replaceFirst('Exception: ', ''),
        ),
        data: (package) {
          final isPurchased = ref.watch(isPackagePurchasedProvider(package.id));
          return _PackageContent(
            package: package,
            isOnline: isOnline,
            isPurchased: isPurchased,
            purchaseNotifierState: purchaseState,
            onPurchase: () async {
              final allowed = await ensureAuthenticated(
                context,
                ref,
                reasonMessage:
                    'يرجى تسجيل الدخول أو إنشاء حساب لشراء الباقة',
              );
              if (!allowed || !context.mounted) return;
              final confirmed = await PurchaseConfirmationDialog.show(context);
              if (confirmed != true) return;
              await ref
                  .read(purchasePackageProvider.notifier)
                  .purchase(package);
            },
          );
        },
      ),
      bottomNavigationBar: packageAsync.whenOrNull(
        data: (package) {
          final isPaymentEnabled = ref.watch(isPaymentEnabledProvider);
          final isPurchased = ref.watch(isPackagePurchasedProvider(package.id));
          if (!isPaymentEnabled && !isPurchased) {
            return null;
          }

          return PackageDetailsBuyButton(
            package: package,
            isPurchased: isPurchased,
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Package content
// ─────────────────────────────────────────────────────────────────────────────

/// Content view when package data is loaded.
///
/// عرض محتوى الباقة بعد التحميل.
class _PackageContent extends StatelessWidget {
  const _PackageContent({
    required this.package,
    required this.isOnline,
    required this.isPurchased,
    required this.purchaseNotifierState,
    required this.onPurchase,
  });

  final PackageEntity package;
  final bool isOnline;
  final bool isPurchased;
  final PurchaseNotifierState purchaseNotifierState;
  final VoidCallback onPurchase;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasTerms = package.termsAndConditions != null &&
        package.termsAndConditions!.trim().isNotEmpty;

    if (hasTerms) {
      return DefaultTabController(
        length: 2,
        child: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              SliverToBoxAdapter(
                child: _PackageDetailHeader(
                  package: package,
                  isPurchased: isPurchased,
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _SliverTabBarDelegate(
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: TabBar(
                      indicatorColor: Colors.transparent,
                      dividerColor: Colors.transparent,
                      indicator: BoxDecoration(
                        color: theme.colorScheme.primary,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      labelColor: theme.colorScheme.onPrimary,
                      unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                      labelStyle: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      unselectedLabelStyle: theme.textTheme.titleSmall,
                      tabs: const [
                        Tab(text: 'الخدمات والتفاصيل'),
                        Tab(text: 'الشروط والأحكام'),
                      ],
                    ),
                  ),
                  theme.colorScheme.surfaceContainerLow,
                ),
              ),
            ];
          },
          body: TabBarView(
            children: [
              _ServicesTab(
                package: package,
                purchaseNotifierState: purchaseNotifierState,
              ),
              _TermsTab(package: package),
            ],
          ),
        ),
      );
    } else {
      return ListView(
        physics: const BouncingScrollPhysics(),
        children: [
          _PackageDetailHeader(package: package, isPurchased: isPurchased),
          _ServicesTab(
            package: package,
            purchaseNotifierState: purchaseNotifierState,
            isScrollable: false,
          ),
        ],
      );
    }
  }
}

/// Custom sliver tab bar delegate for premium iOS/Android style tabs.
class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  _SliverTabBarDelegate(this.tabBar, this.backgroundColor);

  final Widget tabBar;
  final Color backgroundColor;

  @override
  double get minExtent => 60;
  @override
  double get maxExtent => 60;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: backgroundColor,
      padding: const EdgeInsets.symmetric(vertical: 8),
      alignment: Alignment.center,
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(_SliverTabBarDelegate oldDelegate) {
    return false;
  }
}

/// Unified sleek header for the package details page.
class _PackageDetailHeader extends ConsumerWidget {
  const _PackageDetailHeader({
    required this.package,
    required this.isPurchased,
  });

  final PackageEntity package;
  final bool isPurchased;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPaymentEnabled = ref.watch(isPaymentEnabledProvider);
    final theme = Theme.of(context);

    // Calculate discounted price
    final finalPrice =
        package.discountPercentage != null && package.discountPercentage! > 0
            ? package.price * (1 - package.discountPercentage! / 100)
            : package.price;
    final hasDiscount =
        package.discountPercentage != null && package.discountPercentage! > 0;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppleColors.card,
        borderRadius: BorderRadius.circular(AppleRadius.card),
        border: Border.all(color: AppleColors.border),
        boxShadow: AppleShadows.card(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Category Badge + Status Badge / Featured Badge Row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  package.category.arabicLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Spacer(),
              if (isPurchased)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(30),
                    border:
                        Border.all(color: Colors.green.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_circle,
                        size: 14,
                        color: Colors.green,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'تم الشراء',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.green.shade700,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                )
              else if (package.isFeatured)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7), // Light amber
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: Color(0xFFD97706),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'الأكثر اختيارًا',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: const Color(0xFFB45309), // Dark amber
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Large Title
          Text(
            package.name,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              fontSize: 22,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 10),

          // Short Description
          Text(
            package.shortDescription,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const Divider(height: 32, thickness: 1),

          // Price & Validity row
          Row(
            children: [
              if (isPaymentEnabled) ...[
                // Price
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      gradient: AppleGradients.hero,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.local_offer_outlined,
                              size: 16,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'السعر',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              finalPrice.toStringAsFixed(0),
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                fontSize: 20,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Text(
                              CurrencyConstants.sarArabic,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        if (hasDiscount) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Text(
                                package.price.toStringAsFixed(0),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.7),
                                  decoration: TextDecoration.lineThrough,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'خصم ${package.discountPercentage!.toStringAsFixed(0)}٪',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              // Validity
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.02),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color:
                          theme.colorScheme.onSurface.withValues(alpha: 0.06),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 16,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'مدة الصلاحية',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${package.validityDays} يوم',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onSurface,
                          fontSize: 20,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'صلاحية استخدام الخدمات',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.7),
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Services & Description Tab content.
class _ServicesTab extends StatelessWidget {
  const _ServicesTab({
    required this.package,
    required this.purchaseNotifierState,
    this.isScrollable = true,
  });

  final PackageEntity package;
  final PurchaseNotifierState purchaseNotifierState;
  final bool isScrollable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ps = purchaseNotifierState.purchaseState;

    final children = [
      // Included Services Card
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SectionHeader(
              icon: Icons.assignment_turned_in_outlined,
              title: 'الخدمات المشمولة',
            ),
            const SizedBox(height: 16),
            ...package.services.map((s) => _buildServiceRow(context, s)),
          ],
        ),
      ),
      const SizedBox(height: 16),

      // Description/Details Card
      if (package.description != null &&
          package.description!.trim().isNotEmpty) ...[
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionHeader(
                icon: Icons.info_outline,
                title: 'تفاصيل الباقة',
              ),
              const SizedBox(height: 16),
              _buildDescriptionWidget(context, package.description!),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],

      // Failure message
      if (ps == PurchaseState.failure &&
          purchaseNotifierState.failureMessage != null) ...[
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.red.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.red.withValues(alpha: 0.2)),
          ),
          child: Row(
            children: [
              const Icon(Icons.error_outline, color: Colors.red),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  purchaseNotifierState.failureMessage!,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
        ),
      ],
    ];

    if (isScrollable) {
      return ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        children: children,
      );
    } else {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }
  }

  Widget _buildDescriptionWidget(BuildContext context, String description) {
    final theme = Theme.of(context);
    final desc = description.trim();

    if (desc.contains('+')) {
      final colonIndex = desc.indexOf(':');
      var intro = '';
      var testsPart = desc;

      if (colonIndex != -1 && colonIndex < 80) {
        intro = desc.substring(0, colonIndex + 1).trim();
        testsPart = desc.substring(colonIndex + 1).trim();
      }

      final medicalTests = testsPart
          .split('+')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (intro.isNotEmpty) ...[
            Text(
              intro,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            textDirection: TextDirection.rtl,
            children: medicalTests
                .map(
                  (test) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: theme.colorScheme.primary.withValues(alpha: 0.1),
                      ),
                    ),
                    child: Text(
                      test,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      );
    } else if (desc.contains('\n')) {
      final lines = desc
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final hasIntro = lines.first.endsWith(':') ||
          lines.first.contains('تشمل') ||
          lines.first.length > 30;
      final introText = hasIntro ? lines.first : '';
      final items = hasIntro ? lines.sublist(1) : lines;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (introText.isNotEmpty) ...[
            Text(
              introText,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
          ],
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        item,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      );
    } else {
      return Text(
        desc,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.5,
        ),
      );
    }
  }

  /// Renders a single service included in the package.
  Widget _buildServiceRow(BuildContext context, PackageServiceItem service) {
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(
              _serviceIcon(service.serviceType),
              size: 20,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  service.displayName,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          if (service.quantity > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'الاستخدام: ${service.quantity}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ),
        ],
      ),
    );
  }

  IconData _serviceIcon(ServiceType type) => switch (type) {
        ServiceType.lab => Icons.biotech_outlined,
        ServiceType.imaging => Icons.settings_system_daydream_outlined,
        ServiceType.visit => Icons.local_hospital_outlined,
        ServiceType.session => Icons.self_improvement_outlined,
        ServiceType.other => Icons.medical_services_outlined,
      };
}

/// Terms & Conditions Tab content.
class _TermsTab extends StatelessWidget {
  const _TermsTab({
    required this.package,
  });

  final PackageEntity package;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final child = Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeader(
            icon: Icons.gavel_outlined,
            title: 'الشروط والأحكام',
          ),
          const SizedBox(height: 16),
          Text(
            package.termsAndConditions ?? '',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.6,
            ),
          ),
        ],
      ),
    );

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
      children: [child],
    );
  }
}

/// Semantic Section Header Widget.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
  });

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 18,
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Purchase button (floating bottom)
// ─────────────────────────────────────────────────────────────────────────────

/// PackageDetailsPage with purchase button on bottom.
class PackageDetailsBuyButton extends ConsumerWidget {
  /// Creates a [PackageDetailsBuyButton].
  const PackageDetailsBuyButton({
    required this.package,
    this.isPurchased = false,
    super.key,
  });

  /// The package to purchase.
  final PackageEntity package;

  /// Whether the package is already purchased.
  final bool isPurchased;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isPaymentEnabled = ref.watch(isPaymentEnabledProvider);
    final isOnline = ref.watch(connectivityProvider).valueOrNull ?? true;
    final ps = ref.watch(purchasePackageProvider).purchaseState;

    // Button label
    final label = switch (ps) {
      PurchaseState.success || PurchaseState.alreadyPurchased => 'عرض الباقة',
      _ => isPurchased ? 'عرض الباقة' : 'اشترِ الآن',
    };

    final isLoading = ps == PurchaseState.loading;
    final isAlreadyOwned = isPurchased ||
        ps == PurchaseState.success ||
        ps == PurchaseState.alreadyPurchased;

    if (!isPaymentEnabled && !isAlreadyOwned) {
      return const SizedBox.shrink();
    }

    final isEnabled = isOnline && !isLoading;

    // Calculate prices
    final finalPrice =
        package.discountPercentage != null && package.discountPercentage! > 0
            ? package.price * (1 - package.discountPercentage! / 100)
            : package.price;
    final hasDiscount =
        package.discountPercentage != null && package.discountPercentage! > 0;

    Widget button = FilledButton.icon(
      key: const Key('buy_button'),
      onPressed: isEnabled
          ? () async {
              if (isAlreadyOwned) {
                // Navigate to My Packages
                unawaited(
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const MyPackagesPage(),
                    ),
                  ),
                );
                return;
              }

              final allowed = await ensureAuthenticated(
                context,
                ref,
                reasonMessage:
                    'يرجى تسجيل الدخول أو إنشاء حساب لشراء الباقة',
              );
              if (!allowed || !context.mounted) return;

              // 1. Show purchase confirmation dialog
              final confirmed = await PurchaseConfirmationDialog.show(context);
              if (confirmed != true) return;
              await ref
                  .read(purchasePackageProvider.notifier)
                  .purchase(package);
            }
          : null,
      icon: isLoading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Icon(
              isAlreadyOwned
                  ? Icons.inventory_2_outlined
                  : Icons.shopping_cart_outlined,
            ),
      label: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      style: FilledButton.styleFrom(
        minimumSize: isAlreadyOwned
            ? const Size(double.infinity, 52)
            : const Size(160, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 0,
        backgroundColor: theme.colorScheme.primary,
        foregroundColor: theme.colorScheme.onPrimary,
      ),
    );

    // Wrap with tooltip when offline
    if (!isOnline) {
      button = Tooltip(
        message: 'لا يوجد اتصال بالإنترنت',
        child: button,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: isAlreadyOwned
              ? button
              : Row(
                  children: [
                    // Price display
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'السعر الإجمالي',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                finalPrice.toStringAsFixed(0),
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: theme.colorScheme.primary,
                                  fontSize: 22,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                CurrencyConstants.sarArabic,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          if (hasDiscount)
                            Text(
                              'بدلاً من ${package.price.toStringAsFixed(0)} ${CurrencyConstants.sarArabic}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                decoration: TextDecoration.lineThrough,
                                fontSize: 10,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    // Action button
                    button,
                  ],
                ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Private helpers
// ─────────────────────────────────────────────────────────────────────────────

/// Error banner for [ClinicUnavailableFailure] or network failures.
class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 72, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}
