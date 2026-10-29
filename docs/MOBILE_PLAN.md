# FamilyCare Mobile Application Completion Plan
## Stage 0: Comprehensive Architectural Audit & Staged Implementation Roadmap

**Date:** October 28, 2026  
**Scope:** Mobile-First Flutter Implementation (Backend & Website Deferred)  
**Package:** `familycare` (`com.example.familycare`)  
**Flutter / Dart SDK:** Dart SDK `^3.12.2`  
**Target Platform:** Android (API 21+ / compileSdk 34+ / JVM 17)  

---

## 1. Executive Summary & Existing Features Audit

FamilyCare is a multi-generational healthcare and family medical vault application built in Flutter. The application adopts a modern, dark-themed healthcare aesthetic (`AppColors.darkBg` `#0B111E`, `primaryBlue` `#2563EB`, `secondaryTeal` `#0D9488`, `danger` `#EF4444`) with high-contrast Senior Mode ergonomics.

### Project Architecture & Entry Point
- **Root Directory:** `c:\Users\Dax\StudioProjects\FamilyCare`
- **Application ID:** `com.example.familycare` (Android `build.gradle.kts` with Kotlin DSL & Java 17 desugaring)
- **Entry Point:** `lib/main.dart` -> `FamilyCareApp`
  - Initializes 16 singletons/services sequentially before `runApp()`: `ThemeService`, `SeniorModeService`, `LanguageService`, `SettingsService`, `NotificationService`, `SyncQueueService`, `ActivityService`, `FamilyService`, `MedicineService`, `AppointmentService`, `RecordService`, `VitalsService`, `ShakeDetectorService`, `FamilyChatService`, `ApiClient`, `SupportTicketService`.
  - Routes initially to `SplashScreen` (`lib/screens/splash_screen.dart`), which verifies `AuthService.isLoggedIn()` and onboarding completion (`fc_onboarding_done`) before transitioning to `HomeScreen` or `LoginScreen`.
- **Primary Shell (`lib/screens/home_screen.dart`):**
  - Standard Mode: 4-tab clean architecture navigation (`Today`, `Family`, `Appointments`, `Records`).
  - Senior Mode: Simplified 2-button high-contrast navigation (`My Daily Pills`, `SOS & Family`) with 1.25x–1.35x text scaling clamp.

### Existing Feature Status Matrix

| Feature Area | Key Files | Implementation Status | Current Health |
|---|---|---|---|
| **Entry & Splash** | `main.dart`, `splash_screen.dart`, `onboarding_screen.dart` | Working | Working smoothly on device; infinite progress indicator causes test runner timeout unless pumped explicitly. |
| **Authentication & Session** | `login_screen.dart`, `signup_screen.dart`, `auth_service.dart` | Partially Working | Form validation, animated loading, password toggle, secure storage migration exist. **Issues:** Public role selector dropdown visible in UI; duplicate unused `signup_screen.dart`; forgot-password recovery endpoint needs truthful non-simulated UI. |
| **Biometric Authentication** | `local_auth`, `login_screen.dart`, `auth_service.dart` | Partially Working | `LocalAuthentication` checked in `login_screen.dart`. Biometric toggle in settings. Needs enrolled biometric check, graceful failure handling, and session unlock without bypass. |
| **Family Profiles & Roles** | `family_member_model.dart`, `family_tab.dart`, `family_service.dart`, `member_detail_screen.dart` | Partially Working | Member cards, vitals shortcuts, tracker band sync simulation, caregiver assignment exist. **Missing:** Role-based UI permission enforcement (`FAMILY_ADMIN`, `FAMILY_MEMBER`, `CAREGIVER`). All users currently see admin controls. |
| **Medicine Schedule & Reminders** | `medicine_model.dart`, `medicine_service.dart`, `dashboard_tab.dart`, `notification_service.dart` | Working (Core) | Daily adherence tracker, doses taken/total, slot filtering, rollover logic, stock decrement on mark-taken, local notifications via `flutter_local_notifications`. |
| **Medicine Scanner (OCR & Barcode)** | `ai_prescription_scanner_modal.dart`, `medicine_scan_service.dart`, `medicine_safety_service.dart` | Partially Working | On-device Google ML Kit text recognition for Latin packaging, strength/form/expiry extraction, allergy cross-referencing. **Missing:** Barcode scanning support, verified vs unverified catalogue ranking, full add-medicine form. |
| **Medical Records & PIN Vault** | `records_tab.dart`, `record_service.dart`, `pin_security_service.dart` | Working (Core) | 4-digit PIN setup, 5-attempt lockout (60s timer), file picking via `file_picker`, copying to app document sandbox, opening via `open_filex`. |
| **Doctor Appointments** | `appointments_tab.dart`, `appointment_service.dart`, `appointment_model.dart` | Working | Upcoming / Completed tabs, rescheduling modal, booking dialog, date/time pickers, appointment reminder notification scheduling. |
| **Health Vitals** | `vitals_tab.dart`, `vitals_service.dart`, `vitals_model.dart` | Working | BP, Glucose, Heart Rate, SpO2, Weight tracking, contextual tagging (Fasting, Post-Meal), normal clinical reference ranges, doctor summary export via `share_plus`. |
| **Emergency SOS & Shake** | `emergency_screen.dart`, `emergency_service.dart`, `shake_detector_service.dart`, `location_service.dart` | Working | 3 SOS modes, 3-second false alarm guard, cancel countdown, 3-spike shake accelerometer filtering, real GPS coordinates retrieval with fallback, SMS composer launch. |
| **In-App Family Chat** | `family_chat_modal.dart`, `family_chat_service.dart` | Working (Local) | Persistent local chat thread with pre-seeded family communications and auto-timestamping. |
| **Support Desk** | `help_support_modal.dart`, `support_ticket_service.dart` | Working (Local) | Local ticket creation, category selection, priority tagging, offline queueing. |
| **API Client & Sync Queue** | `api_client.dart`, `api_endpoints.dart`, `sync_queue_service.dart` | Working (Offline First) | Configurable base-URL, health check, offline write queueing, 401 token expiry routing. |
| **Localization & Senior Mode** | `language_service.dart`, `senior_mode_service.dart` | Working | 5 languages (English, Spanish, Hindi, French, German), reactive language change across all UI, high-contrast Senior Mode layout with morning check-in. |

---

## 2. Build Errors and Runtime Problems

### A. Static Analysis (`flutter analyze`)
- **Status:** **PASSED** (0 errors, 0 warnings, 0 lints).
- Codebase adheres strictly to `analysis_options.yaml` (using `flutter_lints ^6.0.0`).

### B. Compilation & APK Build (`flutter build apk --debug`)
- **Status:** **PASSED** (`build\app\outputs\flutter-apk\app-debug.apk` built in 44.5 seconds).
- Native desugaring (`com.android.tools:desugar_jdk_libs:2.1.4`), compileSdk, and Gradle 9.1 integration compile cleanly.

### C. Test Failures & Root Cause Analysis (`flutter test`)
Three test suites encountered test-time failures due to test harnesses lacking initialization or unhandled async mocks:

1. **`test/auth_test.dart` (Hangs / MissingPluginException):**
   - *Error:* `MissingPluginException(No implementation found for method read on channel plugins.it_nomads.com/flutter_secure_storage)`
   - *Cause:* `FlutterSecureStorage` was not mocked in test environment (`FlutterSecureStorage.setMockInitialValues({})` required in `setUp`).
   - *Hanging Cause:* In `testWidgets('navigates to LoginScreen when no session exists')`, `SplashScreen` contains a running `CircularProgressIndicator` which produces infinite frames; calling `tester.pumpAndSettle()` waits indefinitely for animations to settle, timing out after 10 minutes.
2. **`test/overflow_check_test.dart` (Bad state: No element):**
   - *Error:* `Bad state: No element` at `test/overflow_check_test.dart:127:51` during `QrHealthPassportModal` test.
   - *Cause:* `FamilyService.init()` was never called in the test's `setUp()`, leaving `FamilyService.currentMembers` empty when the test called `.first`.
   - *Note:* All 50 other screen/tab overflow tests across 5 screen resolutions (320x640, 360x640, 375x667, 390x844, 412x915) passed with zero layout overflows!
3. **`test/emergency_sos_test.dart` (Activity count expectation failure):**
   - *Error:* `Expected: a value greater than <0>, Actual: <0>`.
   - *Cause:* In `_executeSosDispatch()`, `LocationService.getCurrentLocation()` is awaited asynchronously while `onPressed: () { _executeSosDispatch(...); }` was not awaited by the widget test before checking `ActivityService.allActivities.length`.
4. **`test/tabs_and_theme_test.dart` (Grandma Rose text not found):**
   - *Error:* `Expected: exactly one matching candidate, Actual: 0` for "Grandma Rose".
   - *Cause:* `FamilyService.init()` was not called in test `setUp`, so the members list had not loaded default seed members.

---

## 3. Detailed Feature Breakdown: Working, Partially Working, or Missing

### 1. Authentication & Onboarding
- **Working:**
  - Login form fields (email, password) with validation.
  - Password show/hide toggle.
  - Remember-me persistence of email address.
  - Smooth login animated transition modal.
  - Onboarding carousel display once on fresh install (`fc_onboarding_done`).
  - Session clearing and logout dialog.
- **Partially Working:**
  - Public role dropdown in `LoginScreen` (`_selectedRole`) is exposed to user.
  - Biometric authentication check does not fall back cleanly with informative prompt when un-enrolled.
  - Password recovery: no dedicated recovery interface.
- **Missing / Redundant:**
  - Unused `signup_screen.dart` has conflicting role strings.

### 2. Family Roles & Permission Gates
- **Working:**
  - `UserModel` contains `role` (`FAMILY_ADMIN`, `FAMILY_MEMBER`, `CAREGIVER`).
  - Active user reactive state exposed via `AuthService.currentUserNotifier`.
- **Partially Working / Missing:**
  - Role-based UI restriction:
    - `FAMILY_ADMIN`: Should be the only role that can see "+ Add Member", assign caregivers, edit member profiles, and invite members.
    - `FAMILY_MEMBER`: Should see full view of their own profile, read-only summary of other household members, no permission to edit other members' medicines or records.
    - `CAREGIVER`: Should see only profiles assigned to them (`member.caregiver` matches or assigned), access their medication schedules and records, but no family administration controls.

### 3. Medicine Scanner & Add-Medicine Flow
- **Working:**
  - Camera & Gallery image picking.
  - On-device Latin OCR (`google_mlkit_text_recognition`).
  - Extraction of strength (e.g. 500mg, 10ml), dosage form (Tablet, Capsule, Syrup), expiration dates (EXP 08/28), and candidate names.
  - Safety allergy check against recipient's recorded allergies (`MedicineSafetyService`).
- **Missing:**
  - Barcode scanning integration (parsing EAN-13, UPC-A, Code-128, DataMatrix).
  - Verified vs Unverified catalog tagging (medicines entered manually or unmatched by OCR must be marked "Unverified").
  - Comprehensive Add-Medicine Form:
    - Medicine name, strength, dosage form.
    - Dosing frequency & repeat weekdays.
    - Time pickers for each dose.
    - Start date and end date / duration.
    - Meal timing (Before Meal, With Meal, After Meal).
    - Stock quantity and custom refill alert threshold.
    - Associated profile selection.
    - Full review/confirmation step before saving.

### 4. Medicine Reminders & Notifications
- **Working:**
  - Notification initialization and channel setup (`medicine_reminders`, `appointment_reminders`).
  - Daily scheduled local notification for medication times.
  - Notification rescheduling when medicines or settings change.
  - Cancellation on medicine deletion.
- **Missing / Needs Hardening:**
  - Android 12+ / 13+ / 14+ exact alarm permission declaration (`SCHEDULE_EXACT_ALARM`) and honest battery optimization guidance.
  - Custom repeat weekdays (e.g. Monday/Wednesday/Friday) instead of only every day.
  - Deterministic notification IDs to avoid hashing collision.

### 5. Medical Records, PDFs & Appointments
- **Working:**
  - Real document picking (`file_picker`) and local app storage copy.
  - Document viewing via `open_filex`.
  - 4-digit PIN setup, verification, and lockout.
  - Appointment booking, rescheduling, and status tracking.
- **Needs Hardening:**
  - Graceful error state if no PDF viewer app is installed on the device.
  - Explicit labeling of records as "Stored locally on this device" vs "Cloud Backed Up".
  - Sanitization of private file paths from user-facing UI.

### 6. Dashboard, SOS, Vitals, Chat & Support
- **Working:**
  - Dashboard compliance ring, slot selector, checklist, quick actions, recent activity feed.
  - SOS countdown, false-alarm cancellation, shake sensor spike filtering, real location fetching with fallback.
  - Multi-metric vitals tracking (BP, Glucose, HR, SpO2, Weight) with normal clinical guide and export.
  - In-app family chat modal and support desk.
- **Needs Clarification in UI:**
  - Honest labeling that multi-device remote chat, live SOS dispatch to other phones, and support desk tickets require a backend server.

---

## 4. Exact Files Proposed for Modification Across Stages

### Stage 1: Application Stability & Navigation
- `lib/screens/splash_screen.dart` — Replace infinite spinner with deterministic frame pump or bounded controller in testable manner; ensure timer cleanups.
- `test/auth_test.dart` — Mock `FlutterSecureStorage` and adjust widget test pump assertions to prevent timeouts.
- `test/overflow_check_test.dart` — Initialize `FamilyService.init()` in `setUp()` so member collection is populated.
- `test/emergency_sos_test.dart` — Await async dispatch completion before asserting on `ActivityService`.
- `test/tabs_and_theme_test.dart` — Call `FamilyService.init()` and `MockDataStore` seeding in test `setUp()`.

### Stage 2: Professional Login, Signup & Biometric Session UX
- `lib/screens/login_screen.dart` — Remove public role dropdown from login/signup; add clean "Forgot Password" dialog explaining backend requirement honestly; improve biometric unlock feedback and enrollment states.
- `lib/screens/signup_screen.dart` — Reconcile or retire duplicate file to ensure single consistent auth entry point.
- `lib/services/auth_service.dart` — Secure token fallback handling and session validation without plaintext storage.

### Stage 3: Family Roles & Profile-Based Permissions
- `lib/screens/tabs/family_tab.dart` — Implement role gates (`FAMILY_ADMIN`, `FAMILY_MEMBER`, `CAREGIVER`); show "+ Add Member" and "Assign Caregiver" only to Admin; filter profiles for Caregivers.
- `lib/screens/member_detail_screen.dart` — Enforce view-only restrictions for non-admin/unauthorized members; display role badges.
- `lib/services/family_service.dart` — Add helper methods for role-based profile filtering (`getAccessibleMembers(UserModel user)`).

### Stage 4: Medicine Scanning & Add-Medicine Flow
- `lib/models/medicine_model.dart` — Add fields: `isVerified`, `strength`, `form`, `frequency`, `repeatDays`, `mealTiming`, `startDate`, `endDate`, `refillThreshold`.
- `lib/widgets/ai_prescription_scanner_modal.dart` — Support barcode scan option; implement verified vs unverified status; rank catalogue matches.
- `lib/screens/tabs/dashboard_tab.dart` — Upgrade `_showAddMedicineDialog` to full-featured Add Medicine flow with scan shortcut, meal timing, weekday repeat, and refill threshold.
- `lib/services/medicine_scan_service.dart` — Add barcode detection parser and trusted reference catalogue matching.

### Stage 5: Medicine Reminders & Notifications
- `lib/services/notification_service.dart` — Support specific weekday repetition; deterministic notification IDs; exact alarm permission handling.
- `android/app/src/main/AndroidManifest.xml` — Add `SCHEDULE_EXACT_ALARM` / `USE_EXACT_ALARM` if required, and document battery optimization caveats.

### Stage 6: Medical Records, PDFs & Appointments
- `lib/screens/tabs/records_tab.dart` — Graceful handling for PDF opening failures; hide raw file system paths; label records as "Local Device Storage".
- `lib/services/record_service.dart` — Validation of file existence before opening; honest storage status.
- `lib/screens/tabs/appointments_tab.dart` — Role restrictions on booking/rescheduling; date/time validation.

### Stage 7: Dashboard, Vitals, SOS, Chat & Support
- `lib/screens/emergency_screen.dart` — Honest SOS dispatch note regarding SMS app launch vs backend notification.
- `lib/widgets/family_chat_modal.dart` — Label chat as local household communications vault.
- `lib/widgets/help_support_modal.dart` — Indicate offline ticket queue status.

### Stage 8: Local Persistence & Offline Behavior
- `lib/services/auth_service.dart` — Ensure account separation on logout and new login.
- `lib/services/sync_queue_service.dart` — Validate queue serialization and corrupted storage recovery.

### Stage 9: Final Mobile Verification & Documentation
- `docs/MOBILE_TEST_CHECKLIST.md`
- `docs/MOBILE_SETUP.md`
- `docs/KNOWN_LIMITATIONS.md`

---

## 5. Dependencies and Android Configuration Review

### Existing Dependencies (`pubspec.yaml`)
- `flutter`: SDK
- `cupertino_icons: ^1.0.8`
- `shared_preferences: ^2.5.5`
- `http: ^1.6.0`
- `intl: ^0.20.3`
- `url_launcher: ^6.3.2`
- `sensors_plus: ^7.1.1` (Shake detection accelerometer)
- `image_picker: ^1.2.4` (Camera/Gallery picker)
- `google_mlkit_text_recognition: ^0.17.1` (OCR)
- `geolocator: ^14.1.2` (Real GPS)
- `flutter_secure_storage: ^11.2.0` (KeyStore / Keychain)
- `local_auth: ^2.3.0` (Biometrics)
- `flutter_local_notifications: ^18.0.1` (Scheduled notifications)
- `timezone: ^0.10.0`
- `flutter_timezone: ^4.1.0`
- `file_picker: ^13.2.0` (Medical file import)
- `open_filex: ^5.0.0` (Native document opener)
- `share_plus: ^13.3.1` (Report export)
- `path_provider: ^2.1.5`
- `crypto: ^3.0.6`

### Dependencies Evaluation for Upcoming Stages
- All core packages are currently maintained and modern.
- Barcode scanning: `google_mlkit_barcode_scanning` or existing ML Kit capabilities can be leveraged if needed in Stage 4, or regex parsing of standard DataBar/EAN codes from OCR.
- No immediate package additions are needed for Stage 1.

### Android Configuration (`android/app/src/main/AndroidManifest.xml`)
- Existing Permissions:
  - `android.permission.CAMERA`
  - `android.permission.ACCESS_FINE_LOCATION`
  - `android.permission.ACCESS_COARSE_LOCATION`
  - `android.permission.USE_BIOMETRIC`
  - `android.permission.RECEIVE_BOOT_COMPLETED`
  - `android.permission.POST_NOTIFICATIONS`
  - `android.permission.VIBRATE`
- Upcoming Considerations:
  - `android.permission.SCHEDULE_EXACT_ALARM` for Android 13+ exact reminders if exact timing is selected in Stage 5.

---

## 6. Test Plan by Feature

| Test Suite | Purpose | Execution Command | Target Result |
|---|---|---|---|
| **Static Analysis** | Verify clean syntax, null-safety, and lint compliance | `flutter analyze` | 0 issues |
| **Auth & Security** | Login validation, secure storage, session restoration, logout | `flutter test test/auth_test.dart` | All tests pass |
| **Emergency & SOS** | False alarm guard countdown, cancel, GPS dispatch, shake detection | `flutter test test/emergency_sos_test.dart` | All tests pass |
| **Navigation & Tabs** | 4 tabs switching, Senior Mode toggle, ThemeService light/dark | `flutter test test/tabs_and_theme_test.dart` | All tests pass |
| **Localization & UI** | 5 languages reactivity, button click responses, pill checkboxes | `flutter test test/language_and_buttons_test.dart` | All tests pass |
| **Layout & Screen Overflow** | Zero overflow across 5 mobile resolutions (320px to 412px) | `flutter test test/overflow_check_test.dart` | All tests pass |
| **Full Regression Suite** | Complete automated test suite | `flutter test` | 100% tests pass |
| **Android Build** | Native compilation, bytecode desugaring, APK packaging | `flutter build apk --debug` | Exit code 0 |

---

## 7. Next Step: Stage 1 Readiness

Upon your approval ("continue"), Stage 1 will be implemented immediately:
1. Fix test harness setup in `test/auth_test.dart`, `test/overflow_check_test.dart`, `test/tabs_and_theme_test.dart`, and `test/emergency_sos_test.dart`.
2. Ensure `SplashScreen` has test-safe animation settling without timing out.
3. Validate that `flutter test` passes 100% with zero disabled tests.
4. Verify Android debug APK build remains intact.
5. Provide detailed Stage 1 verification report and wait for your go-ahead.
