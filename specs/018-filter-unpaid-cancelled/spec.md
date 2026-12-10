# Feature Specification: Filter Unpaid Cancelled Appointments

**Feature Branch**: `018-filter-unpaid-cancelled`  
**Created**: 2026-06-11  
**Status**: Draft  
**Input**: User description: "المواعيد دي موصلتش لبعد مرحلة الدفع يعني متحجزتش اصلا هو شرط حجز معاد لازم يكون الدفع. المواعيد اللي متدفعتش و اتلغت مش عايزاها تظهر في السجل كمعاد ملغي"

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Patient Dashboard Clean History (Priority: P1)

As a Patient, I want to see a clean, relevant appointment history that only contains actual bookings I paid for, so that unpaid/cancelled attempts do not clutter my records or confuse me.

**Why this priority**: High priority as it directly impacts patient satisfaction and eliminates confusion about whether a booking succeeded or failed.

**Independent Test**: Can be fully tested by creating an unpaid appointment, letting it expire/cancel (or manually cancelling it), and verifying that it does not show up under the patient's Past/History appointments list.

**Acceptance Scenarios**:

1. **Given** a patient has an appointment in the database with status `cancelled` and paymentStatus is NOT `paid` (e.g., `unpaid`), **When** the patient navigates to the My Appointments screen and checks the "History" tab, **Then** the appointment MUST NOT be visible in the list.
2. **Given** a patient has an appointment in the database with status `cancelled` and paymentStatus is `paid`, **When** the patient navigates to the My Appointments screen and checks the "History" tab, **Then** the appointment MUST be visible in the list as a cancelled appointment.
3. **Given** a patient has an appointment in the database with status `completed` or `missed` (and paid), **When** the patient navigates to the My Appointments screen and checks the "History" tab, **Then** the appointment MUST be visible.

---

### User Story 2 - Patient Profile - Past Appointments Clean representation (Priority: P2)

As a Patient, I want my profile screen's "Past Appointments" list to also exclude cancelled unpaid appointments.

**Why this priority**: Consistency across patient UI views.

**Independent Test**: View patient profile screen, inspect past appointments, and ensure unpaid cancelled appointments do not show up.

**Acceptance Scenarios**:

1. **Given** a patient profile view displaying past appointments, **When** loading the appointments, **Then** only completed/missed or paid cancelled appointments are displayed, and any unpaid cancelled appointments are hidden.

---

### User Story 3 - Doctor Patient History Clean View (Priority: P2)

As a Doctor, when I view a patient's historical appointments record, I only want to see appointments that were actually paid/reserved, and not unpaid cancelled booking attempts.

**Why this priority**: Avoids cluttering the doctor's record view with failed or incomplete patient booking actions.

**Independent Test**: Log in as a doctor, open a patient's medical history / appointments list, and verify no unpaid cancelled appointments are listed.

**Acceptance Scenarios**:

1. **Given** a doctor is viewing a patient's past appointments list, **When** the appointments are fetched, **Then** unpaid cancelled appointments are excluded.

---

### Edge Cases

- **Expired appointments**: Unpaid appointments that auto-expire (changing state to cancelled or similar) must be excluded if not paid.
- **Partial/Refunded payments**: If paymentStatus becomes something other than `paid` (like `refunded` or `failed`), but was once paid, how is it handled? For the scope of this feature, any appointment with status `cancelled` must strictly require `paymentStatus == 'paid'` to be shown in history. If it is unpaid, failed, or null, it must be hidden.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The patient appointment history view MUST exclude appointments with `status == AppointmentStatus.cancelled` if `paymentStatus != 'paid'`.
- **FR-002**: The patient profile past appointments view MUST exclude appointments with `status == AppointmentStatus.cancelled` if `paymentStatus != 'paid'`.
- **FR-003**: The doctor's view of patient history MUST exclude appointments with `status == AppointmentStatus.cancelled` if `paymentStatus != 'paid'`.
- **FR-004**: The doctor's appointments list screen (past appointments) MUST exclude appointments with `status == AppointmentStatus.cancelled` if `paymentStatus != 'paid'`.
- **FR-005**: All other appointment lists (e.g. Active/Upcoming) MUST behave normally, showing unpaid pending appointments if they are still upcoming and active so the patient has the opportunity to pay them.

### Key Entities

- **Appointment**: Represents the session. Key fields are `status` (AppointmentStatus), `paymentStatus` (String), `patientId` (String), `doctorId` (String), and `appointmentDate` (DateTime).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of unpaid cancelled appointments are filtered out from the patient's appointment history tab.
- **SC-002**: 100% of unpaid cancelled appointments are filtered out from the patient's profile past appointments list.
- **SC-003**: 100% of unpaid cancelled appointments are filtered out from the doctor's patient history screen.
- **SC-004**: System performance for filtering runs on the client-side/query mapping layer with 0ms noticeable lag.

## Assumptions

- **A-001**: If an appointment was paid and then cancelled, it is legitimate and must be shown in the history as cancelled.
- **A-002**: Payment status 'paid' is the only indicator that a booking successfully cleared the payment gate.
- **A-003**: Firebase firestore collection `appointments` uses `paymentStatus` as a string value with 'paid' representing paid.
