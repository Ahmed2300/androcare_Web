> ⚠️ **هذا الملف قديم (وسُمّ 2026-09-21):** بنوده المنجزة منفذة منذ 2026-09 في agora_event_handler.dart/agora_video_call_screen.dart. المرجع الحالي للمكالمات الويبية: docs/superpowers/plans/2026-09-21-phase3-agora-web-calls.md

# Agora Video & Voice Call Improvement Plan - Elajtech (AndroCare360)

## Executive Summary
After a comprehensive review of the current Agora RTC and VoIP implementation against the **Agora Flutter Call Expert** framework, we have identified several critical gaps and opportunities for UX optimization. While the foundation is solid, several "hidden" production risks (like token expiration) and UX "dead-ends" (lack of network feedback) need to be addressed to ensure a seamless telehealth experience.

---

## 🔴 1. Critical Issues (Production Stability)

### A. Token Expiration Handling (Stage 4: In-Call)
*   **Problem:** The `onTokenPrivilegeWillExpire` event is not handled. 
*   **Risk:** Calls will drop abruptly after the token's Time-To-Live (TTL) expires. While `onError` catches `errTokenExpired`, it's a reactive fix that interrupts the session.
*   **Fix:** Implement `onTokenPrivilegeWillExpire` in `agora_event_handler.dart`. When triggered, the app should proactively fetch a fresh token from the backend and call `engine.renewToken()`.

### B. Signaling Feedback & "Ghost" Joins (Stage 2: Signaling)
*   **Problem:** When a doctor starts a call, they see "Connecting to patient...". If the patient's phone is ringing but they haven't answered, the doctor has no confirmation of the "Ringing" state.
*   **Risk:** Doctors may think the app is frozen or the patient is unreachable if they don't see immediate feedback that the signal reached the device.
*   **Fix:** Use the server-side signaling (already in place via `notifyPatientAnswered`) to update the doctor's UI state to "Ringing..." once the patient's device confirms receipt of the push.

---

## 🟡 2. Important Improvements (User Experience)

### A. Network Quality Transparency (Stage 4: In-Call)
*   **Problem:** Users have no way to know if lag or audio drops are caused by their network or the other party's.
*   **Risk:** Users blame the app for poor call quality when it's actually their local WiFi.
*   **Fix:** Implement `onNetworkQuality` and display a small signal-strength icon (Green/Yellow/Red bars) for both local and remote users.

### B. High-Visibility Reconnection Overlay (Stage 5: Interruptions)
*   **Problem:** Currently, reconnection is shown as a small status text. On a video screen, this is easily missed.
*   **Risk:** User thinks the call is frozen and manually kills the app instead of waiting for the auto-recovery.
*   **Fix:** Add a full-screen semi-transparent overlay with a loading spinner and the message "Reconnecting... please stay on the line" when the connection state drops.

### C. Resource Cleanup Verification (Stage 6: Ending)
*   **Problem:** While `engine.release()` is called, we should ensure it's called on *both* sides regardless of who clicks "End".
*   **Risk:** "Black screen on second call" if one device fails to release the camera.
*   **Fix:** Ensure `onUserOffline` with `UserOfflineReasonType.userOfflineQuit` triggers a clean leave and release on the remote side immediately.

---

## 🟢 3. UX Enhancements (Professional Polish)

### A. Dedicated "Call Ended" Screen (Stage 7: Post-Call)
*   **Current:** The screen just pops back to the appointment list.
*   **Proposed:** Show a brief summary screen:
    - "Consultation Completed"
    - Total Duration: 12:45
    - "Your doctor is now finalizing your prescription/notes."
    - "Rate your experience" (Optional)

### B. Dynamic Waiting Room (Stage 3: Connecting)
*   **Current:** A static "Waiting for doctor/patient" screen.
*   **Proposed:** Add a pulse animation to the caller's avatar or show "Health Tips" while waiting to keep the user engaged and reduce perceived wait time.

---

## 🛠 Strategic Implementation Plan

### Phase 1: Stability (The "Must-Haves")
1. Implement `onTokenPrivilegeWillExpire` proactively.
2. Wire `onNetworkQuality` to a UI signal icon.
3. Add the "Reconnecting" overlay.

### Phase 2: Flow (The "UX-Wins")
1. Implement the "Ringing" state feedback for the doctor.
2. Build the "Call Ended" summary screen.
3. Enhance the "Waiting Room" with animations.

### Phase 3: Edge Cases
1. Audio routing check (ensure it defaults to speaker for video).
2. iOS background audio verification (AVAudioSession).

---

## 💬 Why this matters for the Patient
Patients are often anxious during medical calls. If the screen freezes without explanation or the call drops without warning, it breaks trust. By adding **network feedback**, **clear reconnection states**, and a **clean end-of-call summary**, we make the app feel like a premium, reliable medical tool rather than a buggy video chat.

**No code changes will be made until this plan is approved.**
