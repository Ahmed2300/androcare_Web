import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:elajtech/core/constants/currency_constants.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

enum _PaymentViewState { pending, success, failed }

const Color _warningAmber = Color(0xFFD97706);

/// شاشة عرض بوابة الدفع داخل التطبيق (WebView للموبايل / Interactive Checkout للويب)
///
/// **English**: Payment checkout screen.
/// - Mobile: In-app WebView to complete payment and intercept redirects.
/// - Web: Interactive Checkout Card that guarantees 100% reliable tab opening
///   via synchronous user action, prevents browser pop-up blocking, tracks
///   real-time status from Firestore, polls Cloud Functions, and auto-redirects.
class PaymentWebViewScreen extends StatefulWidget {
  const PaymentWebViewScreen({
    required this.initialUrl,
    this.appointmentId,
    this.patientPackageId,
    this.doctorName,
    this.fee,
    this.currency,
    this.serviceTitle,
    super.key,
  });

  final String initialUrl;
  final String? appointmentId;
  final String? patientPackageId;
  final String? doctorName;
  final double? fee;
  final String? currency;
  final String? serviceTitle;

  @override
  State<PaymentWebViewScreen> createState() => _PaymentWebViewScreenState();
}

class _PaymentWebViewScreenState extends State<PaymentWebViewScreen>
    with WidgetsBindingObserver {
  WebViewController? _controller;
  int _loadingProgress = 0;
  bool _isLoading = true;
  bool _hasPopped = false;
  bool _hasOpenedTab = false;
  bool _isVerifyingManual = false;
  _PaymentViewState _paymentState = _PaymentViewState.pending;

  String? _doctorName;
  double? _fee;
  String? _currency;
  String? _serviceTitle;

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _statusSubscription;
  Timer? _contentCheckTimer;
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();

    _doctorName = widget.doctorName;
    _fee = widget.fee;
    final initialCurrency = widget.currency;
    _currency = initialCurrency != null ? CurrencyConstants.codeFor(initialCurrency) : null;
    _serviceTitle = widget.serviceTitle;

    if (kIsWeb) {
      WidgetsBinding.instance.addObserver(this);
      // Attempt polite auto-launch once on web startup
      unawaited(_attemptAutoLaunchWeb());
      // Poll verification every 6 seconds on web
      _pollingTimer = Timer.periodic(const Duration(seconds: 6), (_) {
        unawaited(_verifyPaymentDirectly());
      });
    } else {
      _controller = WebViewController();
      unawaited(_controller!.setJavaScriptMode(JavaScriptMode.unrestricted));
      unawaited(_controller!.setBackgroundColor(const Color(0x00000000)));
      unawaited(
        _controller!.setNavigationDelegate(
          NavigationDelegate(
            onProgress: (int progress) {
              if (mounted && !_hasPopped) {
                setState(() {
                  _loadingProgress = progress;
                  if (progress >= 100) {
                    _isLoading = false;
                  }
                });
              }
            },
            onPageStarted: (String url) {
              if (mounted && !_hasPopped) {
                setState(() {
                  _isLoading = true;
                });
              }
              _checkRedirect(url);
            },
            onPageFinished: (String url) {
              if (mounted && !_hasPopped) {
                setState(() {
                  _isLoading = false;
                });
                unawaited(_checkPageContent());
              }
              _checkRedirect(url);
            },
            onWebResourceError: (WebResourceError error) {
              debugPrint('⚠️ [Payment WebView] Error: ${error.description}');
            },
            onNavigationRequest: (NavigationRequest request) {
              if (_checkRedirect(request.url)) {
                return NavigationDecision.prevent;
              }
              return NavigationDecision.navigate;
            },
          ),
        ),
      );
      unawaited(
        _controller!.loadRequest(Uri.parse(widget.initialUrl)),
      );

      _contentCheckTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        unawaited(_checkPageContent());
      });
    }

    final firestore = FirebaseFirestore.instanceFor(
      app: Firebase.app(),
      databaseId: 'elajtech',
    );

    if (widget.appointmentId != null) {
      _statusSubscription = firestore
          .collection('appointments')
          .doc(widget.appointmentId)
          .snapshots()
          .listen((snapshot) {
        if (snapshot.exists && mounted && !_hasPopped) {
          final data = snapshot.data();
          if (data != null && mounted) {
            final docName = data['doctorName'] as String?;
            final docFee = (data['fee'] as num?)?.toDouble();
            final docCurrency = data['currency'] as String?;
            final docType = data['type'] as String?;

            setState(() {
              _doctorName ??= docName;
              _fee ??= docFee;
              if (_currency == null && docCurrency != null) {
                _currency = CurrencyConstants.codeFor(docCurrency);
              }
              _serviceTitle ??= docType == 'video' ? 'استشارة طبية مرئية' : 'استشارة طبية بالعيادة';
            });
          }

          final status = data?['paymentStatus'];
          if (status == 'paid') {
            debugPrint('ℹ️ [Payment WebView] Firestore stream detected payment success.');
            _handleSuccess();
          } else if (status == 'failed' || status == 'expired') {
            debugPrint('ℹ️ [Payment WebView] Firestore stream detected payment failure/expiry.');
            _handleFailure();
          }
        }
      });
    } else if (widget.patientPackageId != null) {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId != null) {
        _statusSubscription = firestore
            .collection('patients')
            .doc(userId)
            .collection('packages')
            .doc(widget.patientPackageId)
            .snapshots()
            .listen((snapshot) {
          if (snapshot.exists && mounted && !_hasPopped) {
            final data = snapshot.data();
            if (data != null && mounted) {
              final pkgName = data['packageName'] as String?;
              final pkgPrice = (data['price'] as num?)?.toDouble();
              final pkgCurrency = data['currency'] as String?;

              setState(() {
                _serviceTitle ??= pkgName;
                _fee ??= pkgPrice;
                if (_currency == null && pkgCurrency != null) {
                  _currency = CurrencyConstants.codeFor(pkgCurrency);
                }
              });
            }

            final status = data?['status'];
            if (status == 'ACTIVE') {
              debugPrint('ℹ️ [Payment WebView] Firestore stream detected package activation.');
              _handleSuccess();
            } else if (status == 'EXPIRED') {
              debugPrint('ℹ️ [Payment WebView] Firestore stream detected package payment failure/expiry.');
              _handleFailure();
            }
          }
        });
      }
    }
  }

  Future<void> _attemptAutoLaunchWeb() async {
    try {
      final launched = await launchUrl(
        Uri.parse(widget.initialUrl),
        webOnlyWindowName: '_blank',
      );
      if (launched && mounted) {
        setState(() => _hasOpenedTab = true);
      }
    } on Exception catch (e) {
      debugPrint('ℹ️ [Payment WebView] Auto-launch prevented by browser pop-up policy: $e');
    }
  }

  void _launchFawaterakTab() {
    setState(() => _hasOpenedTab = true);
    // Direct synchronous call inside user gesture handler:
    // Zero await before launchUrl, guaranteeing browser pop-up blockers never block it.
    unawaited(
      launchUrl(
        Uri.parse(widget.initialUrl),
        webOnlyWindowName: '_blank',
      ),
    );
  }

  void _handleSuccess() {
    if (_hasPopped || !mounted) return;
    _hasPopped = true;
    _pollingTimer?.cancel();
    unawaited(_statusSubscription?.cancel());

    if (kIsWeb) {
      setState(() => _paymentState = _PaymentViewState.success);
      Future<void>.delayed(const Duration(milliseconds: 1400), () {
        if (mounted) {
          Navigator.of(context).pop('https://elajtech-fc804.web.app/payment-success.html');
        }
      });
    } else {
      Navigator.of(context).pop('https://elajtech-fc804.web.app/payment-success.html');
    }
  }

  void _handleFailure() {
    if (_hasPopped || !mounted) return;
    _pollingTimer?.cancel();
    if (kIsWeb) {
      setState(() => _paymentState = _PaymentViewState.failed);
    } else {
      _hasPopped = true;
      Navigator.of(context).pop('https://elajtech-fc804.web.app/payment-fail.html');
    }
  }

  Future<void> _verifyPaymentDirectly({bool showUserFeedback = false}) async {
    if (!mounted || _hasPopped) return;
    if (showUserFeedback) {
      setState(() => _isVerifyingManual = true);
    }
    try {
      final functions = FirebaseFunctions.instanceFor(region: 'europe-west1');
      if (widget.appointmentId != null) {
        final result = await functions
            .httpsCallable('verifyAppointmentFawaterkPayment')
            .call<Map<String, dynamic>>({
          'appointmentId': widget.appointmentId,
        });
        final status = result.data['paymentStatus'] ?? result.data['status'];
        if (status == 'paid' && mounted && !_hasPopped) {
          _handleSuccess();
          return;
        } else if ((status == 'failed' || status == 'expired') && mounted && !_hasPopped) {
          _handleFailure();
          return;
        }
      } else if (widget.patientPackageId != null) {
        final result = await functions
            .httpsCallable('verifyPackageFawaterkPayment')
            .call<Map<String, dynamic>>({
          'patientPackageId': widget.patientPackageId,
        });
        final status = result.data['status'];
        if (status == 'ACTIVE' && mounted && !_hasPopped) {
          _handleSuccess();
          return;
        } else if (status == 'EXPIRED' && mounted && !_hasPopped) {
          _handleFailure();
          return;
        }
      }

      if (showUserFeedback && mounted && !_hasPopped) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('جاري التحقق... لم يتم تأكيد السداد بعد من بوابة الدفع.'),
            duration: Duration(seconds: 3),
            backgroundColor: _warningAmber,
          ),
        );
      }
    } on Exception catch (e) {
      debugPrint('⚠️ [Payment WebView] Payment verification failed: $e');
      if (showUserFeedback && mounted && !_hasPopped) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر التحقق من حالة الدفع حالياً، يرجى المحاولة بعد قليل.'),
            duration: Duration(seconds: 3),
            backgroundColor: AppleColors.danger,
          ),
        );
      }
    } finally {
      if (showUserFeedback && mounted) {
        setState(() => _isVerifyingManual = false);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!kIsWeb || state != AppLifecycleState.resumed || _hasPopped) return;
    unawaited(_verifyPaymentDirectly());
  }

  @override
  void dispose() {
    if (kIsWeb) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _pollingTimer?.cancel();
    unawaited(_statusSubscription?.cancel());
    _contentCheckTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkPageContent() async {
    if (!mounted || _hasPopped) return;
    if (kIsWeb || _controller == null) return;
    try {
      final result = await _controller!.runJavaScriptReturningResult('document.body.innerText');
      final pageContent = result.toString();

      if (pageContent.contains('تم تأكيد الدفع') ||
          pageContent.contains('تم إرسال الإيصال') ||
          pageContent.contains('Payment Confirmed') ||
          pageContent.contains('Receipt Sent') ||
          pageContent.contains('Invoice Paid')) {
        debugPrint('ℹ️ [Payment WebView] Detected success text in page content. Auto-closing webview.');
        _handleSuccess();
      } else if (pageContent.contains('فشلت عملية الدفع') ||
                 pageContent.contains('Payment Failed') ||
                 pageContent.contains('failed to process payment') ||
                 pageContent.contains('Failed to process payment')) {
        debugPrint('ℹ️ [Payment WebView] Detected fail text in page content. Auto-closing webview.');
        _handleFailure();
      }
    } on Exception catch (e) {
      debugPrint('⚠️ [Payment WebView] JavaScript content check error: $e');
    }
  }

  bool _checkRedirect(String url) {
    if (_hasPopped) return true;

    final lowerUrl = url.toLowerCase();

    try {
      final uri = Uri.parse(url);
      final host = uri.host.toLowerCase();
      final path = uri.path.toLowerCase();

      if (host == 'elajtech-fc804.web.app') {
        if (path.contains('payment-success.html')) {
          _handleSuccess();
          return true;
        }
        if (path.contains('payment-fail.html')) {
          _handleFailure();
          return true;
        }
        if (path.contains('payment-pending.html')) {
          _hasPopped = true;
          debugPrint('ℹ️ [Payment WebView] Intercepted PENDING redirect URL: $url');
          if (mounted) {
            Navigator.of(context).pop('payment-pending.html');
          }
          return true;
        }
      }
    } on Exception catch (e) {
      debugPrint('⚠️ [Payment WebView] Error parsing redirect URL: $e');
    }

    if (lowerUrl.startsWith('https://elajtech-fc804.web.app/payment-success.html') ||
        lowerUrl.startsWith('http://elajtech-fc804.web.app/payment-success.html')) {
      _handleSuccess();
      return true;
    }

    if (lowerUrl.startsWith('https://elajtech-fc804.web.app/payment-fail.html') ||
        lowerUrl.startsWith('http://elajtech-fc804.web.app/payment-fail.html')) {
      _handleFailure();
      return true;
    }

    if (lowerUrl.startsWith('https://elajtech-fc804.web.app/payment-pending.html') ||
        lowerUrl.startsWith('http://elajtech-fc804.web.app/payment-pending.html')) {
      _hasPopped = true;
      debugPrint('ℹ️ [Payment WebView] Intercepted PENDING redirect URL (fallback): $url');
      if (mounted) {
        Navigator.of(context).pop('payment-pending.html');
      }
      return true;
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppleColors.scaffoldBg,
      appBar: AppBar(
        title: const Text('إتمام عملية الدفع'),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: kIsWeb ? _buildWebCheckoutBody() : _buildMobileWebViewBody(),
    );
  }

  Widget _buildWebCheckoutBody() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: _paymentState == _PaymentViewState.success
                ? _buildWebSuccessCard()
                : _paymentState == _PaymentViewState.failed
                    ? _buildWebFailedCard()
                    : _buildWebPendingCard(),
          ),
        ),
      ),
    );
  }

  Widget _buildWebPendingCard() {
    final currencyDisplay = _currency ?? 'ر.س';
    final feeDisplay = _fee?.toStringAsFixed(0) ?? widget.fee?.toStringAsFixed(0);

    return Container(
      key: const ValueKey('pending_card'),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppleColors.card,
        borderRadius: BorderRadius.circular(AppleRadius.hero),
        border: Border.all(color: AppleColors.border),
        boxShadow: AppleShadows.hero(),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header icon & branding
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppleColors.accent.withValues(alpha: 0.12),
              ),
              child: const Icon(
                Icons.shield_outlined,
                color: AppleColors.accent,
                size: 38,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'بوابة الدفع الآمنة — فواتيرك',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppleColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'سداد إلكتروني معتمد ومشفر بأعلى معايير الأمان المصرفي',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: AppleColors.textSecondary,
            ),
          ),
          const SizedBox(height: 24),

          // Invoice Details Box
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppleColors.scaffoldBg,
              borderRadius: BorderRadius.circular(AppleRadius.card),
              border: Border.all(color: AppleColors.border),
            ),
            child: Column(
              children: [
                if (_serviceTitle != null) ...[
                  _buildInvoiceRow('نوع الخدمة', _serviceTitle!),
                  const Divider(height: 16),
                ],
                if (_doctorName != null) ...[
                  _buildInvoiceRow('مقدم الخدمة', 'د. $_doctorName'),
                  const Divider(height: 16),
                ],
                if (feeDisplay != null) ...[
                  _buildInvoiceRow(
                    'المبلغ الإجمالي',
                    '$feeDisplay $currencyDisplay',
                    isEmphasized: true,
                  ),
                  const Divider(height: 16),
                ],
                _buildInvoiceRow(
                  'حالة الفاتورة',
                  'بانتظار إتمام السداد',
                  badgeColor: _warningAmber,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Primary Action: Synchronous Direct Open
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _launchFawaterakTab,
              icon: const Icon(Icons.open_in_new_rounded, size: 20),
              label: Text(
                _hasOpenedTab
                    ? 'إعادة فتح صفحة الدفع (فواتيرك) ↗'
                    : 'المتابعة إلى صفحة الدفع الآن ↗',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleColors.accent,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppleRadius.chip),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'ستفتح صفحة الدفع في تبويب جديد لإدخال بيانات البطاقة والـ OTP بأمان.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppleColors.textSecondary),
          ),
          const SizedBox(height: 20),

          // Real-time verification notice
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppleColors.accent,
                ),
              ),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'نظامنا يتابع حالة السداد لحظياً وبشكل تلقائي...',
                  style: TextStyle(fontSize: 13, color: AppleColors.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Manual check button
          SizedBox(
            height: 44,
            child: OutlinedButton.icon(
              onPressed: _isVerifyingManual
                  ? null
                  : () => unawaited(_verifyPaymentDirectly(showUserFeedback: true)),
              icon: _isVerifyingManual
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppleColors.accent,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded, size: 18),
              label: const Text(
                'لقد أتممت الدفع / تحديث الحالة الآن',
                style: TextStyle(fontSize: 14),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppleColors.accent,
                side: const BorderSide(color: AppleColors.accent),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppleRadius.chip),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Cancel / Back
          Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'إلغاء والعودة لصفحة الحجز',
                style: TextStyle(color: AppleColors.textSecondary, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWebSuccessCard() {
    return Container(
      key: const ValueKey('success_card'),
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: AppleColors.card,
        borderRadius: BorderRadius.circular(AppleRadius.hero),
        border: Border.all(color: AppleColors.emerald.withValues(alpha: 0.3)),
        boxShadow: AppleShadows.hero(),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppleColors.emeraldBg,
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              color: AppleColors.emerald,
              size: 48,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'تم تأكيد الدفع بنجاح!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: AppleColors.emerald,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'تم تأكيد حجزك في النظام بنجاح. جاري توجيهك الآن...',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: AppleColors.textSecondary,
            ),
          ),
          const SizedBox(height: 24),
          const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppleColors.emerald,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWebFailedCard() {
    return Container(
      key: const ValueKey('failed_card'),
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: AppleColors.card,
        borderRadius: BorderRadius.circular(AppleRadius.hero),
        border: Border.all(color: AppleColors.danger.withValues(alpha: 0.3)),
        boxShadow: AppleShadows.hero(),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppleColors.dangerBg,
            ),
            child: const Icon(
              Icons.error_outline_rounded,
              color: AppleColors.danger,
              size: 48,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'تعذر إتمام عملية الدفع',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppleColors.danger,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'لم يتم تأكيد السداد أو انتهت صلاحية الفاتورة. يمكنك المحاولة مجدداً.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: AppleColors.textSecondary,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: () {
                setState(() => _paymentState = _PaymentViewState.pending);
                _launchFawaterakTab();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('إعادة المحاولة وفتح صفحة الدفع'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleColors.accent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppleRadius.chip),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء والعودة لصفحة الحجز'),
          ),
        ],
      ),
    );
  }

  Widget _buildInvoiceRow(
    String label,
    String value, {
    bool isEmphasized = false,
    Color? badgeColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            color: AppleColors.textSecondary,
          ),
        ),
        if (badgeColor != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppleRadius.chip),
              border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
            ),
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: badgeColor,
              ),
            ),
          )
        else
          Text(
            value,
            style: TextStyle(
              fontSize: isEmphasized ? 16 : 13,
              fontWeight: isEmphasized ? FontWeight.bold : FontWeight.w600,
              color: isEmphasized ? AppleColors.accent : AppleColors.textPrimary,
            ),
          ),
      ],
    );
  }

  Widget _buildMobileWebViewBody() {
    return Stack(
      children: [
        WebViewWidget(controller: _controller!),
        if (_isLoading)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              value: _loadingProgress / 100.0,
              backgroundColor: Colors.transparent,
              valueColor: const AlwaysStoppedAnimation<Color>(AppleColors.accent),
            ),
          ),
      ],
    );
  }
}
