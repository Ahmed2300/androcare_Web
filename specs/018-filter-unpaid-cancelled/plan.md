# Implementation Plan: Filter Unpaid Cancelled Appointments

**Branch**: `018-filter-unpaid-cancelled` | **Date**: 2026-06-11 | **Spec**: [spec.md](./spec.md)
**Input**: Feature specification from `specs/018-filter-unpaid-cancelled/spec.md`

## Summary

The purpose of this feature is to prevent unpaid canceled appointments (failed bookings or expired sessions) from appearing in the user's appointment records or history tabs. An appointment is considered a valid, reserved booking only if its payment status is `paid`. If an appointment is canceled but was never paid, it is hidden from the patient's history, patient's profile past appointments, and the doctor's patient history views.

## Technical Context

**Language/Version**: Dart SDK `^3.10.4` / Flutter 3.x  
**Primary Dependencies**: flutter_riverpod, go_router, Firebase Firestore (databaseId: 'elajtech')  
**Storage**: Firebase Firestore  
**Testing**: Unit and integration tests  
**Target Platform**: Android, iOS  
**Project Type**: Mobile Application  
**Performance Goals**: Instant UI rendering (0ms lag, no layout shift)  
**Constraints**: strictly exclude `status == cancelled && paymentStatus != paid`  
**Scale/Scope**: Patient appointments screen, Patient profile screen, Doctor's view of patient history, Doctor's appointments screen.

## Constitution Check

- **I. Project Architecture and Code Layers**: YES. Purely UI filtering and presentation logic, keeping repositories clean.
- **V. Security and Protection of Medical Data**: YES. Strictly conforms to security guidelines.
- **VIII. Testing and Reliability**: YES. Unit and integration tests will be updated to cover the new filtering logic.
- **X. Using Spec Kit Itself**: YES. Currently following the spec-plan-tasks-checklist lifecycle.

## Project Structure

### Documentation (this feature)

```text
specs/018-filter-unpaid-cancelled/
├── plan.md              # This file
├── spec.md              # Feature specification
└── checklists/
    └── requirements.md  # Specification Quality Checklist
```

### Source Code (affected files)

```text
lib/
├── features/
│   ├── patient/
│   │   └── appointments/
│   │       └── presentation/
│   │           └── screens/
│   │               └── patient_appointments_screen.dart   # Filter active & history appointments
│   ├── patient_profile_screen.dart                       # Filter pastAppointments in PatientProfileScreen
│   ├── doctor/
│   │   └── patients/
│   │       └── presentation/
│   │           └── screens/
│   │               └── doctor_patient_history_screen.dart # Filter patient history in doctor screen
│   └── appointments/
│       └── presentation/
│           └── screens/
│               └── doctor_appointments_screen.dart        # Filter pastAppointments in doctor screen
```

**Structure Decision**: Single project layout matching existing Clean Architecture setup.

## Technical Execution Plan

### Step 1: Update Patient Appointments Screen
- Modify the `historyAppointments` query in `lib/features/patient/appointments/presentation/screens/patient_appointments_screen.dart`.
- In the `data` callback of `appointmentsAsync.when`, add a filter to exclude any appointment with `status == AppointmentStatus.cancelled && paymentStatus != 'paid'`.

### Step 2: Update Patient Profile Screen
- Modify `pastAppointments` filtering in `lib/features/patient_profile_screen.dart`.
- Ensure appointments with `status == AppointmentStatus.cancelled && paymentStatus != 'paid'` are excluded.

### Step 3: Update Doctor's View of Patient History Screen
- Modify the display logic of `appointments` in `lib/features/doctor/patients/presentation/screens/doctor_patient_history_screen.dart`.
- Ensure `status == AppointmentStatus.cancelled && paymentStatus != 'paid'` are excluded.

### Step 4: Update Doctor Appointments Screen
- Modify the `pastAppointments` filtering in `lib/features/appointments/presentation/screens/doctor_appointments_screen.dart`.
- Filter out `status == AppointmentStatus.cancelled && paymentStatus != 'paid'` appointments.

---

# [Arabic Translation / الترجمة باللغة العربية]

# خطة العمل: تصفية المواعيد الملغاة غير المدفوعة

**الفرع**: `018-filter-unpaid-cancelled` | **التاريخ**: 2026-06-11 | **المواصفات**: [spec.md](./spec.md)

## ملخص

الغرض من هذه الميزة هو منع ظهور المواعيد الملغاة وغير المدفوعة (عمليات الحجز الفاشلة أو الجلسات منتهية الصلاحية) في سجلات مواعيد المستخدم أو تبويب السجل التاريخي للمريض. يُعتبر الموعد حجزاً صالحاً ومؤكداً فقط إذا كانت حالة الدفع الخاصة به هي "مدفوع" (`paid`). وإذا تم إلغاء موعد لم يتم دفع قيمته مطلقاً، فسيتم إخفاؤه تماماً من قائمة سجل المريض، وقائمة المواعيد السابقة في ملف المريض الشخصي، وشاشة سجل المريض التاريخي التي يراها الطبيب.

## السياق التقني

* **اللغة/الإصدار**: Dart SDK `^3.10.4` / Flutter 3.x
* **التبعيات الرئيسية**: flutter_riverpod, go_router, Firebase Firestore (مع معرف قاعدة البيانات 'elajtech')
* **موقع التخزين**: Firebase Firestore
* **الاختبار**: اختبارات الوحدة واختبارات التكامل
* **المنصة المستهدفة**: Android, iOS
* **نوع المشروع**: تطبيق موبايل
* **أهداف الأداء**: عرض فوري لواجهة المستخدم (تأخير 0 مللي ثانية، بدون إزاحة في التخطيط)
* **القيود**: استبعاد المواعيد التي تكون حالتها ملغاة وحالة الدفع غير مدفوعة (`status == cancelled && paymentStatus != paid`) بشكل صارم.

## هيكل المشروع والملفات المتأثرة

```text
lib/
├── features/
│   ├── patient/
│   │   └── appointments/
│   │       └── presentation/
│   │           └── screens/
│   │               └── patient_appointments_screen.dart   # تصفية المواعيد النشطة والسجل التاريخي للمريض
│   ├── patient_profile_screen.dart                       # تصفية المواعيد السابقة في ملف المريض الشخصي
│   ├── doctor/
│   │   └── patients/
│   │       └── presentation/
│   │           └── screens/
│   │               └── doctor_patient_history_screen.dart # تصفية سجل المريض في شاشة الطبيب
│   └── appointments/
│       └── presentation/
│           └── screens/
│               └── doctor_appointments_screen.dart        # تصفية المواعيد السابقة في شاشة الطبيب
```

## خطة التنفيذ التقنية

### الخطوة 1: تحديث شاشة مواعيد المريض (Patient Appointments Screen)
* تعديل تصفية `historyAppointments` في ملف `lib/features/patient/appointments/presentation/screens/patient_appointments_screen.dart`.
* في دالة `appointmentsAsync.when(data: ...)`، قم بإضافة فلتر لاستبعاد أي موعد حالته `cancelled` وحالة الدفع ليست `paid`.

### الخطوة 2: تحديث شاشة الملف الشخصي للمريض (Patient Profile Screen)
* تعديل تصفية المواعيد السابقة `pastAppointments` في ملف `lib/features/patient_profile_screen.dart`.
* التأكد من استبعاد المواعيد التي حالتها `cancelled` وحالة الدفع ليست `paid`.

### الخطوة 3: تحديث شاشة سجل المريض التاريخي لدى الطبيب (Doctor Patient History Screen)
* تعديل منطق عرض المواعيد في ملف `lib/features/doctor/patients/presentation/screens/doctor_patient_history_screen.dart`.
* استبعاد المواعيد التي حالتها `cancelled` وحالة الدفع ليست `paid`.

### الخطوة 4: تحديث شاشة مواعيد الطبيب (Doctor Appointments Screen)
* تعديل تصفية المواعيد السابقة `pastAppointments` في ملف `lib/features/appointments/presentation/screens/doctor_appointments_screen.dart`.
* استبعاد المواعيد التي حالتها `cancelled` وحالة الدفع ليست `paid`.
