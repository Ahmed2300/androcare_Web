# Tasks: Fawaterak Payment Integration

## Phase 1: Environment & Models
- [ ] Task 1.1: Setup Fawaterak API key in `functions/.env` and `.env.example`
- [ ] Task 1.2: Add payment tracking fields to `AppointmentModel` (`paymentStatus`, `paymentInvoiceId`, `paymentInvoiceUrl`, `paymentInvoiceKey`) and update JSON mappings.

## Phase 2: Cloud Functions Implementation
- [ ] Task 2.1: Implement `initiateFawaterkPayment` callable function in `functions/index.js`
  - Validates request (doctorId, patientId, date, timeSlot, fee, isVideoConsultation)
  - Checks if slot is already reserved in `appointment_slots`
  - Locks slot with a 15-minute TTL
  - Invokes Fawaterak `createInvoiceLink` staging API using `FAWATERAK_API_KEY`
  - Creates appointment document with `paymentStatus = 'unpaid'`
  - Returns redirect URL
- [ ] Task 2.2: Implement `fawaterkWebhook` HTTP function in `functions/index.js`
  - Verifies request authenticity via HMAC-SHA256 signature checking
  - Handles `paid` status: updates `paymentStatus` to `'paid'` and `status` to `'pending'`, triggers patient push notification
  - Handles `expired` / `cancelled`: releases slot lock and updates appointment status to `'cancelled'`

## Phase 3: Flutter App Integration
- [ ] Task 3.1: Update `AppointmentRepository` and `AppointmentsNotifier` to call the `initiateFawaterkPayment` Cloud Function
- [ ] Task 3.2: Update `BookAppointmentScreen` to handle the redirect URL using `url_launcher` and guide the user through the payment process
- [ ] Task 3.3: Implement user-friendly payment success/failure state/screens

## Phase 4: Testing & Verification
- [ ] Task 4.1: Write unit tests in Jest for Cloud Functions logic
- [ ] Task 4.2: Write unit tests in Flutter for the updated `AppointmentModel`
- [ ] Task 4.3: Manual end-to-end flow verification using the local emulator
