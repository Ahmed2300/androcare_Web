/// PackageCard — بطاقة عرض الباقة في قائمة الباقات
///
/// تعرض هذه البطاقة: اسم الباقة، وصفًا مختصرًا، السعر، وشارة "الأكثر اختيارًا"
/// إذا كانت الباقة مميزة.
///
/// **English**: Displays a single [PackageEntity] in a card format.
/// Tapping navigates to [PackageDetailsPage].
///
/// **Spec**: tasks.md T037.
library;

import 'package:elajtech/core/constants/currency_constants.dart';
import 'package:elajtech/features/packages/domain/entities/package_entity.dart';
import 'package:elajtech/features/packages/domain/entities/patient_package_entity.dart';
import 'package:elajtech/features/packages/presentation/pages/package_details_page.dart';
import 'package:elajtech/features/packages/presentation/pages/my_packages_detail_page.dart';
import 'package:elajtech/features/packages/presentation/providers/my_packages_provider.dart';
import 'package:elajtech/shared/providers/payment_settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A card widget representing a single clinic package in a list.
///
/// **English**
/// Shows: package name, short description, price in SAR, and an amber badge
/// "الأكثر اختيارًا" when [PackageEntity.isFeatured] is true.
/// Shows a green badge "تم الشراء" if the user has an active purchased package.
/// RTL layout, tappable — navigates to [PackageDetailsPage].
///
/// **Arabic**
/// بطاقة باقة سريرية تعرض: الاسم، الوصف المختصر، السعر، وشارة المميزة وشارة "تم الشراء".
///
/// **Usage / الاستخدام**:
/// ```dart
/// PackageCard(package: packageEntity)
/// ```
class PackageCard extends ConsumerWidget {
  /// Creates a [PackageCard] for [package].
  const PackageCard({required this.package, super.key});

  /// The package to display.
  final PackageEntity package;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isPaymentEnabled = ref.watch(isPaymentEnabledProvider);
    final myPackagesAsync = ref.watch(myPackagesProvider);

    final isPurchased = myPackagesAsync.maybeWhen(
      data: (packages) => packages.any(
        (p) =>
            p.packageId == package.id &&
            p.status == PatientPackageStatus.active,
      ),
      orElse: () => false,
    );
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    final finalPrice = package.discountPercentage != null &&
            package.discountPercentage! > 0
        ? package.price * (1 - package.discountPercentage! / 100)
        : package.price;
    final hasDiscount =
        package.discountPercentage != null && package.discountPercentage! > 0;

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: InkWell(
        key: Key('package_card_${package.id}'),
        onTap: () async {
          if (isPurchased) {
            final patientPackage = myPackagesAsync.maybeWhen(
              data: (packages) => packages.firstWhere(
                (p) =>
                    p.packageId == package.id &&
                    p.status == PatientPackageStatus.active,
              ),
              orElse: () => null,
            );

            if (patientPackage != null) {
              await Navigator.push<void>(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => MyPackagesDetailPage(
                    patientPackageId: patientPackage.id,
                  ),
                ),
              );
              return;
            }
          }

          await Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => PackageDetailsPage(
                clinicId: package.clinicId,
                packageId: package.id,
              ),
            ),
          );
        },
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Badges row
                    if (package.isFeatured || isPurchased) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (package.isFeatured)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.amber,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.star,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'الأكثر اختيارًا',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (isPurchased)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.green,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.check_circle,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'تم الشراء',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],

                    // Package name
                    Text(
                      package.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Short description
                    Text(
                      package.shortDescription,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Price and Validity row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (isPaymentEnabled) ...[
                          // Price info
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'السعر',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.5),
                                  fontSize: 10,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    finalPrice.toStringAsFixed(0),
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    CurrencyConstants.sarArabic,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (hasDiscount) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      package.price.toStringAsFixed(0),
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: 0.4),
                                        decoration: TextDecoration.lineThrough,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ],
                        // Validity info
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'مدة الصلاحية',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.5),
                                fontSize: 10,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${package.validityDays} يوم',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                isRtl ? Icons.chevron_left : Icons.chevron_right,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
