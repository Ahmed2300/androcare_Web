import 'package:elajtech/core/constants/guard_strings.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/shared/models/emr_model.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/widgets/access_denied_widget.dart';
import 'package:elajtech/shared/widgets/app_loading_screen.dart';
import 'package:elajtech/shared/widgets/emr/emr_record_view.dart';
import 'package:elajtech/shared/widgets/feature_error_boundary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// شاشة تفاصيل السجل الطبي الإلكتروني
/// EMR details screen — displays full EMR record for any authenticated active non-admin user.
///
/// Guard order (FR-011): isLoading → unauthenticated → inactive → admin → authorized.
class EMRDetailsScreen extends ConsumerWidget {
  const EMRDetailsScreen({required this.emr, super.key});
  final EMRModel emr;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    if (authState.isLoading) return const AppLoadingScreen();
    final user = authState.user;
    if (user == null) return const AccessDeniedWidget();
    if (!user.isActive) {
      return const AccessDeniedWidget(
        message: '$kAccountDisabledAr\n$kAccountDisabledEn',
      );
    }
    if (user.userType == UserType.admin) return const AccessDeniedWidget();

    return FeatureErrorBoundary(
      screenName: 'EMRDetailsScreen',
      builder: (_) => Scaffold(
        appBar: AppBar(
          title: const Text('تفاصيل EMR'),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: EmrRecordView(
            record: emr,
            isReadOnly: false,
          ),
        ),
      ),
    );
  }
}
