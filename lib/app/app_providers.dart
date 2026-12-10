import 'package:elajtech/features/admin/presentation/screens/admin_dashboard_screen.dart'
    deferred as admin_dash;
import 'package:elajtech/features/doctor/dashboard/presentation/screens/doctor_dashboard_screen.dart'
    deferred as doctor_dash;
import 'package:elajtech/features/patient/navigation/presentation/screens/patient_main_screen.dart'
    deferred as patient_dash;
import 'package:elajtech/shared/widgets/deferred_widget.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Admin dashboard provider used by the authentication wrapper.
///
/// موفر لوحة تحكم المدير المستخدم داخل مغلف المصادقة (يُحمّل عند الطلب لتقليص الحزمة الأولية).
final adminDashboardProvider = Provider<Widget>(
  (ref) => DeferredWidget(
    loadLibrary: admin_dash.loadLibrary,
    builder: () => admin_dash.AdminDashboardScreen(),
  ),
);

/// Doctor dashboard provider used by the authentication wrapper.
///
/// موفر لوحة تحكم الطبيب المستخدم داخل مغلف المصادقة (يُحمّل عند الطلب لتقليص الحزمة الأولية).
final doctorDashboardProvider = Provider<Widget>(
  (ref) => DeferredWidget(
    loadLibrary: doctor_dash.loadLibrary,
    builder: () => doctor_dash.DoctorDashboardScreen(),
  ),
);

/// Patient dashboard provider used by the authentication wrapper.
///
/// موفر لوحة تحكم المريض المستخدم داخل مغلف المصادقة (يُحمّل عند الطلب لتقليص الحزمة الأولية).
final patientDashboardProvider = Provider<Widget>(
  (ref) => DeferredWidget(
    loadLibrary: patient_dash.loadLibrary,
    builder: () => patient_dash.PatientMainScreen(),
  ),
);
