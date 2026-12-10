# Requirements Quality Checklist: Filter Unpaid Cancelled Appointments

**Purpose**: Validate requirement completeness, clarity, and consistency before implementation.
**Created**: 2026-06-11
**Feature**: [Link to spec.md](../spec.md)

## Requirement Completeness

- [ ] CHK001: Are error handling requirements defined for cases when Firebase Firestore is offline? [Gap]
- [ ] CHK002: Is the exact condition for determining whether an appointment is "paid" or "unpaid" explicitly documented? [Completeness, Spec §FR-001]
- [ ] CHK003: Are the specific screens where this filtering applies completely enumerated? [Completeness, Spec §FR-001 - §FR-004]

## Requirement Clarity

- [ ] CHK004: Is the distinction between a "cancelled paid" and "cancelled unpaid" appointment clearly specified? [Clarity, Spec §Edge Cases]
- [ ] CHK005: Are the exact status values for `paymentStatus` ('paid', 'unpaid', etc.) defined? [Clarity, Spec §Assumptions]

## Requirement Consistency

- [ ] CHK006: Do the filtering rules for the patient-side dashboard match the filtering rules for the doctor-side patient history? [Consistency, Spec §FR-001 & §FR-003]
- [ ] CHK007: Is the behavior of upcoming appointments consistent with the definition of active appointments? [Consistency, Spec §FR-005]

## Scenario and Edge Case Coverage

- [ ] CHK008: Is the behavior of refunded or failed payment status appointments defined? [Coverage, Spec §Edge Cases]
- [ ] CHK009: Are user interaction scenarios when an appointment is hidden while being viewed addressed? [Coverage, Gap]
- [ ] CHK010: Is the behavior for non-video appointments (e.g. physical visits) that are cancelled and unpaid specified? [Coverage, Gap]
