# Data Model: Fawaterak Payment Integration

This document defines the data structures and validations for the payment integration.

## 1. AppointmentModel (Modified)
The `appointments` collection will include additional fields to track payment status and gateway references.

### Attributes
| Field | Type | Description | Validation / Constraints |
| :--- | :--- | :--- | :--- |
| `paymentStatus` | String | Status of the payment | One of: `unpaid`, `paid`, `failed`, `refunded` |
| `paymentInvoiceId` | String? | Fawaterak invoice ID | Optional, set once invoice is generated |
| `paymentInvoiceUrl` | String? | Hosted URL for checkout | Optional, set once invoice is generated |
| `paymentInvoiceKey` | String? | Fawaterak unique key | Optional, set once invoice is generated |

---

## 2. AppointmentSlot (Modified / Locking)
The `appointment_slots` collection acts as a lock for doctor scheduling.

### Attributes
| Field | Type | Description | Validation / Constraints |
| :--- | :--- | :--- | :--- |
| `appointmentId` | String | Linked appointment ID | Must refer to valid appointment |
| `patientId` | String | Patient ID | Must refer to valid patient |
| `doctorId` | String | Doctor ID | Must refer to valid doctor |
| `timestamp` | Timestamp | Slot scheduled time | Must match appointment date & time |
| `createdAt` | FieldValue | Creation timestamp | Set server-side |
| `expiresAt` | Timestamp? | When temporary lock expires | Optional, set only for unpaid locks (15 min TTL) |

---

## 3. Webhook Log
We will log webhook payloads (sanitized) to `payment_webhook_logs` to maintain an audit trail and prevent replay attacks.

### Attributes
| Field | Type | Description | Validation / Constraints |
| :--- | :--- | :--- | :--- |
| `invoiceId` | String | Fawaterak invoice ID | Must match webhook invoice_id |
| `invoiceKey` | String | Fawaterak invoice key | Must match webhook invoice_key |
| `status` | String | Invoice status | Must match webhook invoice_status |
| `processedAt` | FieldValue | Processing timestamp | Set server-side |
| `success` | Boolean | Verification status | True if signature is verified |
