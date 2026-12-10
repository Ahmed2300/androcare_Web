import 'package:flutter/material.dart';

/// Marker wrapper for admin screens.
///
/// Flutter routes widget build failures through the global [ErrorWidget.builder],
/// which is configured in `main.dart`. This wrapper keeps admin screens explicit
/// and allows future local handling without changing every screen again.
class AdminScreenBoundary extends StatelessWidget {
  const AdminScreenBoundary({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Localized fallback for protected admin-only routes.
class AccessDeniedWidget extends StatelessWidget {
  const AccessDeniedWidget({super.key});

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
                const Icon(Icons.lock_outline, size: 64, color: Colors.red),
                const SizedBox(height: 16),
                const Text(
                  'غير مصرح بالوصول',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'هذه الصفحة محجوزة للمسؤولين فقط',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => Navigator.of(
                    context,
                  ).pushNamedAndRemoveUntil('/', (route) => false),
                  child: const Text('الصفحة الرئيسية'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
