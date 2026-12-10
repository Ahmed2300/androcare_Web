# Feature Specification: Fawaterak Payment Integration

**Feature Branch**: `017-fawaterak-payment`  
**Created**: 2026-06-09  
**Status**: Draft  
**Input**: User description: "ok now lets focus on integrating the payment of "Fawaterak" I will use this API key ADD it to Env file please "734b3044adcb740b789a55ca43d9342fb5cd62bad040639ae3" but this is the staging only now for testing , the first test will be while booking an applintment with doctor"

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Pay for Doctor Appointment during Booking (Priority: P1)

Patients can pay for their consultation using Fawaterak's hosted checkout during the appointment booking flow before the booking is finalized.

**Why this priority**: Core user requirement and primary value delivery.

**Independent Test**: Book an appointment with a doctor, get redirected to the Fawaterak payment checkout, complete a staging test transaction, and verify that the appointment status in the database transitions to `pending` and `paymentStatus` becomes `paid`.

**Acceptance Scenarios**:

1. **Given** a logged-in patient is booking an appointment on the `BookAppointmentScreen`, **When** they click "Confirm Booking" (تأكيد الحجز), **Then** the app calls a secure backend service to reserve the slot, generate a Fawaterak invoice, and return a payment URL.
2. **Given** a payment URL is generated, **When** the patient is redirected to the payment page, **Then** they can select their payment method (e.g., Card, Fawry) and submit the transaction.
3. **Given** the patient completes the payment successfully, **When** Fawaterak calls the backend webhook, **Then** the backend updates the appointment in Firestore to `paymentStatus = 'paid'` and triggers the appointment confirmation flow.

---

### User Story 2 - Lock Doctor Slot during Payment (Priority: P2)

Ensure the selected doctor slot is temporarily locked while the patient is completing their payment to prevent double booking.

**Why this priority**: Crucial for avoiding race conditions and double bookings on the same time slot (Rule 12).

**Independent Test**: Start a payment session for Doctor A at 10:00 AM. Attempt to book the same slot with another account and verify the slot is unavailable. Let the payment window expire and verify the slot becomes available again.

**Acceptance Scenarios**:

1. **Given** patient A starts the checkout process for a time slot, **When** patient B views the available slots for the same doctor and day, **Then** the selected slot is marked as locked/unavailable.
2. **Given** a slot is locked for payment, **When** 15 minutes pass without a successful payment webhook, **Then** the system automatically releases the slot and sets the booking to expired/cancelled.

---

### User Story 3 - Resume / Retry Unpaid Appointment Payment (Priority: P3)

If a patient abandons the payment window (e.g., closes the tab or encounters a timeout), they should be able to resume checkout from their appointments screen.

**Why this priority**: Improves user conversion and experience by avoiding re-booking from scratch.

**Independent Test**: Close the payment window immediately after initiating booking. Go to the "My Appointments" tab, verify the appointment appears as "Unpaid", click "Pay Now", complete payment, and verify it updates to "Paid".

**Acceptance Scenarios**:

1. **Given** a patient has an appointment with `paymentStatus = 'unpaid'` and the lock has not expired, **When** they view their appointments tab, **Then** they see a "Pay Now" (دفع الآن) button.
2. **Given** they click "Pay Now", **When** they complete the checkout, **Then** the appointment is updated to paid and the booking becomes fully active.

---

### Edge Cases

- **What happens when the payment is abandoned?**
  If a payment session is not completed, the temporary slot lock will expire (15 minutes TTL). The slot is released and the unpaid appointment document is updated to `cancelled`.
- **What happens when the webhook fails or is delayed?**
  If the webhook fails to deliver immediately, the patient's checkout redirect will inform them their payment is being processed. Once the webhook succeeds asynchronously, the status is resolved. If it fails permanently, the user can contact support with their invoice ID.
- **What happens if a user tries to pay for an expired lock?**
  If the user completes payment after the 15-minute window has expired and the slot has been booked by someone else, the backend detects the conflict, marks the payment as refunded/flagged, and notifications are sent to support to issue a refund or manual rescheduling.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST store the Fawaterak API key securely in the Cloud Functions `.env` configuration file (never client-side).
- **FR-002**: System MUST provide a secure Cloud Function `initiateFawaterkPayment` that checks slot availability, locks the slot in `appointment_slots`, creates the appointment document in Firestore as `paymentStatus: 'unpaid'`, and requests a payment URL from Fawaterak.
- **FR-003**: System MUST expose an HTTP webhook endpoint `fawaterkWebhook` to receive payment status notifications from Fawaterak.
- **FR-004**: System MUST verify the webhook request using `hashKey` signature validation using HMAC-SHA256 and the vendor secret key before updating Firestore.
- **FR-005**: System MUST support EGP and SAR currencies, defaulting to the doctor's consultation fee currency.

### Key Entities

- **AppointmentModel**:
  - `paymentStatus`: String (`'unpaid'`, `'paid'`, `'failed'`, `'refunded'`)
  - `paymentInvoiceId`: String (Fawaterak invoice identifier)
  - `paymentInvoiceUrl`: String (hosted payment URL)
  - `paymentInvoiceKey`: String (unique invoice key)
- **AppointmentSlot**:
  - `status`: String (`'locked'`, `'booked'`)
  - `expiresAt`: Timestamp (time when the temporary lock expires)

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of payments successfully verified via webhook update the corresponding Firestore document status within 3 seconds of webhook receipt.
- **SC-002**: 100% of double booking attempts are blocked during active payment checkout sessions.
- **SC-003**: Zero client-side exposures of the Fawaterak API key.

## Assumptions

- Staging environment (`https://staging.fawaterk.com/api/v2`) is used for development and testing.
- The webhook URL will be configured in the Fawaterak developer dashboard or passed dynamically.
- The user has a working internet connection during redirect.
