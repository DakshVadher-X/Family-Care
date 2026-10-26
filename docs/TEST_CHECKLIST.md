# FamilyCare Verification & Manual Test Checklist

This checklist covers end-to-end verification of all safety, correctness, persistence, and truthfulness improvements made to the FamilyCare application across Phases 0–7.

---

### 1. Authentication & Session Security (Phase 2)
- [ ] **Wrong Password Rejected**:
  - Enter an invalid password on the login screen.
  - Verify that the app displays a clear error message (e.g. `Invalid email or password`), stops the loading indicator, and denies login without session persistence.
- [ ] **Biometrics With Enrolled Fingerprint / Face ID**:
  - Sign in using valid credentials with "Remember Me" / biometrics enabled.
  - Sign out or return to the login screen and tap the biometric icon.
  - Authenticate using the OS biometric prompt; verify immediate login to `HomeScreen`.
- [ ] **Biometrics Without Enrolled Fingerprint / Not Enrolled**:
  - Test on a device/emulator without enrolled biometrics or when biometric permission is denied.
  - Tap the biometric unlock button.
  - Verify an honest prompt is shown instructing the user to sign in with password first or set up biometrics.
- [ ] **Lockout / Cancel Handling**:
  - Cancel the biometric dialog or trigger temporary lockout by failing multiple attempts.
  - Confirm the app recovers gracefully without crashing.

---

### 2. Medication Reminders, Stock & Rollover (Phase 3)
- [ ] **Dose Taken -> Stock Decreases**:
  - In `DashboardTab`, tap the radio button next to any medication to mark it as taken.
  - Verify remaining stock decreases by 1 (minimum 0).
  - Uncheck the dose; verify stock restores by 1.
- [ ] **Next Day Rollover**:
  - Mark a medication as taken today.
  - Advance system clock by 1 day (or simulate a day transition).
  - Resume the app or trigger `rolloverIfNewDay()`.
  - Verify `isTaken` resets to `false` for the new day while the previous day's compliance is recorded into adherence history.
- [ ] **Scheduled Medicine Notification**:
  - Add or edit a medicine with a dose time set 1–2 minutes ahead of current device time.
  - Ensure "Medicine Alarms" toggle in Settings is enabled.
  - Lock phone / put app in background; verify OS notification alerts on time with format: `Time for <Name> (<Dosage>) - <Member>`.

---

### 3. Data Persistence (Phase 5)
- [ ] **Data Survives App Restart**:
  - Add a new family member, medicine, doctor appointment, and local health record.
  - Force quit the application completely.
  - Relaunch the application.
  - Verify all newly added records, appointments, and medications remain intact and correctly loaded from private storage.

---

### 4. Emergency SOS & Shake Detection Safety (Phase 1)
- [ ] **Shake Requires Repeated Spikes & Cooldown**:
  - Lightly bump or single-shake the phone. Verify SOS is NOT triggered (filters out false positives).
  - Vigorously shake the phone with at least 3 high-g acceleration spikes within 1.5 seconds.
  - Verify the 5-second cancelable SOS countdown modal appears.
- [ ] **Cancelable Countdown**:
  - Tap "Cancel SOS" during the 5-second countdown.
  - Verify the countdown aborts immediately, and no dispatch/SMS action occurs.
- [ ] **SOS Uses Real Location**:
  - Let the countdown expire (or tap "SEND GPS SMS" in Emergency Screen).
  - Verify the app queries actual device GPS via `LocationService` (times out safely after 8s if offline).
  - If location is available, verify Google Maps link with real lat/lng is populated in the SMS composer.
  - If location is disabled or denied, verify truthful text `"Location unavailable"` is used instead of simulated San Francisco coordinates.
  - Verify the UI clearly prompts: `"Your messaging app has opened - press Send"`.

---

### 5. Health Records, Real File Upload & PIN Vault (Phase 4)
- [ ] **Real File Picking & Storage**:
  - Navigate to Records tab -> tap "Upload Record".
  - Pick a real PDF or image from the device file manager.
  - Confirm file size, filename, and private local document path are accurately stored.
- [ ] **Real File Opening**:
  - Tap the record view button in Records tab or Member Detail screen.
  - Verify the real file opens in the OS default viewer via `open_filex`.
- [ ] **PIN Setup & Verification**:
  - On first access to protected records, enter a new 4-digit PIN and confirm it.
  - Verify successful unlock with the correct PIN.
  - Verify access is rejected on an incorrect PIN.
- [ ] **PIN Lockout After 5 Attempts**:
  - Enter 5 consecutive incorrect PINs.
  - Verify the vault locks out for 60 seconds with an active countdown timer.
- [ ] **Truthful Storage Claim**:
  - Confirm text accurately states `"Stored privately on this device"` without false "Zero-knowledge AES-256" encryption claims.

---

### 6. Navigation & Screen Flow (Phase 6)
- [ ] **Onboarding Shows Once**:
  - Install app fresh or clear app storage.
  - Launch app; verify `OnboardingScreen` appears with carousel pages.
  - Tap "Get Started" or "Skip"; verify it transitions to `LoginScreen`.
  - Restart the app; verify `OnboardingScreen` is skipped on subsequent launches (`fc_onboarding_done` persisted).
- [ ] **Vitals Screen Entry Points**:
  - Tap "Vitals" shortcut on Dashboard tab; verify `VitalsTab` opens in a Scaffold with an AppBar and back button.
  - Open any member profile in Member Detail screen; tap "View Vitals"; verify `VitalsTab` opens pre-filtered to that specific member.
- [ ] **QR Health Passport Modal**:
  - In Member Detail screen, tap the "QR Passport" button or AppBar QR icon.
  - Verify `QrHealthPassportModal` displays with the member's real telemetry and scannable code.
- [ ] **Offline Vault Sheet**:
  - In Settings -> Security & Vault -> tap "Offline Health Vault".
  - Verify `OfflineVaultSheet` opens displaying connectivity status and queue diagnostics.
- [ ] **Appointment Rescheduling**:
  - In Appointments tab -> Upcoming consults -> tap "Reschedule".
  - Select a new date and time from the date/time pickers.
  - Verify the appointment date updates, reminder notification is rescheduled, and status remains `UPCOMING`.
