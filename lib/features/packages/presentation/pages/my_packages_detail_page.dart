/// MyPackagesDetailPage — شاشة تفاصيل باقة المريض
///
/// تعرض هذه الشاشة تفاصيل باقة مشتراة واحدة: حالتها، تاريخ الانتهاء،
/// استخدام كل خدمة، والمستندات الطبية المرتبطة بها.
///
/// **English**: Detail screen for a single patient package purchase.
/// Uses [patientPackageDetailProvider] which combines entity + documents.
/// Shows per-service usage rows, a documents section with [PackageDocumentCard]
/// items, and a deactivated-clinic banner when applicable.
/// R2: notes field is NEVER shown.
///
/// **Spec**: tasks.md T050, spec.md §4.2, §9.10, §9.11, §9.14.
library;

import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/features/packages/domain/entities/package_document_entity.dart';
import 'package:elajtech/features/packages/domain/entities/patient_package_entity.dart';
import 'package:elajtech/features/packages/domain/entities/package_service_item.dart';
import 'package:elajtech/features/packages/domain/usecases/get_patient_package_details_usecase.dart';
import 'package:elajtech/features/packages/presentation/providers/my_packages_provider.dart';
import 'package:elajtech/features/packages/presentation/widgets/package_document_card.dart';
import 'package:elajtech/features/packages/presentation/widgets/package_status_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

/// Detail page for a single patient package.
///
/// **English**
/// Accepts [patientPackageId] and watches [patientPackageDetailProvider].
/// Shows entity details (status, dates, progress) and a list of linked
/// medical documents via [PackageDocumentCard].
/// Does NOT display the `notes` field (R2).
///
/// **Arabic**
/// شاشة تفاصيل باقة واحدة. تقرأ `patientPackageId` وتراقب المزوِّد المناسب.
/// تعرض حالة الباقة والتواريخ والتقدم والمستندات المرتبطة.
/// لا تعرض حقل `notes` أبدًا (R2).
class MyPackagesDetailPage extends ConsumerWidget {
  /// Creates [MyPackagesDetailPage].
  ///
  /// [patientPackageId]: the Firestore document ID of the patient package.
  const MyPackagesDetailPage({
    required this.patientPackageId,
    super.key,
  });

  /// The patient package document ID — معرف سجل الباقة المشتراة.
  final String patientPackageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(
      patientPackageDetailProvider(patientPackageId),
    );

    return Scaffold(
      appBar: AppBar(
        title: detailAsync.when(
          data: (details) => Text(
            details.entity.packageName.isNotEmpty
                ? details.entity.packageName
                : 'تفاصيل الباقة',
          ),
          loading: () => const Text('جاري التحميل...'),
          error: (error, stackTrace) => const Text('خطأ'),
        ),
      ),
      body: SafeArea(
        bottom: true,
        child: detailAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => _DetailErrorState(
            message: error.toString().replaceAll('Exception: ', ''),
            onRetry: () => ref.invalidate(
              patientPackageDetailProvider(patientPackageId),
            ),
          ),
          data: (details) => _DetailBody(details: details),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Redesigned Detail Screen components (Tabbed Layout, Custom Headers, and accessibility contrast)
// ─────────────────────────────────────────────────────────────────────────────

class _DetailBody extends StatelessWidget {
  const _DetailBody({required this.details});

  final PatientPackageDetailsResult details;

  @override
  Widget build(BuildContext context) {
    final entity = details.entity;
    final theme = Theme.of(context);

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          // Streamlined header (no duplicates, no margins/borders)
          _PackageDetailHeader(entity: entity),

          // TabBar with blue primary accents
          TabBar(
            indicatorColor: theme.colorScheme.primary,
            labelColor: theme.colorScheme.primary,
            unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
            labelStyle: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            unselectedLabelStyle: theme.textTheme.titleSmall,
            tabs: const [
              Tab(text: 'الخدمات والتفاصيل'),
              Tab(text: 'المستندات الطبية'),
            ],
          ),

          // Tab content area
          Expanded(
            child: TabBarView(
              children: [
                _ServicesInfoTab(entity: entity),
                _DocumentsTab(documents: details.documents),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A unified, streamlined header for the detail screen.
class _PackageDetailHeader extends StatelessWidget {
  const _PackageDetailHeader({required this.entity});

  final PatientPackageEntity entity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateFormatter = DateFormat.yMMMMd('ar');

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Category Badge + Status Badge Row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  entity.category.arabicLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Spacer(),
              PackageStatusBadge(status: entity.status),
            ],
          ),
          const SizedBox(height: 12),

          // Large Title
          Text(
            entity.packageName.isNotEmpty
                ? entity.packageName
                : 'باقة: ${entity.packageId}',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              fontSize: 22,
            ),
          ),
          const SizedBox(height: 12),

          // Dates with high contrast
          Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'تاريخ الشراء: ${dateFormatter.format(entity.purchaseDate)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.event_busy_outlined,
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'تاريخ الانتهاء: ${dateFormatter.format(entity.expiryDate)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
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

/// Tab 1: Services and package info breakdown
class _ServicesInfoTab extends StatelessWidget {
  const _ServicesInfoTab({required this.entity});

  final PatientPackageEntity entity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
      children: [
        // Package Description
        if (entity.description.isNotEmpty || entity.validityDays > 0) ...[
          const _SectionHeader(
            icon: Icons.info_outline,
            title: 'معلومات الباقة',
          ),
          const SizedBox(height: 8),
          if (entity.description.isNotEmpty) ...[
            _buildDescriptionWidget(context, entity.description),
            const SizedBox(height: 12),
          ],
          if (entity.validityDays > 0)
            Row(
              children: [
                Icon(
                  Icons.timer_outlined,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'مدة الصلاحية: ${entity.validityDays} يومًا',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 24),
        ],

        // Included Services
        if (entity.packageServices.isNotEmpty ||
            entity.servicesUsage.isNotEmpty) ...[
          const _SectionHeader(
            icon: Icons.assignment_turned_in_outlined,
            title: 'الخدمات المشمولة',
          ),
          const SizedBox(height: 8),
          ..._buildServiceUsageRows(context, entity),
        ],
        const SizedBox(height: 100), // Explicit bottom spacing
      ],
    );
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

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
          boxShadow: [
            BoxShadow(
              color: theme.colorScheme.shadow.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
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
            ...medicalTests.map((test) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 6, left: 8),
                        child: Icon(
                          Icons.circle,
                          size: 8,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          test,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
          ],
        ),
      );
    } else {
      final hasNewlines = desc.contains('\n');
      if (hasNewlines) {
        final lines = desc
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
            boxShadow: [
              BoxShadow(
                color: theme.colorScheme.shadow.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: lines
                .map((line) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 6, left: 8),
                            child: Icon(
                              Icons.circle,
                              size: 8,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              line,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurface,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ))
                .toList(),
          ),
        );
      }

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
          boxShadow: [
            BoxShadow(
              color: theme.colorScheme.shadow.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          desc,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface,
            height: 1.5,
          ),
        ),
      );
    }
  }

  List<Widget> _buildServiceUsageRows(BuildContext context, PatientPackageEntity entity) {
    final usageByServiceId = <String, ServiceUsageItem>{
      for (final usage in entity.servicesUsage) usage.serviceId: usage,
    };

    final renderedServiceIds = <String>{};
    final rows = <Widget>[];

    for (final service in entity.packageServices) {
      final usage = usageByServiceId[service.serviceId];
      renderedServiceIds.add(service.serviceId);

      rows.add(
        _ServiceUsageRow(
          displayName: service.displayName,
          used: usage?.usedCount ?? 0,
          total: service.quantity,
        ),
      );
    }

    for (final usage in entity.servicesUsage) {
      if (renderedServiceIds.contains(usage.serviceId)) {
        continue;
      }

      rows.add(
        _ServiceUsageRow(
          displayName: 'خدمة غير معروفة',
          used: usage.usedCount,
          total: 0,
        ),
      );
    }

    return rows;
  }
}

/// Tab 2: Linked treatment documents list
class _DocumentsTab extends StatelessWidget {
  const _DocumentsTab({required this.documents});

  final List<PackageDocumentEntity> documents;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
      children: [
        const _SectionHeader(
          icon: Icons.folder_shared_outlined,
          title: 'المستندات المرتبطة',
        ),
        const SizedBox(height: 8),
        if (documents.isEmpty)
          const _EmptyDocuments()
        else
          ...documents.map((doc) => PackageDocumentCard(document: doc)),
        const SizedBox(height: 100), // Explicit bottom spacing
      ],
    );
  }
}

/// Semantic Section Header Widget enforcing layout uniformity.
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// Individual service item consumption tracking row
class _ServiceUsageRow extends StatelessWidget {
  const _ServiceUsageRow({
    required this.displayName,
    required this.used,
    required this.total,
  });

  final String displayName;
  final int used;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = total > 0 ? (used / total).clamp(0.0, 1.0) : 0.0;
    final isFull = used >= total && total > 0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
          boxShadow: [
            BoxShadow(
              color: theme.colorScheme.shadow.withValues(alpha: 0.05),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isFull ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 18,
                  color: isFull ? AppleColors.emerald : theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    displayName,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    '$used / $total',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isFull ? AppleColors.emerald : theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(
                  isFull ? AppleColors.emerald : theme.colorScheme.primary,
                ),
                minHeight: 6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Clean empty documents section with proper color contrast.
class _EmptyDocuments extends StatelessWidget {
  const _EmptyDocuments();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.folder_open_outlined,
              size: 56,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              'لا توجد مستندات مرتبطة بهذه الباقة بعد',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant, // Readable WCAG-compliant contrast
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _DetailErrorState
// ─────────────────────────────────────────────────────────────────────────────

class _DetailErrorState extends StatelessWidget {
  const _DetailErrorState({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 56, color: AppColors.error),
            const SizedBox(height: 16),
            Text(
              'تعذَّر تحميل تفاصيل الباقة',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondaryLight,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Full-screen document viewer wrapper — used when tapping a document card
// ─────────────────────────────────────────────────────────────────────────────

/// Opens a document in full-screen based on its `fileUrl`.
///
/// **English**: Simple webview-less viewer — opens URL via url_launcher.
/// For a richer in-app viewer (PDF/image), integrate a dedicated package later.
///
/// **Arabic**: فتح المستند خارجيًا (عبر url_launcher). يمكن توسيعه لاحقًا.
class DocumentFullScreenPage extends StatelessWidget {
  /// Creates [DocumentFullScreenPage].
  const DocumentFullScreenPage({
    required this.document,
    super.key,
  });

  /// The document to display — المستند المراد عرضه.
  final PackageDocumentEntity document;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(document.title),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.insert_drive_file_outlined,
                size: 80,
                color: AppColors.primary,
              ),
              const SizedBox(height: 16),
              Text(
                document.title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                document.documentType.arabicLabel,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              PackageDocumentCard(document: document),
            ],
          ),
        ),
      ),
    );
  }
}
