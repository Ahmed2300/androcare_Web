# Tasks: Filter Unpaid Cancelled Appointments

**Branch**: `018-filter-unpaid-cancelled` | **Date**: 2026-06-11 | **Plan**: [plan.md](./plan.md)

## Implementation Strategy

We will update the UI filter logic across the patient-side and doctor-side screens to ensure that any appointment with `status == AppointmentStatus.cancelled` must have `paymentStatus == 'paid'` to be shown. If it is unpaid, it is completely hidden. We will also add unit tests to cover this logic.

---

## Phase 1: Setup

- [ ] T001 Verify the environment and run `flutter test test/integration/patient_appointments_actions_test.dart` to establish baseline tests pass.

---

## Phase 2: Foundational

- [ ] T002 Identify all locations where patient past/history appointments are queried or filtered in presentation layers.

---

## Phase 3: User Story 1 - Patient Dashboard Clean History [US1]

**Goal**: Exclude unpaid cancelled appointments from Patient Dashboard History and Active tabs.  
**Test Criteria**: Verify unpaid cancelled appointments are hidden from lists in `PatientAppointmentsScreen`.

- [ ] T003 [P] [US1] Update filtering in `lib/features/patient/appointments/presentation/screens/patient_appointments_screen.dart` to filter out unpaid cancelled appointments.
- [ ] T004 [US1] Update integration/widget tests in `test/integration/patient_appointments_actions_test.dart` to assert that unpaid cancelled appointments are not rendered.

---

## Phase 4: User Story 2 - Patient Profile - Past Appointments [US2]

**Goal**: Exclude unpaid cancelled appointments from Patient Profile past appointments.  
**Test Criteria**: Ensure patient profile screen hides unpaid cancelled appointments.

- [ ] T005 [P] [US2] Locate and update filtering in `lib/features/patient_profile_screen.dart` (or matching profile file) to filter out unpaid cancelled appointments from past appointments list.

---

## Phase 5: User Story 3 - Doctor Patient History & Doctor Appointments [US3]

**Goal**: Exclude unpaid cancelled appointments from Doctor's view of patient history and doctor appointments.  
**Test Criteria**: Ensure doctor screen hides unpaid cancelled appointments.

- [ ] T006 [P] [US3] Locate and update filtering in `lib/features/doctor/patients/presentation/screens/doctor_patient_history_screen.dart` to filter out unpaid cancelled appointments.
- [ ] T007 [P] [US3] Locate and update filtering in `lib/features/appointments/presentation/screens/doctor_appointments_screen.dart` to filter out unpaid cancelled appointments.

---

## Phase 6: Polish

- [ ] T008 Run `flutter analyze` to ensure no warnings or compilation issues.
- [ ] T009 Run `flutter test` to ensure all tests pass cleanly.
