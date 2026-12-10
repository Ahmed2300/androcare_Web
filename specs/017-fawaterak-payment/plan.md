# Implementation Plan: Fawaterak Payment Integration

**Branch**: `017-fawaterak-payment` | **Date**: 2026-06-09 | **Spec**: [spec.md](file:///d:/Freelancing%20projects/flutter%20clinics/elajtech/specs/017-fawaterak-payment/spec.md)
**Input**: Feature specification from `specs/017-fawaterak-payment/spec.md`

## Summary

This feature integrates the Fawaterak payment gateway into the AndroCare360 app. The primary requirement is that patients must pay for their doctor consultation during booking, before the appointment is confirmed. 
The technical approach includes:
1. Creating a secure callable Cloud Function (`initiateFawaterkPayment` in `europe-west1` region) to generate Fawaterak payment links using the API key.
2. Exposing a secure HTTP Cloud Function (`fawaterkWebhook`) to process paid and cancelled transactions asynchronously, verifying requests using HMAC-SHA256 signature checks.
3. Updating the Flutter booking screen (`BookAppointmentScreen`) to call this function and redirect patients to the payment URL.
4. Enhancing `AppointmentModel` with payment tracking fields.

## Technical Context

**Language/Version**: Dart 3.10.4, Flutter 3.x, Node.js 22 (for Firebase Functions)  
**Primary Dependencies**: `cloud_functions`, `cloud_firestore`, `url_launcher` (Flutter), `crypto` (Node.js)  
**Storage**: Firebase Firestore (databaseId: `elajtech`, collections: `appointments`, `appointment_slots`)  
**Testing**: Unit tests in Flutter and Jest tests in Node.js  
**Target Platform**: Android, iOS, Web  
**Project Type**: Mobile App + API / Cloud Functions  
**Performance Goals**: Generate invoice link < 1.5 seconds, Webhook execution < 500ms  
**Constraints**: Fawaterak API staging base URL: `https://staging.fawaterk.com/api/v2/`  
**Scale/Scope**: Egypt and Saudi Arabia clinics (defaulting currencies based on doctor consultation fee)

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- **Clean Architecture & Code Layers**: Yes. The payment initiating flow is wrapped in a repository and exposed via Riverpod providers. UI widgets do not perform direct API/Firestore calls.
- **telemedicine & Call Lifecycle Governance**: Yes. Privileged session-control actions and status updates are authorized server-side via the Firebase webhook and callable functions.
- **Security & PHI Protection**: Yes. No sensitive payment keys are stored client-side. The API Key is securely kept in `functions/.env`. No PII is logged during transaction processing.
- **databaseId 'elajtech' Enforced**: Yes. All Firestore operations in both Flutter and Cloud Functions explicitly target the `'elajtech'` database.
- **RTL/LTR Directionality**: Yes. The checkout redirection and webviews are standard and wrapped correctly.

## Project Structure

### Documentation (this feature)

```text
specs/017-fawaterak-payment/
├── spec.md              # Feature specification
├── plan.md              # This file
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 data modeling
├── quickstart.md        # Quickstart instructions
├── contracts/           # API and Webhook contract files
│   ├── initiate_fawaterk_payment.json
│   └── fawaterk_webhook.json
└── checklists/          # Checklists directory
    └── requirements.md  # Requirements validation checklist
```

### Source Code (repository root)

```text
functions/
├── .env                 # API Key added here
├── .env.example         # Template updated
├── index.js             # Added initiateFawaterkPayment & fawaterkWebhook
└── package.json

lib/
├── features/
│   └── patient/
│       └── appointments/
│           └── presentation/
│               └── screens/
│                   └── book_appointment_screen.dart # Redirection & payment flow
└── shared/
    └── models/
        └── appointment_model.dart # Added payment metadata fields
```

**Structure Decision**: Standard mobile app + Node.js Cloud Functions setup.

## Complexity Tracking

No violations of AndroCare Constitution detected.
