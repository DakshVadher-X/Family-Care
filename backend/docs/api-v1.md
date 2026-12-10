# FamilyCare Mobile REST API (v1)

Versioned JSON API for the FamilyCare Flutter mobile client.

- **Authentication:** `Authorization: Bearer <accessToken>` (HS256 JWT issued by `/api/auth/login` or `/api/auth/register`).
- **Scope & Isolation:** `/api/v1/**` accepts active, enabled family accounts only (when the Family portal is open). Staff/admin accounts always receive `403`. All IDs in JSON payloads are strings.
- **Idempotency:** State-creating `/api/v1/**` `POST` endpoints accept an optional `Idempotency-Key` header (max 128 chars). Replays within 7 days return the stored JSON response; keys are purged automatically after 7 days. Reusing the same `Idempotency-Key` on a different endpoint returns `409`.

---

## Standard Error Format

All API error responses from `/api/health`, `/api/auth/register`, `/api/auth/password/**`, and `/api/v1/**` use the following structure (`401`, `403`, `404`, `409`, `422`, `429`, `500`), without stack traces:

```json
{
  "error": "validation_error",
  "message": "Validation failed.",
  "fieldErrors": {
    "fullName": "Full name must be between 2 and 100 characters."
  }
}
```

| Status | Common `error` codes |
| ------ | -------------------- |
| `401`  | `unauthorized`, `invalid_token`, `invalid_reset_token` |
| `403`  | `portal_closed`, `staff_forbidden`, `account_inactive`, `forbidden` |
| `404`  | `not_found` |
| `409`  | `email_exists`, `idempotency_key_conflict` |
| `422`  | `validation_error`, `invalid_code`, `invalid_json` |
| `429`  | `rate_limited` |

---

## 1. Health

### `GET /api/health` (Public)

**Response `200 OK`**
```json
{
  "status": "UP"
}
```

---

## 2. Authentication & Password Recovery

### `POST /api/auth/register` (Public)

Creates a family account and provisions its household (or joins the invited household when a valid, unexpired, unused, email-matching `inviteToken` is provided). Submitted `role` / `householdId` fields are ignored. Rate limited to **5 requests/hour per IP**.

**Request**
```json
{
  "fullName": "Asha Patel",
  "email": "asha.patel@example.com",
  "phone": "+15551234567",
  "password": "StrongPass1",
  "inviteToken": null
}
```

**Response `201 Created`**
```json
{
  "accessToken": "eyJhbGciOiJIUzI1NiJ9...",
  "refreshToken": "x9K2p...base64url",
  "tokenType": "Bearer",
  "expiresIn": 900,
  "userId": "42",
  "email": "asha.patel@example.com",
  "fullName": "Asha Patel"
}
```

**Error Examples**
- Duplicate email -> `409 Conflict`
```json
{
  "error": "email_exists",
  "message": "An account with this email address already exists.",
  "fieldErrors": {
    "email": "An account with this email address already exists."
  }
}
```

---

### `POST /api/auth/login` (Public)

Optional header: `X-Client-Platform: ANDROID | IOS`

**Request**
```json
{
  "email": "asha.patel@example.com",
  "password": "StrongPass1"
}
```

**Response `200 OK`**
```json
{
  "accessToken": "eyJhbGciOiJIUzI1NiJ9...",
  "refreshToken": "a8J1q...base64url",
  "tokenType": "Bearer",
  "expiresIn": 900,
  "userId": "42",
  "email": "asha.patel@example.com",
  "fullName": "Asha Patel"
}
```

---

### `POST /api/auth/refresh` (Public)

Rotates a valid refresh token.

**Request**
```json
{
  "refreshToken": "a8J1q...base64url"
}
```

**Response `200 OK`**
```json
{
  "accessToken": "eyJhbGciOiJIUzI1NiJ9...",
  "refreshToken": "m3P9z...base64url",
  "tokenType": "Bearer",
  "expiresIn": 900
}
```

---

### `POST /api/auth/logout`

Revokes the supplied refresh token.

**Request**
```json
{
  "refreshToken": "m3P9z...base64url"
}
```

**Response `200 OK`**
```json
{
  "message": "Logged out successfully."
}
```

---

### `POST /api/auth/password/forgot` (Public)

Dispatches a 6-digit verification code (valid for 10 minutes, max 5 failed verify attempts). Always returns `202 Accepted` without revealing whether the email exists. Shares the website limits (3/hour per email, 10/hour per IP).

**Request**
```json
{
  "email": "asha.patel@example.com"
}
```

**Response `202 Accepted`**
```json
{
  "message": "If an account exists for this email, a verification code has been sent."
}
```

---

### `POST /api/auth/password/verify` (Public)

Verifies the 6-digit OTP code (max 20 attempts / 15 min per IP; max 5 failed attempts per code) and returns a signed 10-minute `resetToken` (`purpose = "reset"`).

**Request**
```json
{
  "email": "asha.patel@example.com",
  "code": "482910"
}
```

**Response `200 OK`**
```json
{
  "resetToken": "eyJhbGciOiJIUzI1NiJ9...",
  "expiresIn": 600
}
```

---

### `POST /api/auth/password/reset` (Public)

Resets the user's password using a valid, unconsumed `resetToken`. Enforces the same password rules as the website (>= 8 chars, at least 1 uppercase letter, at least 1 digit).

**Request**
```json
{
  "resetToken": "eyJhbGciOiJIUzI1NiJ9...",
  "newPassword": "UpdatedPass2"
}
```

**Response `200 OK`**
```json
{
  "message": "Password updated successfully."
}
```

---

## 3. Profile & Account (`/api/v1/me`)

### `GET /api/v1/me`

**Response `200 OK`**
```json
{
  "id": "42",
  "fullName": "Asha Patel",
  "email": "asha.patel@example.com",
  "phone": "+15551234567",
  "bloodGroup": "O+",
  "householdId": "12",
  "householdName": "Asha Patel's family",
  "householdRole": "FAMILY_ADMIN",
  "createdAt": "2026-11-26T18:10:05.123"
}
```

---

### `PUT /api/v1/me`

**Request**
```json
{
  "fullName": "Asha R. Patel",
  "phone": "+15557654321"
}
```

**Response `200 OK`**
```json
{
  "id": "42",
  "fullName": "Asha R. Patel",
  "email": "asha.patel@example.com",
  "phone": "+15557654321",
  "bloodGroup": "O+",
  "householdId": "12",
  "householdName": "Asha Patel's family",
  "householdRole": "FAMILY_ADMIN",
  "createdAt": "2026-11-26T18:10:05.123"
}
```

---

### `POST /api/v1/me/password`

**Request**
```json
{
  "currentPassword": "UpdatedPass2",
  "newPassword": "NewerPass3"
}
```

**Response `200 OK`**
```json
{
  "message": "Password updated successfully."
}
```

---

## 4. Support Tickets (`/api/v1/support`)

### `GET /api/v1/support/tickets`

Query parameters:
- `status` (optional): `ALL | OPEN | IN_PROGRESS | RESOLVED`
- `page` (optional, default `0`)
- `size` (optional, default `20`, max `50`)

**Response `200 OK`**
```json
{
  "items": [
    {
      "id": "101",
      "subject": "Medication reminder timing",
      "category": "MEDICINES",
      "priority": "MEDIUM",
      "status": "OPEN",
      "reopenCount": 0,
      "createdAt": "2026-11-26T18:15:00"
    }
  ],
  "page": 0,
  "size": 20,
  "totalElements": 1,
  "totalPages": 1
}
```

---

### `POST /api/v1/support/tickets`

Headers: optional `Idempotency-Key`. Max **5 tickets/day** per user. Tickets appear in the admin `/admin/tickets` view.

- `category`: `ACCOUNT | MEDICINES | APPOINTMENTS | BUG | OTHER` (default `OTHER`)
- `priority`: `LOW | MEDIUM | HIGH` (default `MEDIUM`)

**Request**
```json
{
  "subject": "Medication reminder timing",
  "category": "MEDICINES",
  "priority": "HIGH",
  "message": "Morning reminders arrived 30 minutes late on iOS."
}
```

**Response `201 Created`** (or `200 OK` on `Idempotency-Key` replay)
```json
{
  "id": "101",
  "subject": "Medication reminder timing",
  "category": "MEDICINES",
  "priority": "HIGH",
  "status": "OPEN",
  "reopenCount": 0,
  "createdAt": "2026-11-26T18:15:00",
  "messages": [
    {
      "id": "201",
      "authorType": "USER",
      "authorLabel": "Asha Patel",
      "body": "Morning reminders arrived 30 minutes late on iOS.",
      "createdAt": "2026-11-26T18:15:00"
    }
  ]
}
```

---

### `GET /api/v1/support/tickets/{id}`

Returns `404` when the ticket does not exist or belongs to another user.

**Response `200 OK`**
```json
{
  "id": "101",
  "subject": "Medication reminder timing",
  "category": "MEDICINES",
  "priority": "HIGH",
  "status": "OPEN",
  "reopenCount": 0,
  "createdAt": "2026-11-26T18:15:00",
  "messages": [
    {
      "id": "201",
      "authorType": "USER",
      "authorLabel": "Asha Patel",
      "body": "Morning reminders arrived 30 minutes late on iOS.",
      "createdAt": "2026-11-26T18:15:00"
    }
  ]
}
```

---

## 5. Emergency SOS (`/api/v1/emergency`)

### `POST /api/v1/emergency/sos`

Headers: optional `Idempotency-Key`, optional `X-Client-Platform: ANDROID | IOS`.
Idempotent on `clientEventId` (per user) and on `Idempotency-Key`. Rate limited to **10 SOS triggers/hour per user**. Recorded events have status `TRIGGERED` (`acknowledged: false`) and immediately appear in the admin SOS monitor.

**Request**
```json
{
  "latitude": 23.0225,
  "longitude": 72.5714,
  "accuracy": 12.5,
  "clientEventId": "f47ac10b-58cc-4372-a567-0e02b2c3d479"
}
```

**Response `201 Created`** (or `200 OK` on replay / duplicate `clientEventId`)
```json
{
  "id": "88",
  "householdId": "12",
  "triggeredByUserId": "42",
  "triggeredByName": "Asha Patel",
  "latitude": 23.0225,
  "longitude": 72.5714,
  "accuracy": 12.5,
  "clientEventId": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
  "status": "TRIGGERED",
  "acknowledged": false,
  "createdAt": "2026-11-26T18:20:10"
}
```

---

### `GET /api/v1/emergency/events`

Returns emergency SOS events scoped to the acting user's household (`FAMILY_MEMBER` sees only their own events; `FAMILY_ADMIN` and `CAREGIVER` see all household events).

Query parameters: `page` (default `0`), `size` (default `20`, max `50`).

**Response `200 OK`**
```json
{
  "items": [
    {
      "id": "88",
      "householdId": "12",
      "triggeredByUserId": "42",
      "triggeredByName": "Asha Patel",
      "latitude": 23.0225,
      "longitude": 72.5714,
      "accuracy": 12.5,
      "clientEventId": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
      "status": "TRIGGERED",
      "acknowledged": false,
      "createdAt": "2026-11-26T18:20:10"
    }
  ],
  "page": 0,
  "size": 20,
  "totalElements": 1,
  "totalPages": 1
}
```


### `POST /api/v1/emergency/events/{id}/cancel`

Cancels an active `TRIGGERED` SOS event. Only events in `TRIGGERED` status may be cancelled.

**Response `200 OK`**
```json
{
  "message": "SOS event cancelled."
}
```

### `GET /api/v1/emergency/contacts`

Lists all emergency contacts configured for the household (max 5).

**Response `200 OK`**
```json
{
  "items": [
    {
      "id": "1",
      "name": "Dr. Sarah Rao",
      "phone": "+919876543210",
      "relationship": "Doctor",
      "priority": 1,
      "createdAt": "2026-11-26T10:00:00"
    }
  ],
  "maxContacts": 5
}
```

### `POST /api/v1/emergency/contacts`

Creates a new emergency contact. Requires household admin role. Maximum 5 contacts per household.

**Request Body**
```json
{
  "name": "Dr. Sarah Rao",
  "phone": "+919876543210",
  "relationship": "Doctor",
  "priority": 1
}
```

**Response `201 Created`**
```json
{
  "id": "1",
  "name": "Dr. Sarah Rao",
  "phone": "+919876543210",
  "relationship": "Doctor",
  "priority": 1,
  "createdAt": "2026-11-26T10:00:00"
}
```

### `PUT /api/v1/emergency/contacts/{id}`

Updates an existing emergency contact.

### `DELETE /api/v1/emergency/contacts/{id}`

Removes an emergency contact.

---

## 6. Dashboard & Activities (`/api/v1`)

### `GET /api/v1/dashboard`

Returns comprehensive dashboard data including member counts, upcoming appointments, medicines scheduled for today with adherence tracking, and quick vitals summary.

Query parameters: `memberId` (optional, filter to specific family member).

**Response `200 OK`**
```json
{
  "userFirstName": "Asha",
  "greeting": "Good evening",
  "role": "FAMILY_ADMIN",
  "householdName": "Patel's family",
  "todayFormatted": "Thursday, November 27, 2026",
  "members": [...],
  "appointments": [...],
  "medicines": [...],
  "adherenceRate": 85,
  "takenCount": 3,
  "totalScheduledToday": 4
}
```

### `GET /api/v1/activities`

Returns recent household activity feed (medicines taken, appointments scheduled, vitals recorded, SOS events).

**Response `200 OK`**
```json
{
  "items": [
    {
      "id": "101",
      "type": "MEDICINE_TAKEN",
      "title": "Metformin 500mg taken",
      "timestamp": "2026-11-26T20:30:00",
      "relativeTime": "15 minutes ago"
    }
  ]
}
```

---

## 7. Family Members (`/api/v1/family-members`)

### `GET /api/v1/family-members`

Lists all family member profiles accessible to the acting user.

**Response `200 OK`**
```json
{
  "items": [
    {
      "id": "10",
      "fullName": "Asha Patel",
      "relationship": "Self",
      "dateOfBirth": "1985-04-12",
      "age": 41,
      "bloodType": "B+",
      "allergies": "Penicillin",
      "chronicConditions": "Hypertension",
      "initials": "AP"
    }
  ]
}
```

### `POST /api/v1/family-members`

Adds a new member profile to the household.

**Request Body**
```json
{
  "fullName": "Ramesh Patel",
  "relationship": "Father",
  "dateOfBirth": "1958-08-20",
  "bloodType": "O+",
  "allergies": "None",
  "chronicConditions": "Type 2 Diabetes"
}
```

**Response `201 Created`**

### `PUT /api/v1/family-members/{id}`

Updates an existing member profile.

### `DELETE /api/v1/family-members/{id}`

Deletes a member profile (prevented if medicines, appointments, or vitals are linked).

---

## 8. Medicines (`/api/v1/medicines`)

### `GET /api/v1/medicines`

Lists medicines for the household.

Query parameters: `memberId` (optional), `status` (`ALL`, `ACTIVE`, `INACTIVE`), `lowStock` (`true`/`false`).

**Response `200 OK`**
```json
{
  "items": [
    {
      "id": "25",
      "familyMemberId": "10",
      "familyMemberName": "Asha Patel",
      "name": "Metformin",
      "dosage": "500mg",
      "timeOfDay": "08:00 AM",
      "stockCount": 45,
      "lowStockThreshold": 10,
      "active": true,
      "takenToday": true,
      "lowStock": false
    }
  ]
}
```

### `POST /api/v1/medicines`

Creates a medicine reminder entry.

**Request Body**
```json
{
  "familyMemberId": "10",
  "name": "Metformin",
  "dosage": "500mg",
  "timeOfDay": "08:00 AM",
  "stockCount": 60,
  "lowStockThreshold": 10
}
```

**Response `201 Created`**

### `PUT /api/v1/medicines/{id}`

Updates medicine configuration.

### `POST /api/v1/medicines/{id}/take`

Marks a medicine dose as taken for today. Decrements stock and logs adherence.

**Response `200 OK`**
```json
{
  "success": true,
  "medicineId": 25,
  "stockCount": 44,
  "takenToday": true,
  "message": "Metformin marked as taken."
}
```

### `POST /api/v1/medicines/{id}/restock`

Restocks a medicine by adding a positive integer quantity to `stockCount`.

**Request Body**
```json
{
  "amount": 30
}
```

### `POST /api/v1/medicines/{id}/active`

Toggles active/inactive status.

### `DELETE /api/v1/medicines/{id}`

Soft-deactivates if history exists, or hard-deletes if no dosage history.

---

## 9. Appointments (`/api/v1/appointments`)

### `GET /api/v1/appointments`

Lists appointments.

Query parameters: `memberId` (optional), `tab` (`upcoming`, `past`), `page` (0-indexed).

**Response `200 OK`**
```json
{
  "items": [
    {
      "id": "31",
      "familyMemberId": "10",
      "familyMemberName": "Asha Patel",
      "doctorName": "Dr. Varma",
      "specialty": "Cardiology",
      "location": "City Clinic, Suite 400",
      "appointmentDate": "2026-12-05",
      "appointmentTime": "10:30 AM",
      "dateTimeIso": "2026-12-05T10:30:00",
      "status": "SCHEDULED",
      "notes": "Bring recent BP logs."
    }
  ],
  "page": 0,
  "size": 20,
  "totalElements": 1,
  "totalPages": 1
}
```

### `POST /api/v1/appointments`

Schedules a new appointment. Warns if time conflicts with existing appointment.

### `PUT /api/v1/appointments/{id}`

Updates appointment details.

### `POST /api/v1/appointments/{id}/cancel`

Cancels scheduled appointment.

### `POST /api/v1/appointments/{id}/complete`

Marks appointment as completed.

### `DELETE /api/v1/appointments/{id}`

Deletes appointment record.

---

## 10. Health Records (`/api/v1/records`)

### `GET /api/v1/records`

Lists stored health records (prescriptions, lab reports, doctor notes, scans).

Query parameters: `memberId` (optional), `type` (`ALL`, `PRESCRIPTION`, `LAB_REPORT`, `DISCHARGE_SUMMARY`, `OTHER`), `q` (search title/doctor/notes), `page` (0-indexed).

### `POST /api/v1/records`

Supports both `application/json` (metadata only) and `multipart/form-data` (metadata + uploaded PDF/image file).

### `GET /api/v1/records/{id}/file`

Securely downloads the record's attached file with path-traversal prevention.

### `DELETE /api/v1/records/{id}`

Deletes record metadata and securely deletes the underlying file from storage.

---

## 11. Vitals (`/api/v1/vitals`)

### `GET /api/v1/vitals`

Lists historical vital readings with normal/warning/critical status evaluated via `VitalStatusRules`.

Supported types: `BP` (Blood Pressure), `GLUCOSE` (Blood Sugar), `HEART_RATE`, `SPO2` (Oxygen Saturation), `TEMPERATURE`, `WEIGHT`.

### `POST /api/v1/vitals`

Logs a single vital reading.

**Request Body**
```json
{
  "familyMemberId": "10",
  "type": "BP",
  "value1": "120",
  "value2": "80",
  "recordedAt": "2026-11-26T08:00:00"
}
```

### `POST /api/v1/vitals/batch`

Logs multiple vital readings in a single atomic request (useful for IoT monitors or offline sync).

---

## 12. Family Chat (`/api/v1/chat/messages`)

### `GET /api/v1/chat/messages`

Polls household chat messages. Query parameter: `after` (message ID to fetch only newer messages).

### `POST /api/v1/chat/messages`

Sends a message to the household chat thread. Limit: 1000 characters, plain text only. Automatically broadcasts a real-time WebSocket event.

---

## 13. Notifications (`/api/v1/notifications`)

### `GET /api/v1/notifications`

Lists active notifications for the acting user (SOS alerts, low stock reminders, appointment alerts).

### `POST /api/v1/notifications/{id}/read`

Marks an individual notification as read.

### `POST /api/v1/notifications/read-all`

Marks all unread notifications for the user as read.

---

## 14. Real-Time WebSockets (STOMP over WebSocket)

### Connection
- **Endpoint**: `ws://<host>:8080/ws` (Plain WebSocket) or `http://<host>:8080/ws` (SockJS fallback)
- **Message Broker**: Simple in-memory broker handling `/topic` and `/queue`
- **Application Prefix**: `/app`

### STOMP Authentication
In the STOMP `CONNECT` frame, clients provide their JWT access token in the headers:
```
CONNECT
accept-version:1.2
heart-beat:10000,10000
Authorization:Bearer <jwt_access_token>
```

### Subscriptions
- **Household Broadast Topic**: `/topic/household.{householdId}` (also supports `/topic/household/{householdId}`)
- **User Queue**: `/topic/user.{userId}`

### Event Payload Schema
All events broadcasted over `/topic/household.{householdId}` follow the standard `RealtimeEventDto` schema:
```json
{
  "type": "MEDICINE",
  "action": "TAKEN",
  "householdId": "12",
  "entityId": "25",
  "timestamp": "2026-11-27T00:15:30.123Z",
  "payload": {
    "medicineId": 25,
    "stockCount": 44,
    "takenToday": true
  }
}
```

Supported `type` values:
- `MEDICINE`: actions `CREATED`, `UPDATED`, `TAKEN`, `UNDO_TAKEN`, `RESTOCKED`, `DELETED`
- `APPOINTMENT`: actions `CREATED`, `UPDATED`, `STATUS_CHANGED`, `DELETED`
- `RECORD`: actions `CREATED`, `UPDATED`, `DELETED`
- `VITAL`: actions `CREATED`, `BATCH_CREATED`, `DELETED`
- `FAMILY`: actions `CREATED`, `UPDATED`, `DELETED`
- `NOTIFICATION`: actions `READ`, `READ_ALL`
- `CHAT`: action `MESSAGE_SENT`
- `EMERGENCY`: actions `SOS_TRIGGERED`, `SOS_CANCELLED`
- `EMERGENCY_CONTACT`: actions `CREATED`, `UPDATED`, `DELETED`
