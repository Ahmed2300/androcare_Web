import 'package:elajtech/shared/widgets/app_loading_screen.dart';
import 'package:flutter/material.dart';

/// Loads a deferred Dart library on demand before building its target widget.
///
/// يحمّل مكتبة Dart مؤجلة عند الحاجة فقط قبل بناء الواجهة المستهدفة لتقليل حجم الحزمة الأولية.
///
/// Usage / الاستخدام:
/// ```dart
/// DeferredWidget(
///   loadLibrary: admin_dash.loadLibrary,
///   builder: () => admin_dash.AdminDashboardScreen(),
/// )
/// ```
class DeferredWidget extends StatefulWidget {
  const DeferredWidget({
    required this.loadLibrary,
    required this.builder,
    super.key,
  });

  /// Reference to the deferred import's `loadLibrary` function.
  final Future<void> Function() loadLibrary;

  /// Builder invoked after [loadLibrary] completes.
  final Widget Function() builder;

  @override
  State<DeferredWidget> createState() => _DeferredWidgetState();
}

class _DeferredWidgetState extends State<DeferredWidget> {
  late Future<void> _loadFuture;

  @override
  void initState() {
    super.initState();
    _loadFuture = widget.loadLibrary();
  }

  @override
  void didUpdateWidget(covariant DeferredWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loadLibrary != widget.loadLibrary) {
      _loadFuture = widget.loadLibrary();
    }
  }

  void _retry() {
    setState(() {
      _loadFuture = widget.loadLibrary();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _loadFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          if (snapshot.hasError) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.cloud_off_rounded,
                          size: 48,
                          color: Colors.redAccent,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'تعذر تحميل الصفحة، تحقق من اتصالك بالإنترنت',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _retry,
                          child: const Text('إعادة المحاولة'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }
          return widget.builder();
        }
        return const AppLoadingScreen();
      },
    );
  }
}
