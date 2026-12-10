# Research & Architecture Decisions: Fawaterak Payment Integration

This document details the research findings and architectural decisions for integrating Fawaterak Payment gateway.

## Decision 1: Payment Link Generation Flow (Server-side vs. Client-side)
- **Decision**: All API requests to Fawaterak (invoice creation) will happen in Firebase Cloud Functions, never directly from the Flutter app.
- **Rationale**: Storing the API key on the client is a security risk. In addition, performing slot locking and validation in a transaction must be done on the server side to maintain strict consistency.
- **Alternatives Considered**: 
  - *Client-side direct API integration*: Rejected due to private key exposure risk.

## Decision 2: Slot Reservation Locking & Concurrency
- **Decision**: Create a temporary lock in `appointment_slots` with a 15-minute expiration when checkout begins.
- **Rationale**: Prevents double-booking during the payment window. If payment is completed, the webhook turns the lock into a permanent booking. If payment fails or expires, the lock document is ignored/deleted.
- **Alternatives Considered**:
  - *Create appointment document immediately*: Accepted, but we flag it as `paymentStatus: 'unpaid'` and check it during list fetches.

## Decision 3: Webhook Verification via Signature Caching
- **Decision**: Compute HMAC-SHA256 signature using `FAWATERAK_VENDOR_KEY` and request body fields, then compare it to `hashKey` from req.body.
- **Rationale**: Webhooks are open endpoints. Signature verification is required to prevent spoofed successful payment updates.
- **Alternatives Considered**:
  - *No verification*: Rejected due to security risks.

## Decision 4: Supported Payment Methods
- **Decision**: Use Fawaterak's `createInvoiceLink` (General Checkout Link) instead of pre-selecting a payment method.
- **Rationale**: General checkout lets the customer choose Card, Fawry, Vodafone Cash, or other payment options directly on Fawaterak's hosted UI, which is flexible and does not require complex UI configurations in Flutter.
