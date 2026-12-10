import 'dart:async';

import 'package:elajtech/core/constants/guard_strings.dart';
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// ودجت رفض الوصول لشاشات البيانات الطبية المحمية (PHI)
/// Access-denied fallback widget for PHI screen route guards.
///
/// Displays a bilingual message and a navigation button.
/// Pass [message] to override the default bilingual access-denied text —
/// used by inactive-account guards to show [kAccountDisabledAr] / [kAccountDisabledEn].
///
/// Usage:
/// ```dart
/// // Default (generic access-denied):
/// return const AccessDeniedWidget();
///
/// // Inactive-account variant:
/// return const AccessDeniedWidget(
///   message: '$kAccountDisabledAr\n$kAccountDisabledEn',
/// );
/// ```
class AccessDeniedWidget extends StatelessWidget {
  const AccessDeniedWidget({super.key, this.message});

  /// Custom message overriding the default bilingual access-denied text.
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 64, color: AppColors.error),
                const SizedBox(height: 16),
                if (message != null)
                  Text(message!, textAlign: TextAlign.center)
                else ...[
                  const Text(kAccessDeniedAr, textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  const Text(kAccessDeniedEn, textAlign: TextAlign.center),
                ],
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      unawaited(
                        Navigator.of(context).pushNamedAndRemoveUntil(
                          '/',
                          (route) => false,
                        ),
                      );
                    }
                  },
                  child: const Text('رجوع'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
