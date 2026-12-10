import 'package:elajtech/core/constants/guard_strings.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/widgets/access_denied_widget.dart';
import 'package:elajtech/shared/widgets/app_loading_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// شاشة طلبات المختبر — قيد التطوير
/// Lab request screen — placeholder pending full UI implementation.
/// Usage: routed to from GoRouter `/lab-requests`.
class LabRequestScreen extends ConsumerWidget {
  const LabRequestScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);

    if (authState.isLoading) {
      if (kDebugMode) {
        debugPrint('[GUARD] decision: ${GuardDecision.loading.name}');
      }
      return const AppLoadingScreen();
    }

    final user = authState.user;

    if (user == null) {
      if (kDebugMode) {
        debugPrint('[GUARD] decision: ${GuardDecision.unauthenticated.name}');
      }
      return const AccessDeniedWidget();
    }

    if (!user.isActive) {
      if (kDebugMode) {
        debugPrint('[GUARD] decision: ${GuardDecision.inactive.name}');
      }
      return const AccessDeniedWidget(
        message: '$kAccountDisabledAr\n$kAccountDisabledEn',
      );
    }

    if (user.userType == UserType.admin) {
      if (kDebugMode) {
        debugPrint('[GUARD] decision: ${GuardDecision.wrongRole.name}');
      }
      return const AccessDeniedWidget();
    }

    if (kDebugMode) {
      debugPrint('[GUARD] decision: ${GuardDecision.authorized.name}');
    }

    return Scaffold(
      appBar: AppBar(title: const Text('طلبات المختبر')),
      body: const Center(child: Text('هذه الميزة قيد التطوير.')),
    );
  }
}
