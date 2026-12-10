import 'dart:async';


import 'package:elajtech/core/constants/currency_constants.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/providers/appointments_provider.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:elajtech/features/patient/appointments/presentation/screens/payment_webview_screen.dart';
import 'package:elajtech/features/patient/appointments/presentation/widgets/payment_success_dialog.dart';
import 'package:elajtech/features/patient/navigation/presentation/screens/patient_main_screen.dart';

class PaymentStatusScreen extends ConsumerStatefulWidget {
  const PaymentStatusScreen({
    required this.appointmentId,
    required this.patientId,
    required this.paymentUrl,
    required this.doctorName,
    required this.fee,
    this.resultUrl,
    super.key,
  });

  final String appointmentId;
  final String patientId;
  final String paymentUrl;
  final String doctorName;
  final double fee;
  final String? resultUrl;

  @override
  ConsumerState<PaymentStatusScreen> createState() => _PaymentStatusScreenState();
}

class _PaymentStatusScreenState extends ConsumerState<PaymentStatusScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  Timer? _statusCheckTimer;
  bool _isChecking = false;
  bool _dialogShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pulseController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );
    unawaited(_pulseController.repeat(reverse: true));

    _pulseAnimation = Tween<double>(begin: 1, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // الويب هوك قد يتأخر أو يفشل: استعلم فواتيرك مباشرة كل 10 ثوان (سحبياً)
    // حتى يتحول الموعد إلى paid خلال ثوانٍ من الدفع حتى لو فاتنا الويب هوك.
    _statusCheckTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _checkStatusManually(forceVerify: true),
    );

    // Trigger status check immediately to check if payment was completed.
    // Skip redundant Cloud Function verification when fee == 0 and payment was
    // already bypassed/marked paid server-side.
    final isAlreadyBypassedFree = widget.fee <= 0 &&
        (widget.resultUrl?.contains('payment-success.html') ?? false);
    if (!isAlreadyBypassedFree) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_checkStatusManually(forceVerify: true));
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pulseController.dispose();
    _statusCheckTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // عودة المستخدم من تبويب الدفع الخارجي: تحقق فوراً من فواتيرك
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkStatusManually(forceVerify: true));
    }
  }

  Future<void> _checkStatusManually({bool forceVerify = false}) async {
    if (_isChecking || !mounted) return;
    setState(() => _isChecking = true);
    try {
      if (forceVerify) {
        await _verifyPaymentWithCloudFunction();
      }
      if (!mounted) return;
      await ref.read(appointmentsProvider.notifier).loadForPatient(widget.patientId);
    } finally {
      if (mounted) {
        setState(() => _isChecking = false);
      }
    }
  }

  Future<void> _verifyPaymentWithCloudFunction() async {
    try {
      final functions = FirebaseFunctions.instanceFor(region: 'europe-west1');
      await functions
          .httpsCallable('verifyAppointmentFawaterkPayment')
          .call<Map<String, dynamic>>({
        'appointmentId': widget.appointmentId,
      });
    } on Exception catch (e) {
      debugPrint('⚠️ [PaymentStatus] verifyAppointmentFawaterkPayment failed: $e');
    }
  }

  // Note: _markAsPaidDirectly has been removed to secure the payment confirmation flow.
  // The app now relies exclusively on server-side webhook confirmations to update
  // the appointment payment status in Firestore, preventing client-side status spoofing.


  Future<void> _cancelBookingDirectly() async {
    final firestore = FirebaseFirestore.instanceFor(
      app: Firebase.app(),
      databaseId: 'elajtech',
    );
    try {
      // 1. Update appointment status in Firestore
      await firestore
          .collection('appointments')
          .doc(widget.appointmentId)
          .update({
        'paymentStatus': 'expired',
        'status': 'cancelled',
      });

      // 2. Fetch the appointment to get doctorId and timestamp for slot lock update
      final doc = await firestore
          .collection('appointments')
          .doc(widget.appointmentId)
          .get();
      if (doc.exists) {
        final data = doc.data();
        final timestamp = data?['appointmentTimestamp'] as Timestamp?;
        final doctorId = data?['doctorId'] as String?;
        if (timestamp != null && doctorId != null) {
          final slotId = '${doctorId}_${timestamp.millisecondsSinceEpoch}';
          try {
            await firestore
                .collection('appointment_slots')
                .doc(slotId)
                .delete();
          } on Exception catch (_) {}
        }
      }
    } on Exception catch (e) {
      debugPrint('Error cancelling booking directly: $e');
    }
    // Also trigger manual refresh to update Riverpod state
    if (!mounted) return;
    try {
      await ref.read(appointmentsProvider.notifier).loadForPatient(widget.patientId);
    } on Exception catch (_) {}
  }

  void _showSuccessDialogOnce(AppointmentModel appointment) {
    _showSuccessDialogDirect(appointment.paymentInvoiceId, appointment.currency);
  }

  /// Shows the success dialog directly without depending on the stream.
  /// This is called both from _markAsPaidDirectly (after Firestore update)
  /// and from _showSuccessDialogOnce (when the stream eventually delivers).
  void _showSuccessDialogDirect(String? invoiceId, [String? currency]) {
    if (_dialogShown || !mounted) return;
    _dialogShown = true;
    _statusCheckTimer?.cancel();
    final tabNotifier = ref.read(patientMainTabProvider.notifier);

    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return PaymentSuccessDialog(
          doctorName: widget.doctorName,
          fee: widget.fee,
          invoiceId: invoiceId ?? 'جاري التوليد...',
          currency: currency,
          onGoToAppointments: () {
            tabNotifier.state = 2;
            Navigator.of(dialogContext).popUntil((route) => route.isFirst);
          },
          onGoToHome: () {
            tabNotifier.state = 0;
            Navigator.of(dialogContext).popUntil((route) => route.isFirst);
          },
        );
      },
    ),);
  }

  Future<void> _launchPaymentUrl() async {
    final resultUrl = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (context) => PaymentWebViewScreen(
          initialUrl: widget.paymentUrl,
          appointmentId: widget.appointmentId,
          doctorName: widget.doctorName,
          fee: widget.fee,
        ),
      ),
    );

    if (!mounted) return;

    if (resultUrl != null && resultUrl.contains('payment-success.html')) {
      debugPrint('ℹ️ [PaymentStatus] Payment success redirect detected.');
      unawaited(_checkStatusManually(forceVerify: true));
    } else if (resultUrl != null && resultUrl.contains('payment-fail.html')) {
      debugPrint('ℹ️ [PaymentStatus] Payment failed redirect detected.');
      unawaited(_checkStatusManually());
    }
  }

  @override
  Widget build(BuildContext context) {
    final appointmentsAsync = ref.watch(patientAppointmentsStreamProvider(widget.patientId));

    // Determine if it is already paid
    var isAlreadyPaid = false;
    var isAlreadyFailed = false;
    final appts = appointmentsAsync.value;
    if (appts != null) {
      for (final apt in appts) {
        if (apt.id == widget.appointmentId) {
          if (apt.paymentStatus == 'paid') {
            isAlreadyPaid = true;
          }
          if (apt.paymentStatus == 'failed' ||
              apt.paymentStatus == 'expired' ||
              apt.status == AppointmentStatus.cancelled) {
            isAlreadyFailed = true;
          }
          break;
        }
      }
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        
        // If it's not paid yet and not marked failed/expired, we should cancel the booking lock first.
        if (!isAlreadyPaid && !isAlreadyFailed) {
          if (mounted) {
            setState(() => _isChecking = true);
          }
          await _cancelBookingDirectly();
          if (mounted) {
            setState(() => _isChecking = false);
          }
        }
        
        if (context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        body: appointmentsAsync.when(
          loading: () => const Center(
            child: CircularProgressIndicator(color: AppleColors.accent),
          ),
          error: (err, _) => Center(
            child: Text('خطأ في تحميل بيانات الموعد: $err'),
          ),
          data: (appointments) {
            // Find our specific appointment
            AppointmentModel? appointment;
            final matches = appointments.where((apt) => apt.id == widget.appointmentId);
            if (matches.isNotEmpty) {
              appointment = matches.first;
            }
  
            final paymentStatus = appointment?.paymentStatus ?? 'unpaid';
            final appointmentStatus = appointment?.status;
  
            // Determine flow state
            final isPaid = paymentStatus == 'paid';
            final isFailed = paymentStatus == 'failed' ||
                paymentStatus == 'expired' ||
                appointmentStatus == AppointmentStatus.cancelled;
  
            // Show successful payment dialog once
            if (isPaid && appointment != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _showSuccessDialogOnce(appointment!);
              });
            }
  
            return Container(
              width: double.infinity,
              color: AppleColors.scaffoldBg,
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                        ),
                        child: IntrinsicHeight(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Spacer(),

                                // ── Status Card: icon + title/description + summary ──
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(24),
                                  decoration: BoxDecoration(
                                    color: AppleColors.card,
                                    borderRadius:
                                        BorderRadius.circular(AppleRadius.hero),
                                    border: Border.all(color: AppleColors.border),
                                    boxShadow: AppleShadows.hero(),
                                  ),
                                  child: Column(
                                    children: [
                                      // ── Visual Status Indicator with Pulse Animation ──
                                      ScaleTransition(
                                        scale: isFailed ? const AlwaysStoppedAnimation(1) : _pulseAnimation,
                                        child: Container(
                                          width: 120,
                                          height: 120,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: isPaid
                                                ? AppleColors.emeraldBg
                                                : isFailed
                                                    ? AppleColors.dangerBg
                                                    : AppleColors.accent.withValues(alpha: 0.15),
                                          ),
                                          child: Center(
                                            child: Container(
                                              width: 90,
                                              height: 90,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: isPaid
                                                    ? AppleColors.emerald
                                                    : isFailed
                                                        ? AppleColors.danger
                                                        : AppleColors.accent,
                                              ),
                                              child: Icon(
                                                isPaid
                                                    ? Icons.check_circle_outline
                                                    : isFailed
                                                        ? Icons.error_outline
                                                        : Icons.payment_outlined,
                                                size: 48,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 40),

                                      // ── Status Title & Description ──
                                      Text(
                                        isPaid
                                            ? (widget.fee > 0 ? 'تم الدفع بنجاح!' : 'تم تأكيد الحجز بنجاح!')
                                            : isFailed
                                                ? 'فشلت عملية الدفع'
                                                : 'بانتظار إتمام الدفع...',
                                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: isPaid
                                                  ? AppleColors.emerald
                                                  : isFailed
                                                      ? AppleColors.danger
                                                      : AppleColors.textPrimary,
                                            ),
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 16),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 16),
                                        child: Text(
                                          isPaid
                                              ? 'تم تأكيد حجز موعدك مع د. ${widget.doctorName}. جاري تحويلك للصفحة الرئيسية...'
                                              : isFailed
                                                  ? 'لم نتمكن من التحقق من دفع الفاتورة أو انتهت صلاحية الجلسة. يرجى المحاولة مجدداً.'
                                                  : 'الرجاء إكمال عملية الدفع عبر صفحة فواتيرك التي فتحت في المتصفح الخاص بك.',
                                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                                color: AppleColors.textSecondary,
                                                height: 1.5,
                                              ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),

                                      // ── Booking Summary Box ──
                                      const SizedBox(height: 32),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(20),
                                        decoration: BoxDecoration(
                                          color: AppleColors.scaffoldBg,
                                          borderRadius:
                                              BorderRadius.circular(AppleRadius.card),
                                          border: Border.all(color: AppleColors.border),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            _buildSummaryRow(context, 'الطبيب:', 'د. ${widget.doctorName}'),
                                            if (widget.fee > 0) ...[
                                              const Divider(height: 24, color: AppleColors.border),
                                              _buildSummaryRow(context, 'قيمة الرسوم:', '${widget.fee} ${CurrencyConstants.labelFor(appointment?.currency)}'),
                                            ],
                                            if (widget.fee > 0 &&
                                                appointment?.paymentInvoiceId != null &&
                                                appointment?.paymentInvoiceId != 'REVIEWER_MODE_BYPASS' &&
                                                appointment?.paymentInvoiceId != 'FREE_CONSULTATION') ...[
                                              const Divider(height: 24, color: AppleColors.border),
                                              _buildSummaryRow(
                                                context,
                                                'رقم الفاتورة المرجعي:',
                                                appointment!.paymentInvoiceId!,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                const Spacer(),
  
                                // ── Action Buttons ──
                                if (!isPaid && !isFailed) ...[
                                  // Button to return/open the payment page
                                  SizedBox(
                                    width: double.infinity,
                                    height: 52,
                                    child: ElevatedButton(
                                      onPressed: _launchPaymentUrl,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppleColors.accent,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(AppleRadius.pill),
                                        ),
                                        elevation: 0,
                                      ),
                                      child: const Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.open_in_browser),
                                          SizedBox(width: 8),
                                          Text(
                                            'فتح صفحة الدفع مجدداً',
                                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
  
                                  // Manual Status Check Button
                                  SizedBox(
                                    width: double.infinity,
                                    height: 52,
                                    child: OutlinedButton(
                                      onPressed: () => unawaited(_checkStatusManually(forceVerify: true)),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppleColors.accent,
                                        side: const BorderSide(color: AppleColors.accent, width: 1.5),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(AppleRadius.pill),
                                        ),
                                      ),
                                      child: _isChecking
                                          ? const SizedBox(
                                              width: 24,
                                              height: 24,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.5,
                                                color: AppleColors.accent,
                                              ),
                                            )
                                          : const Row(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Icon(Icons.refresh),
                                                SizedBox(width: 8),
                                                Text(
                                                  'تحديث حالة الدفع',
                                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                                ),
                                              ],
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
  
                                  // Cancel booking lock and return
                                  TextButton(
                                    onPressed: _isChecking
                                        ? null
                                        : () async {
                                            await _cancelBookingDirectly();
                                            if (context.mounted) {
                                              Navigator.of(context).pop();
                                            }
                                          },
                                    child: const Text(
                                      'إلغاء والعودة لشاشة الاختيار',
                                      style: TextStyle(color: AppleColors.danger, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ] else if (isFailed) ...[
                                  SizedBox(
                                    width: double.infinity,
                                    height: 52,
                                    child: ElevatedButton(
                                      onPressed: () {
                                        Navigator.of(context).pop();
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppleColors.danger,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(AppleRadius.pill),
                                        ),
                                        elevation: 0,
                                      ),
                                      child: const Text(
                                        'العودة لشاشة الحجز والمحاولة مجدداً',
                                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ),
                                ] else if (isPaid) ...[
                                  // Success spinner indicating routing is happening
                                  const Center(
                                    child: CircularProgressIndicator(color: AppleColors.emerald),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSummaryRow(BuildContext context, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppleColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppleColors.textPrimary,
                ),
          ),
        ),
      ],
    );
  }
}
