import 'package:elajtech/features/patient/navigation/presentation/helpers/patient_navigation_helper.dart'
    deferred as patient_nav;
import 'package:flutter/widgets.dart';

/// فتح صفحة مواعيد المريض مع التحميل المؤجّل لوحدة التنقّل.
///
/// Deferred launcher for `PatientNavigationHelper.openAppointments` kept outside
/// mixins so Dart's incremental compiler can serialize `loadLibrary()` safely.
///
/// Usage / الاستخدام:
/// ```dart
/// await openPatientAppointmentsDeferred(context);
/// ```
Future<void> openPatientAppointmentsDeferred(BuildContext context) async {
  await patient_nav.loadLibrary();
  if (!context.mounted) {
    return;
  }
  await patient_nav.PatientNavigationHelper.openAppointments(context);
}
