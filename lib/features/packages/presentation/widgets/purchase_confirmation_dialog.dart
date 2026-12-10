/// PurchaseConfirmationDialog — حوار تأكيد الشراء
///
/// يعرض هذا الحوار تأكيداً للمستخدم قبل بدء عملية الشراء الفعلي.
///
/// **English**: Dialog to confirm purchase before redirecting to payment.
/// Informs the user that they will be directed to the payment gateway.
///
/// **Spec**: spec.md §7.3, tasks.md T011.
library;

import 'package:flutter/material.dart';

/// A centered dialog explaining that the purchase is about to start.
/// Includes both Arabic and English text to satisfy medical and technical requirements.
///
/// **Arabic**: حوار منبثق يُعلم المستخدم ببدء الشراء الفعلي.
///
/// **Usage / الاستخدام**:
/// ```dart
/// final confirmed = await PurchaseConfirmationDialog.show(context);
/// if (confirmed ?? false) {
///   // proceed with use case call
/// }
/// ```
class PurchaseConfirmationDialog extends StatelessWidget {
  /// Creates a [PurchaseConfirmationDialog].
  ///
  /// **Arabic**: يُنشئ كائن [PurchaseConfirmationDialog].
  const PurchaseConfirmationDialog({super.key});

  /// Shows the dialog and returns true if confirmed.
  ///
  /// **Arabic**: يعرض الحوار ويُعيد `true` في حال التأكيد.
  static Future<bool?> show(BuildContext context) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const PurchaseConfirmationDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      elevation: 12,
      backgroundColor: Colors.transparent, // Transparent to allow custom background
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Image Area with soft background
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.05),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Image.asset(
                  'assets/images/simple_medical_package.png',
                  height: 140,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  // Title
                  Text(
                    'إتمام عملية الشراء',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  
                  // Description
                  Text(
                    'أنت على وشك الانتقال إلى بوابة الدفع الآمنة لإتمام اشتراكك في هذه الباقة. يرجى التأكد من جاهزية وسيلة الدفع الخاصة بك.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.6,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  
                  const SizedBox(height: 32),
                  
                  // Action Buttons
                  Row(
                    children: [
                      Expanded(
                        flex: 1,
                        child: TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            'إلغاء',
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
                          ),
                          child: const Text(
                            'المتابعة للدفع',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
