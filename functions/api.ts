import { Hono } from "hono";
import { cors } from "hono/cors";
import { Pool } from "pg";
import { attachDatabasePool } from "@neon/functions";
import bcrypt from "bcryptjs";
import { SignJWT, jwtVerify } from "jose";
import crypto from "node:crypto";
import nodemailer from "nodemailer";

const connectionString =
  process.env.HEALTHCARE_DATABASE_URL || process.env.DATABASE_URL;

if (!connectionString) {
  throw new Error("DATABASE_URL / HEALTHCARE_DATABASE_URL is not configured.");
}

const pool = new Pool({
  connectionString,
  max: 5,
  ssl: { rejectUnauthorized: false },
});
attachDatabasePool(pool);

const JWT_SECRET =
  process.env.JWT_SECRET ||
  "9e75e8943b1079b5adf45c84d21526f0f7507e394389e2e63ca5a54ca5a9427d";
const jwtKey = new TextEncoder().encode(JWT_SECRET);
const ACCESS_TOKEN_TTL_SECONDS = 86400; // 24h

type AuthContext = {
  userId: number;
  email: string;
  householdId: number;
  householdName: string;
  householdRole: string;
};

function normalizeRole(role?: string | null): string {
  if (!role) return "FAMILY_ADMIN";
  const u = role.trim().toUpperCase();
  if (u === "CAREGIVER") return "CAREGIVER";
  if (u === "FAMILY_MEMBER" || u === "MEMBER") return "FAMILY_MEMBER";
  return "FAMILY_ADMIN";
}

function sha256Hex(raw: string): string {
  return crypto.createHash("sha256").update(raw, "utf8").digest("hex");
}

async function signAccessToken(user: {
  id: number;
  email: string;
}): Promise<string> {
  return new SignJWT({
    userId: user.id,
    role: "ROLE_USER",
  })
    .setProtectedHeader({ alg: "HS256" })
    .setIssuer("healthcare-familycare")
    .setSubject(user.email)
    .setIssuedAt()
    .setExpirationTime(`${ACCESS_TOKEN_TTL_SECONDS}s`)
    .sign(jwtKey);
}

async function issueSession(user: {
  id: number;
  email: string;
  full_name: string;
  role: string | null;
}) {
  const accessToken = await signAccessToken(user);
  const rawRefresh = crypto.randomBytes(32).toString("base64url");
  const tokenHash = sha256Hex(rawRefresh);
  const expiresAt = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000);

  await Promise.all([
    pool.query("UPDATE users SET last_login_at = NOW() WHERE id = $1", [user.id]),
    pool.query(
      `INSERT INTO refresh_tokens (user_id, token_hash, expires_at, revoked, created_at)
       VALUES ($1, $2, $3, false, NOW())`,
      [user.id, tokenHash, expiresAt]
    ),
  ]);

  return {
    accessToken,
    refreshToken: rawRefresh,
    tokenType: "Bearer",
    expiresIn: ACCESS_TOKEN_TTL_SECONDS,
    userId: String(user.id),
    email: user.email,
    fullName: user.full_name || "",
    role: user.role || "FAMILY_ADMIN",
  };
}

async function resolveAuth(authHeader?: string): Promise<AuthContext | null> {
  if (!authHeader || !authHeader.startsWith("Bearer ")) return null;
  const token = authHeader.slice(7).trim();
  if (!token) return null;

  try {
    const { payload } = await jwtVerify(token, jwtKey, {
      issuer: "healthcare-familycare",
    });
    const userId = Number(payload.userId);
    if (!Number.isFinite(userId) || userId <= 0) return null;

    const uRes = await pool.query(
      "SELECT id, email, full_name, role, status, enabled, platform_role FROM users WHERE id = $1",
      [userId]
    );
    if (uRes.rows.length === 0) return null;
    const u = uRes.rows[0];
    if (!u.enabled || u.status !== "ACTIVE" || u.platform_role) return null;

    const hmRes = await pool.query(
      `SELECT hm.household_id, hm.role, h.name AS household_name
       FROM household_members hm
       JOIN households h ON h.id = hm.household_id
       WHERE hm.user_id = $1 AND hm.status = 'ACTIVE'
       ORDER BY hm.id ASC
       LIMIT 1`,
      [userId]
    );

    let householdId = hmRes.rows[0]?.household_id
      ? Number(hmRes.rows[0].household_id)
      : 0;
    let householdName = hmRes.rows[0]?.household_name || `${u.full_name}'s family`;
    let householdRole = hmRes.rows[0]?.role || u.role || "FAMILY_ADMIN";

    if (!householdId) {
      const hIns = await pool.query(
        "INSERT INTO households (name, created_by, created_at) VALUES ($1, $2, NOW()) RETURNING id, name",
        [householdName, userId]
      );
      householdId = Number(hIns.rows[0].id);
      householdName = hIns.rows[0].name;
      await pool.query(
        `INSERT INTO household_members (household_id, user_id, role, status, joined_at)
         VALUES ($1, $2, $3, 'ACTIVE', NOW())`,
        [householdId, userId, householdRole]
      );
    }

    return {
      userId,
      email: u.email,
      householdId,
      householdName,
      householdRole,
    };
  } catch {
    return null;
  }
}

const app = new Hono();

app.use("*", cors());

app.get("/api/health", async (c) => {
  try {
    await pool.query("SELECT 1");
    return c.json({ status: "UP", database: "HealthCare", runtime: "neon-functions" });
  } catch (err: any) {
    return c.json({ status: "DOWN", error: err?.message }, 500);
  }
});

// ============================================================================
// AUTH ENDPOINTS
// ============================================================================

app.post("/api/auth/login", async (c) => {
  const body = await c.req.json().catch(() => ({}));
  const email = String(body?.email || "").trim().toLowerCase();
  const password = String(body?.password || "");

  if (!email || !password) {
    return c.json({ error: "Email and password are required." }, 400);
  }

  const res = await pool.query(
    "SELECT id, email, full_name, password, role, status, enabled, platform_role FROM users WHERE LOWER(email) = $1 LIMIT 1",
    [email]
  );

  if (res.rows.length === 0) {
    return c.json({ error: "Invalid email address or password." }, 401);
  }

  const user = res.rows[0];
  if (user.platform_role) {
    return c.json(
      { error: "Staff accounts must sign in through the web admin portal." },
      403
    );
  }
  if (!user.enabled) {
    return c.json(
      { error: "Account is disabled. Please contact support." },
      403
    );
  }
  if (user.status !== "ACTIVE") {
    return c.json(
      { error: "Account is suspended. Please contact support." },
      403
    );
  }

  const valid = await bcrypt.compare(password, user.password);
  if (!valid) {
    return c.json({ error: "Invalid email address or password." }, 401);
  }

  const session = await issueSession(user);
  return c.json(session, 200);
});

app.post("/api/auth/register", async (c) => {
  const body = await c.req.json().catch(() => ({}));
  const fullName = String(body?.fullName || "").trim();
  const email = String(body?.email || "").trim().toLowerCase();
  const phone = body?.phone ? String(body.phone).trim() : null;
  const password = String(body?.password || "");
  const role = normalizeRole(body?.role);

  const fieldErrors: Record<string, string> = {};
  if (fullName.length < 2 || fullName.length > 100) {
    fieldErrors.fullName = "Full name must be between 2 and 100 characters.";
  }
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    fieldErrors.email = "Please enter a valid email address.";
  }
  if (phone && phone.length > 20) {
    fieldErrors.phone = "Phone number must be at most 20 characters.";
  }
  if (password.length < 8 || !/[A-Z]/.test(password) || !/[0-9]/.test(password)) {
    fieldErrors.password =
      "Password must be at least 8 characters long and contain at least one uppercase letter and one digit.";
  }

  if (Object.keys(fieldErrors).length > 0) {
    return c.json(
      { error: "validation_error", message: "Validation failed.", fieldErrors },
      422
    );
  }

  const existing = await pool.query(
    "SELECT id FROM users WHERE LOWER(email) = $1 LIMIT 1",
    [email]
  );
  if (existing.rows.length > 0) {
    return c.json(
      {
        error: "email_exists",
        message: "An account with this email address already exists.",
        fieldErrors: {
          email: "An account with this email address already exists.",
        },
      },
      409
    );
  }

  const hashed = await bcrypt.hash(password, 10);
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const uIns = await client.query(
      `INSERT INTO users (
        full_name, email, phone_number, password, role, platform_role,
        status, enabled, email_verified, auth_provider, must_change_password,
        created_at, updated_at
      ) VALUES ($1, $2, $3, $4, $5, NULL, 'ACTIVE', true, true, 'LOCAL', false, NOW(), NOW())
      RETURNING id, email, full_name, role`,
      [fullName, email, phone, hashed, role]
    );
    const createdUser = uIns.rows[0];

    const hIns = await client.query(
      "INSERT INTO households (name, created_by, created_at) VALUES ($1, $2, NOW()) RETURNING id",
      [`${fullName}'s family`, createdUser.id]
    );
    await client.query(
      `INSERT INTO household_members (household_id, user_id, role, status, joined_at)
       VALUES ($1, $2, $3, 'ACTIVE', NOW())`,
      [hIns.rows[0].id, createdUser.id, role]
    );
    await client.query("COMMIT");

    const session = await issueSession(createdUser);
    return c.json(session, 201);
  } catch (err) {
    await client.query("ROLLBACK");
    throw err;
  } finally {
    client.release();
  }
});

app.post("/api/auth/refresh", async (c) => {
  const body = await c.req.json().catch(() => ({}));
  const rawRefresh = String(body?.refreshToken || "").trim();
  if (!rawRefresh) {
    return c.json({ error: "refreshToken is required." }, 400);
  }

  const hash = sha256Hex(rawRefresh);
  const res = await pool.query(
    `SELECT rt.id AS rt_id, rt.expires_at, rt.revoked, u.id, u.email, u.full_name, u.role, u.status, u.enabled
     FROM refresh_tokens rt
     JOIN users u ON u.id = rt.user_id
     WHERE rt.token_hash = $1 LIMIT 1`,
    [hash]
  );

  if (res.rows.length === 0) {
    return c.json({ error: "Invalid refresh token." }, 401);
  }
  const row = res.rows[0];
  if (row.revoked || new Date(row.expires_at) < new Date() || !row.enabled || row.status !== "ACTIVE") {
    return c.json({ error: "Refresh token expired or revoked." }, 401);
  }

  await pool.query("UPDATE refresh_tokens SET revoked = true WHERE id = $1", [row.rt_id]);
  const session = await issueSession(row);
  return c.json(session, 200);
});

app.post("/api/auth/logout", async (c) => {
  const body = await c.req.json().catch(() => ({}));
  const rawRefresh = String(body?.refreshToken || "").trim();
  if (rawRefresh) {
    await pool.query("UPDATE refresh_tokens SET revoked = true WHERE token_hash = $1", [
      sha256Hex(rawRefresh),
    ]);
  }
  return c.json({ message: "Logged out." }, 200);
});

app.post("/api/auth/password/forgot", async (c) => {
  const body = await c.req.json().catch(() => ({}));
  const email = String(body?.email || "").trim().toLowerCase();

  if (email) {
    const uRes = await pool.query(
      "SELECT id, email, full_name, status, enabled, platform_role FROM users WHERE LOWER(email) = $1 LIMIT 1",
      [email]
    );
    if (uRes.rows.length > 0) {
      const u = uRes.rows[0];
      if (u.enabled && u.status === "ACTIVE" && !u.platform_role) {
        const otp = String(crypto.randomInt(100000, 1000000));
        const codeHash = sha256Hex(otp);

        await pool.query(
          "UPDATE password_reset_tokens SET used = true WHERE user_id = $1 AND used = false",
          [u.id]
        );
        await pool.query(
          `INSERT INTO password_reset_tokens (user_id, code_hash, expires_at, attempts, verified, used, created_at)
           VALUES ($1, $2, NOW() + INTERVAL '15 minutes', 0, false, false, NOW())`,
          [u.id, codeHash]
        );

        const smtpUser = process.env.SMTP_USER;
        const smtpPass = process.env.SMTP_PASS;
        if (smtpUser && smtpPass) {
          try {
            const transporter = nodemailer.createTransport({
              host: "smtp.gmail.com",
              port: 465,
              secure: true,
              auth: { user: smtpUser, pass: smtpPass },
              connectionTimeout: 5000,
              greetingTimeout: 5000,
              socketTimeout: 8000,
            });
            await transporter.sendMail({
              from: `"FamilyCare Security" <${smtpUser}>`,
              to: u.email,
              subject: "FamilyCare Password Reset Verification Code",
              text: `Hello ${u.full_name || "User"},\n\nYour 6-digit FamilyCare password reset code is: ${otp}\n\nThis code expires in 15 minutes. If you did not request this, please ignore this email.`,
              html: `<div style="font-family:sans-serif;max-width:480px;margin:auto;padding:24px;border:1px solid #e2e8f0;border-radius:12px;">
                <h2 style="color:#2563EB;margin-top:0;">FamilyCare Password Reset</h2>
                <p>Hello ${u.full_name || "User"},</p>
                <p>Use this 6-digit verification code to reset your password:</p>
                <div style="font-size:32px;font-weight:bold;letter-spacing:6px;color:#0F172A;background:#F1F5F9;padding:16px;text-align:center;border-radius:8px;margin:16px 0;">${otp}</div>
                <p style="color:#64748B;font-size:13px;">This code expires in 15 minutes.</p>
              </div>`,
            });
          } catch (mailErr: any) {
            console.error("SMTP send error:", mailErr?.message || mailErr);
            return c.json(
              {
                error: "email_delivery_failed",
                message: `Could not send verification email: ${mailErr?.message || "SMTP error"}`,
              },
              502
            );
          }
        }
      }
    }
  }

  return c.json(
    { message: "If an account exists for this email, a verification code has been sent." },
    202
  );
});

app.post("/api/auth/password/verify", async (c) => {
  const body = await c.req.json().catch(() => ({}));
  const email = String(body?.email || "").trim().toLowerCase();
  const code = String(body?.code || "").trim();

  const fieldErrors: Record<string, string> = {};
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    fieldErrors.email = "Please enter a valid email address.";
  }
  if (!code) {
    fieldErrors.code = "Verification code is required.";
  }
  if (Object.keys(fieldErrors).length > 0) {
    return c.json(
      { error: "validation_error", message: "Validation failed.", fieldErrors },
      422
    );
  }

  const uRes = await pool.query(
    "SELECT id, email FROM users WHERE LOWER(email) = $1 AND enabled = true AND status = 'ACTIVE' LIMIT 1",
    [email]
  );
  if (uRes.rows.length === 0) {
    return c.json(
      {
        error: "invalid_code",
        message: "Invalid or expired verification code.",
        fieldErrors: { code: "Invalid or expired verification code." },
      },
      422
    );
  }

  const user = uRes.rows[0];
  const tokRes = await pool.query(
    `SELECT * FROM password_reset_tokens
     WHERE user_id = $1 AND used = false AND expires_at > NOW()
     ORDER BY id DESC LIMIT 1`,
    [user.id]
  );

  if (tokRes.rows.length === 0) {
    return c.json(
      {
        error: "invalid_code",
        message: "Invalid or expired verification code.",
        fieldErrors: { code: "Invalid or expired verification code." },
      },
      422
    );
  }

  const tok = tokRes.rows[0];
  if (Number(tok.attempts) >= 5) {
    return c.json(
      { error: "rate_limited", message: "Too many verification attempts. Please try again later." },
      429
    );
  }

  if (sha256Hex(code) !== tok.code_hash) {
    await pool.query("UPDATE password_reset_tokens SET attempts = attempts + 1 WHERE id = $1", [
      tok.id,
    ]);
    return c.json(
      {
        error: "invalid_code",
        message: "Invalid verification code.",
        fieldErrors: { code: "Invalid verification code." },
      },
      422
    );
  }

  await pool.query("UPDATE password_reset_tokens SET verified = true WHERE id = $1", [tok.id]);

  const resetToken = await new SignJWT({
    purpose: "PASSWORD_RESET",
    userId: Number(user.id),
    tokenId: Number(tok.id),
  })
    .setProtectedHeader({ alg: "HS256" })
    .setIssuer("healthcare-familycare")
    .setSubject(user.email)
    .setIssuedAt()
    .setExpirationTime("15m")
    .sign(jwtKey);

  return c.json({ resetToken, expiresIn: 900 }, 200);
});

app.post("/api/auth/password/reset", async (c) => {
  const body = await c.req.json().catch(() => ({}));
  const resetToken = String(body?.resetToken || "").trim();
  const newPassword = String(body?.newPassword || "");

  const fieldErrors: Record<string, string> = {};
  if (!resetToken) fieldErrors.resetToken = "Reset token is required.";
  if (newPassword.length < 8 || !/[A-Z]/.test(newPassword) || !/[0-9]/.test(newPassword)) {
    fieldErrors.newPassword =
      "Password must be at least 8 characters long and contain at least one uppercase letter and one digit.";
  }
  if (Object.keys(fieldErrors).length > 0) {
    return c.json(
      { error: "validation_error", message: "Validation failed.", fieldErrors },
      422
    );
  }

  try {
    const { payload } = await jwtVerify(resetToken, jwtKey, {
      issuer: "healthcare-familycare",
    });
    if (payload.purpose !== "PASSWORD_RESET") {
      return c.json({ error: "invalid_reset_token", message: "Reset token is invalid or has expired." }, 401);
    }

    const userId = Number(payload.userId);
    const tokenId = Number(payload.tokenId);

    const tokRes = await pool.query(
      "SELECT * FROM password_reset_tokens WHERE id = $1 AND user_id = $2 AND verified = true AND used = false AND expires_at > NOW()",
      [tokenId, userId]
    );
    if (tokRes.rows.length === 0) {
      return c.json({ error: "invalid_reset_token", message: "Reset token is invalid or has expired." }, 401);
    }

    const hashed = await bcrypt.hash(newPassword, 10);
    await Promise.all([
      pool.query("UPDATE users SET password = $1, updated_at = NOW() WHERE id = $2", [
        hashed,
        userId,
      ]),
      pool.query("UPDATE password_reset_tokens SET used = true WHERE id = $1", [tokenId]),
      pool.query("UPDATE refresh_tokens SET revoked = true WHERE user_id = $1", [userId]),
    ]);

    return c.json({ message: "Password updated successfully." }, 200);
  } catch {
    return c.json({ error: "invalid_reset_token", message: "Reset token is invalid or has expired." }, 401);
  }
});

// ============================================================================
// PROTECTED /api/v1/** ENDPOINTS
// ============================================================================

app.use("/api/v1/*", async (c, next) => {
  const auth = await resolveAuth(c.req.header("Authorization"));
  if (!auth) {
    return c.json({ error: "invalid_token", message: "Authentication required." }, 401);
  }
  c.set("auth" as never, auth as never);
  await next();
});

app.get("/api/v1/me", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const uRes = await pool.query(
    "SELECT id, full_name, email, phone_number, blood_group, created_at FROM users WHERE id = $1",
    [auth.userId]
  );
  const u = uRes.rows[0];
  return c.json({
    id: String(u.id),
    fullName: u.full_name || "",
    email: u.email,
    phone: u.phone_number || null,
    bloodGroup: u.blood_group || "Unknown",
    householdId: String(auth.householdId),
    householdName: auth.householdName,
    householdRole: auth.householdRole,
    createdAt: u.created_at ? new Date(u.created_at).toISOString() : null,
  });
});

app.put("/api/v1/me", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const body = await c.req.json().catch(() => ({}));
  const fullName = String(body?.fullName || "").trim();
  const phone = body?.phone ? String(body.phone).trim() : null;

  if (fullName.length < 2 || fullName.length > 100) {
    return c.json(
      {
        error: "validation_error",
        message: "Validation failed.",
        fieldErrors: { fullName: "Full name must be between 2 and 100 characters." },
      },
      422
    );
  }

  await pool.query(
    "UPDATE users SET full_name = $1, phone_number = $2, updated_at = NOW() WHERE id = $3",
    [fullName, phone, auth.userId]
  );

  const uRes = await pool.query(
    "SELECT id, full_name, email, phone_number, blood_group, created_at FROM users WHERE id = $1",
    [auth.userId]
  );
  const u = uRes.rows[0];
  return c.json({
    id: String(u.id),
    fullName: u.full_name || "",
    email: u.email,
    phone: u.phone_number || null,
    bloodGroup: u.blood_group || "Unknown",
    householdId: String(auth.householdId),
    householdName: auth.householdName,
    householdRole: auth.householdRole,
    createdAt: u.created_at ? new Date(u.created_at).toISOString() : null,
  });
});

app.post("/api/v1/me/password", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const body = await c.req.json().catch(() => ({}));
  const currentPassword = String(body?.currentPassword || "");
  const newPassword = String(body?.newPassword || "");

  if (!currentPassword || newPassword.length < 8) {
    return c.json({ error: "validation_error", message: "Invalid password payload." }, 422);
  }

  const uRes = await pool.query("SELECT password FROM users WHERE id = $1", [auth.userId]);
  const valid = await bcrypt.compare(currentPassword, uRes.rows[0].password);
  if (!valid) {
    return c.json(
      {
        error: "validation_error",
        message: "Current password is incorrect.",
        fieldErrors: { currentPassword: "Current password is incorrect." },
      },
      422
    );
  }

  const hashed = await bcrypt.hash(newPassword, 10);
  await pool.query("UPDATE users SET password = $1, updated_at = NOW() WHERE id = $2", [
    hashed,
    auth.userId,
  ]);
  await pool.query("UPDATE refresh_tokens SET revoked = true WHERE user_id = $1", [auth.userId]);
  return c.json({ message: "Password updated successfully." });
});

app.get("/api/v1/dashboard", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const [fm, med, apt, vit] = await Promise.all([
    pool.query("SELECT COUNT(*) FROM family_members WHERE household_id = $1", [auth.householdId]),
    pool.query("SELECT COUNT(*) FROM medicines WHERE household_id = $1 AND active = true", [auth.householdId]),
    pool.query("SELECT COUNT(*) FROM appointments WHERE household_id = $1 AND status = 'UPCOMING'", [auth.householdId]),
    pool.query("SELECT COUNT(*) FROM vital_readings WHERE household_id = $1", [auth.householdId]),
  ]);
  return c.json({
    householdId: String(auth.householdId),
    householdName: auth.householdName,
    familyMemberCount: Number(fm.rows[0].count),
    activeMedicineCount: Number(med.rows[0].count),
    upcomingAppointmentCount: Number(apt.rows[0].count),
    vitalReadingCount: Number(vit.rows[0].count),
  });
});

// Family Members
function toFamilyMemberDto(r: any) {
  return {
    id: String(r.id),
    name: r.full_name,
    relation: r.relationship || "Family Member",
    age: r.age ?? 30,
    bloodType: r.blood_type || "Unknown",
    condition: r.chronic_conditions || "None",
    allergies: r.allergies || "None",
    caregiver: r.caregiver || "",
    status: r.status || "Good",
    metric: r.metric || "Stable",
    colorValue: Number(r.color_value || 0xFF3B82F6),
    iconKey: r.icon_key || "person",
    emergencyPhone: r.emergency_phone || "",
    hasTrackerBand: Boolean(r.has_tracker_band),
  };
}

app.get("/api/v1/family-members", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const res = await pool.query(
    "SELECT * FROM family_members WHERE household_id = $1 ORDER BY id ASC",
    [auth.householdId]
  );
  return c.json({ items: res.rows.map(toFamilyMemberDto) });
});

app.post("/api/v1/family-members", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const b = await c.req.json().catch(() => ({}));
  const res = await pool.query(
    `INSERT INTO family_members (
      full_name, relationship, age, blood_type, chronic_conditions, allergies,
      caregiver, status, metric, emergency_phone, has_tracker_band, icon_key,
      color_value, user_id, household_id, created_at, updated_at
    ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,NOW(),NOW())
    RETURNING *`,
    [
      b.name || b.fullName || "Family Member",
      b.relation || b.relationship || "Member",
      b.age ?? 30,
      b.bloodType || "Unknown",
      b.condition || b.chronicConditions || "None",
      b.allergies || "None",
      b.caregiver || "",
      b.status || "Good",
      b.metric || "Stable",
      b.emergencyPhone || "",
      Boolean(b.hasTrackerBand),
      b.iconKey || "person",
      b.colorValue || 0xFF3B82F6,
      auth.userId,
      auth.householdId,
    ]
  );
  return c.json(toFamilyMemberDto(res.rows[0]), 201);
});

app.put("/api/v1/family-members/:id", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const id = Number(c.req.param("id"));
  const b = await c.req.json().catch(() => ({}));
  const res = await pool.query(
    `UPDATE family_members
     SET full_name = COALESCE(NULLIF($1, ''), full_name),
         relationship = COALESCE(NULLIF($2, ''), relationship),
         age = COALESCE($3, age),
         blood_type = COALESCE(NULLIF($4, ''), blood_type),
         chronic_conditions = COALESCE($5, chronic_conditions),
         allergies = COALESCE($6, allergies),
         caregiver = COALESCE($7, caregiver),
         status = COALESCE(NULLIF($8, ''), status),
         metric = COALESCE(NULLIF($9, ''), metric),
         emergency_phone = COALESCE($10, emergency_phone),
         updated_at = NOW()
     WHERE id = $11 AND household_id = $12
     RETURNING *`,
    [
      String(b.name || b.fullName || "").trim(),
      String(b.relation || b.relationship || "").trim(),
      b.age != null ? Number(b.age) : null,
      String(b.bloodType || "").trim(),
      b.condition ?? b.chronicConditions ?? null,
      b.allergies ?? null,
      b.caregiver ?? null,
      String(b.status || "").trim(),
      String(b.metric || "").trim(),
      b.emergencyPhone ?? null,
      id,
      auth.householdId,
    ]
  );
  if (res.rows.length === 0) return c.json({ error: "Family member not found." }, 404);
  return c.json(toFamilyMemberDto(res.rows[0]));
});

app.delete("/api/v1/family-members/:id", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  await pool.query("DELETE FROM family_members WHERE id = $1 AND household_id = $2", [
    Number(c.req.param("id")),
    auth.householdId,
  ]);
  return c.json({ deleted: true });
});

// Medicines
function toMedicineDto(r: any) {
  return {
    id: String(r.id),
    name: r.name,
    dosage: r.dosage || "",
    timeOfDay: r.time_of_day || "08:00 AM",
    stockCount: r.stock_count ?? 0,
    lowStockThreshold: r.low_stock_threshold ?? 5,
    active: Boolean(r.active),
    takenToday: Boolean(r.taken_today),
    familyMemberId: r.family_member_id ? String(r.family_member_id) : null,
    memberName: r.member_name || "Self / Family",
  };
}

app.get("/api/v1/medicines", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const res = await pool.query(
    `SELECT m.*, fm.full_name AS member_name,
            EXISTS (
              SELECT 1 FROM medicine_logs ml
              WHERE ml.medicine_id = m.id AND ml.taken_at::date = CURRENT_DATE
            ) AS taken_today
     FROM medicines m
     LEFT JOIN family_members fm ON fm.id = m.family_member_id
     WHERE m.household_id = $1
     ORDER BY m.id DESC`,
    [auth.householdId]
  );
  return c.json({ items: res.rows.map(toMedicineDto) });
});

app.post("/api/v1/medicines", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const b = await c.req.json().catch(() => ({}));
  const familyMemberId = b.familyMemberId ? Number(b.familyMemberId) : null;
  const res = await pool.query(
    `INSERT INTO medicines (
      name, dosage, time_of_day, stock_count, low_stock_threshold, active,
      family_member_id, user_id, household_id, created_at, updated_at
    ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,NOW(),NOW()) RETURNING *`,
    [
      b.name || "Medicine",
      b.dosage || "",
      b.timeOfDay || "08:00 AM",
      b.stockCount ?? 30,
      b.lowStockThreshold ?? 5,
      b.active ?? true,
      familyMemberId,
      auth.userId,
      auth.householdId,
    ]
  );
  const r = res.rows[0];
  let memberName = "Self / Family";
  if (familyMemberId) {
    const fmRes = await pool.query(
      "SELECT full_name FROM family_members WHERE id = $1 AND household_id = $2",
      [familyMemberId, auth.householdId]
    );
    if (fmRes.rows[0]?.full_name) memberName = fmRes.rows[0].full_name;
  }
  return c.json(toMedicineDto({ ...r, member_name: memberName, taken_today: false }), 201);
});

app.post("/api/v1/medicines/:id/take", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const id = Number(c.req.param("id"));
  const b = await c.req.json().catch(() => ({}));
  const taken = b.taken !== false;

  if (taken) {
    await pool.query(
      `INSERT INTO medicine_logs (medicine_id, taken_at)
       SELECT $1, NOW()
       WHERE NOT EXISTS (
         SELECT 1 FROM medicine_logs WHERE medicine_id = $1 AND taken_at::date = CURRENT_DATE
       )`,
      [id]
    );
    await pool.query(
      "UPDATE medicines SET stock_count = GREATEST(0, COALESCE(stock_count, 0) - 1), updated_at = NOW() WHERE id = $1 AND household_id = $2",
      [id, auth.householdId]
    );
  } else {
    await pool.query(
      "DELETE FROM medicine_logs WHERE medicine_id = $1 AND taken_at::date = CURRENT_DATE",
      [id]
    );
  }

  const res = await pool.query(
    `SELECT m.*, fm.full_name AS member_name,
            EXISTS (
              SELECT 1 FROM medicine_logs ml
              WHERE ml.medicine_id = m.id AND ml.taken_at::date = CURRENT_DATE
            ) AS taken_today
     FROM medicines m
     LEFT JOIN family_members fm ON fm.id = m.family_member_id
     WHERE m.id = $1 AND m.household_id = $2`,
    [id, auth.householdId]
  );
  if (res.rows.length === 0) return c.json({ taken });
  return c.json(toMedicineDto(res.rows[0]));
});

app.post("/api/v1/medicines/:id/restock", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const id = Number(c.req.param("id"));
  const b = await c.req.json().catch(() => ({}));
  const amount = Number(b.amount ?? 30);
  await pool.query(
    "UPDATE medicines SET stock_count = COALESCE(stock_count, 0) + $1, updated_at = NOW() WHERE id = $2 AND household_id = $3",
    [amount, id, auth.householdId]
  );
  const res = await pool.query(
    `SELECT m.*, fm.full_name AS member_name,
            EXISTS (
              SELECT 1 FROM medicine_logs ml
              WHERE ml.medicine_id = m.id AND ml.taken_at::date = CURRENT_DATE
            ) AS taken_today
     FROM medicines m
     LEFT JOIN family_members fm ON fm.id = m.family_member_id
     WHERE m.id = $1 AND m.household_id = $2`,
    [id, auth.householdId]
  );
  if (res.rows.length === 0) return c.json({ restocked: true });
  return c.json(toMedicineDto(res.rows[0]));
});

app.put("/api/v1/medicines/:id", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const id = Number(c.req.param("id"));
  const b = await c.req.json().catch(() => ({}));
  await pool.query(
    `UPDATE medicines
     SET name = COALESCE(NULLIF($1, ''), name),
         dosage = COALESCE($2, dosage),
         time_of_day = COALESCE(NULLIF($3, ''), time_of_day),
         stock_count = COALESCE($4, stock_count),
         updated_at = NOW()
     WHERE id = $5 AND household_id = $6`,
    [
      String(b.name || "").trim(),
      b.dosage !== undefined ? String(b.dosage) : null,
      String(b.timeOfDay || "").trim(),
      b.stockCount != null ? Number(b.stockCount) : null,
      id,
      auth.householdId,
    ]
  );
  const res = await pool.query(
    `SELECT m.*, fm.full_name AS member_name,
            EXISTS (
              SELECT 1 FROM medicine_logs ml
              WHERE ml.medicine_id = m.id AND ml.taken_at::date = CURRENT_DATE
            ) AS taken_today
     FROM medicines m
     LEFT JOIN family_members fm ON fm.id = m.family_member_id
     WHERE m.id = $1 AND m.household_id = $2`,
    [id, auth.householdId]
  );
  if (res.rows.length === 0) return c.json({ error: "Medicine not found." }, 404);
  return c.json(toMedicineDto(res.rows[0]));
});

app.delete("/api/v1/medicines/:id", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  await pool.query("DELETE FROM medicines WHERE id = $1 AND household_id = $2", [
    Number(c.req.param("id")),
    auth.householdId,
  ]);
  return c.json({ deleted: true });
});

// Appointments
function toAppointmentDto(r: any) {
  return {
    id: String(r.id),
    doctorName: r.doctor_name,
    specialty: r.specialty || "General",
    dateTime: r.date_time ? new Date(r.date_time).toISOString() : new Date().toISOString(),
    scheduledAt: r.date_time ? new Date(r.date_time).toISOString() : null,
    status: r.status || "UPCOMING",
    notes: r.notes || "",
    clinicAddress: r.notes || "",
    memberTarget: r.member_name || "Family Member",
    familyMemberId: r.family_member_id ? String(r.family_member_id) : null,
  };
}

app.get("/api/v1/appointments", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const res = await pool.query(
    `SELECT a.*, fm.full_name AS member_name
     FROM appointments a
     LEFT JOIN family_members fm ON fm.id = a.family_member_id
     WHERE a.household_id = $1
     ORDER BY a.date_time DESC`,
    [auth.householdId]
  );
  return c.json({ items: res.rows.map(toAppointmentDto) });
});

app.post("/api/v1/appointments", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const b = await c.req.json().catch(() => ({}));
  const dt = b.scheduledAt || b.dateTime || new Date().toISOString();
  const familyMemberId = b.familyMemberId ? Number(b.familyMemberId) : null;
  const res = await pool.query(
    `INSERT INTO appointments (doctor_name, specialty, date_time, status, notes, family_member_id, user_id, household_id, created_at)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,NOW()) RETURNING *`,
    [
      b.doctorName || "Doctor",
      b.specialty || "General",
      new Date(dt),
      b.status || "UPCOMING",
      b.notes || b.clinicAddress || "",
      familyMemberId,
      auth.userId,
      auth.householdId,
    ]
  );
  const r = res.rows[0];
  return c.json(toAppointmentDto(r), 201);
});

app.put("/api/v1/appointments/:id", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const id = Number(c.req.param("id"));
  const b = await c.req.json().catch(() => ({}));
  const dt = b.scheduledAt || b.dateTime;
  const res = await pool.query(
    `UPDATE appointments
     SET doctor_name = COALESCE(NULLIF($1, ''), doctor_name),
         specialty = COALESCE(NULLIF($2, ''), specialty),
         date_time = COALESCE($3::timestamp, date_time),
         status = COALESCE(NULLIF($4, ''), status),
         notes = COALESCE($5, notes)
     WHERE id = $6 AND household_id = $7
     RETURNING *`,
    [
      String(b.doctorName || "").trim(),
      String(b.specialty || "").trim(),
      dt ? new Date(dt) : null,
      String(b.status || "").trim(),
      b.notes ?? b.clinicAddress ?? null,
      id,
      auth.householdId,
    ]
  );
  if (res.rows.length === 0) return c.json({ error: "Appointment not found." }, 404);
  return c.json(toAppointmentDto(res.rows[0]));
});

app.post("/api/v1/appointments/:id/cancel", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const res = await pool.query(
    "UPDATE appointments SET status = 'CANCELLED' WHERE id = $1 AND household_id = $2 RETURNING *",
    [Number(c.req.param("id")), auth.householdId]
  );
  if (res.rows.length === 0) return c.json({ error: "Appointment not found." }, 404);
  return c.json(toAppointmentDto(res.rows[0]));
});

app.post("/api/v1/appointments/:id/complete", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const res = await pool.query(
    "UPDATE appointments SET status = 'COMPLETED' WHERE id = $1 AND household_id = $2 RETURNING *",
    [Number(c.req.param("id")), auth.householdId]
  );
  if (res.rows.length === 0) return c.json({ error: "Appointment not found." }, 404);
  return c.json(toAppointmentDto(res.rows[0]));
});

app.delete("/api/v1/appointments/:id", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  await pool.query("DELETE FROM appointments WHERE id = $1 AND household_id = $2", [
    Number(c.req.param("id")),
    auth.householdId,
  ]);
  return c.json({ deleted: true });
});

// Vitals
function toVitalDto(r: any) {
  return {
    id: String(r.id),
    type: r.type,
    value1: r.value_1,
    value2: r.value_2,
    unit: r.unit,
    status: r.status || "NORMAL",
    recordedAt: new Date(r.recorded_at).toISOString(),
    familyMemberId: r.family_member_id ? String(r.family_member_id) : null,
    memberName: r.member_name || "Self / Family",
  };
}

app.get("/api/v1/vitals", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const res = await pool.query(
    `SELECT vr.*, fm.full_name AS member_name
     FROM vital_readings vr
     LEFT JOIN family_members fm ON fm.id = vr.family_member_id
     WHERE vr.household_id = $1
     ORDER BY vr.recorded_at DESC
     LIMIT 150`,
    [auth.householdId]
  );
  return c.json({ items: res.rows.map(toVitalDto) });
});

app.post("/api/v1/vitals", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const b = await c.req.json().catch(() => ({}));
  const res = await pool.query(
    `INSERT INTO vital_readings (type, value_1, value_2, unit, status, recorded_at, family_member_id, user_id, household_id)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9) RETURNING *`,
    [
      b.type || "BLOOD_PRESSURE",
      Number(b.value1 ?? b.bloodPressureSys ?? 120),
      b.value2 ?? b.bloodPressureDia ?? null,
      b.unit || "mmHg",
      b.status || "NORMAL",
      b.recordedAt ? new Date(b.recordedAt) : new Date(),
      b.familyMemberId ? Number(b.familyMemberId) : null,
      auth.userId,
      auth.householdId,
    ]
  );
  return c.json(toVitalDto(res.rows[0]), 201);
});

app.post("/api/v1/vitals/batch", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const b = await c.req.json().catch(() => ({}));
  const list = Array.isArray(b.readings) ? b.readings : Array.isArray(b.items) ? b.items : [];
  const inserted = [];
  for (const item of list) {
    const res = await pool.query(
      `INSERT INTO vital_readings (type, value_1, value_2, unit, status, recorded_at, family_member_id, user_id, household_id)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9) RETURNING *`,
      [
        item.type || "HEART_RATE",
        Number(item.value1 ?? 72),
        item.value2 ?? null,
        item.unit || "",
        item.status || "NORMAL",
        item.recordedAt ? new Date(item.recordedAt) : new Date(),
        item.familyMemberId ? Number(item.familyMemberId) : null,
        auth.userId,
        auth.householdId,
      ]
    );
    inserted.push(toVitalDto(res.rows[0]));
  }
  return c.json({ items: inserted }, 201);
});

app.delete("/api/v1/vitals/:id", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  await pool.query("DELETE FROM vital_readings WHERE id = $1 AND household_id = $2", [
    Number(c.req.param("id")),
    auth.householdId,
  ]);
  return c.json({ deleted: true });
});

// Emergency Contacts & SOS
app.get("/api/v1/emergency/contacts", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const res = await pool.query(
    "SELECT * FROM emergency_contacts WHERE household_id = $1 ORDER BY priority ASC, id ASC",
    [auth.householdId]
  );
  return c.json({
    items: res.rows.map((r) => ({
      id: String(r.id),
      name: r.name,
      phone: r.phone,
      relationship: r.relationship,
      priority: r.priority,
    })),
  });
});

app.post("/api/v1/emergency/contacts", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const b = await c.req.json().catch(() => ({}));
  const res = await pool.query(
    `INSERT INTO emergency_contacts (name, phone, relationship, priority, user_id, household_id, created_at, updated_at)
     VALUES ($1,$2,$3,$4,$5,$6,NOW(),NOW()) RETURNING *`,
    [
      b.name || "Emergency Contact",
      b.phone || "",
      b.relationship || "Family",
      Number(b.priority ?? 1),
      auth.userId,
      auth.householdId,
    ]
  );
  const r = res.rows[0];
  return c.json(
    { id: String(r.id), name: r.name, phone: r.phone, relationship: r.relationship, priority: r.priority },
    201
  );
});

app.put("/api/v1/emergency/contacts/:id", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const id = Number(c.req.param("id"));
  const b = await c.req.json().catch(() => ({}));
  const res = await pool.query(
    `UPDATE emergency_contacts
     SET name = COALESCE(NULLIF($1, ''), name),
         phone = COALESCE(NULLIF($2, ''), phone),
         relationship = COALESCE(NULLIF($3, ''), relationship),
         priority = COALESCE($4, priority),
         updated_at = NOW()
     WHERE id = $5 AND household_id = $6
     RETURNING *`,
    [
      String(b.name || "").trim(),
      String(b.phone || "").trim(),
      String(b.relationship || "").trim(),
      b.priority != null ? Number(b.priority) : null,
      id,
      auth.householdId,
    ]
  );
  if (res.rows.length === 0) return c.json({ error: "Contact not found." }, 404);
  const r = res.rows[0];
  return c.json({
    id: String(r.id),
    name: r.name,
    phone: r.phone,
    relationship: r.relationship,
    priority: r.priority,
  });
});

app.delete("/api/v1/emergency/contacts/:id", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  await pool.query("DELETE FROM emergency_contacts WHERE id = $1 AND household_id = $2", [
    Number(c.req.param("id")),
    auth.householdId,
  ]);
  return c.json({ deleted: true });
});

app.get("/api/v1/emergency/events", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const res = await pool.query(
    "SELECT * FROM emergency_events WHERE household_id = $1 ORDER BY created_at DESC LIMIT 50",
    [auth.householdId]
  );
  return c.json({
    items: res.rows.map((r) => ({
      id: String(r.id),
      latitude: r.latitude,
      longitude: r.longitude,
      accuracy: r.accuracy,
      status: r.status || "ACTIVE",
      clientEventId: r.client_event_id,
      createdAt: new Date(r.created_at).toISOString(),
    })),
  });
});

app.post("/api/v1/emergency/sos", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const b = await c.req.json().catch(() => ({}));
  const clientEventId = b.clientEventId || crypto.randomUUID();

  const existing = await pool.query(
    "SELECT id, status, created_at FROM emergency_events WHERE user_id = $1 AND client_event_id = $2 LIMIT 1",
    [auth.userId, clientEventId]
  );
  if (existing.rows.length > 0) {
    const r = existing.rows[0];
    return c.json({ id: String(r.id), status: r.status, createdAt: r.created_at }, 200);
  }

  const res = await pool.query(
    `INSERT INTO emergency_events (latitude, longitude, accuracy, status, user_id, household_id, client_event_id, created_at)
     VALUES ($1,$2,$3,'ACTIVE',$4,$5,$6,NOW())
     RETURNING id, status, created_at`,
    [
      b.latitude != null ? Number(b.latitude) : null,
      b.longitude != null ? Number(b.longitude) : null,
      b.accuracy != null ? Number(b.accuracy) : null,
      auth.userId,
      auth.householdId,
      clientEventId,
    ]
  );
  const r = res.rows[0];
  return c.json({ id: String(r.id), status: r.status, createdAt: r.created_at }, 201);
});

app.post("/api/v1/emergency/events/:id/cancel", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const res = await pool.query(
    "UPDATE emergency_events SET status = 'CANCELLED' WHERE id = $1 AND household_id = $2 RETURNING id, status",
    [Number(c.req.param("id")), auth.householdId]
  );
  if (res.rows.length === 0) return c.json({ error: "Event not found." }, 404);
  return c.json({ id: String(res.rows[0].id), status: res.rows[0].status });
});

// Health Records & File Storage
function formatBytesHelper(bytes: number | null | undefined): string {
  const b = Number(bytes || 0);
  if (b <= 0) return "--";
  const units = ["B", "KB", "MB", "GB"];
  let val = b;
  let i = 0;
  while (val >= 1024 && i < units.length - 1) {
    val /= 1024;
    i++;
  }
  return `${val.toFixed(i === 0 ? 0 : 1)} ${units[i]}`;
}

async function ensureHealthRecordFilesTable() {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS health_record_files (
      record_id BIGINT PRIMARY KEY REFERENCES health_records(id) ON DELETE CASCADE,
      content_type VARCHAR(255),
      file_name VARCHAR(255),
      data BYTEA NOT NULL,
      created_at TIMESTAMP NOT NULL DEFAULT NOW()
    )
  `);
}

function toRecordDto(r: any) {
  return {
    id: String(r.id),
    title: r.title,
    type: r.type,
    recordDate: r.record_date
      ? new Date(r.record_date).toISOString().substring(0, 10)
      : new Date().toISOString().substring(0, 10),
    notes: r.notes || "",
    facility: r.facility || "",
    memberName: r.member_name || "Self / Family",
    familyMemberId: r.family_member_id ? String(r.family_member_id) : null,
    hasFile: Boolean(r.stored_name || r.file_name || r.has_blob),
    fileName: r.file_name || null,
    contentType: r.content_type || null,
    sizeBytes: r.size_bytes != null ? Number(r.size_bytes) : 0,
    fileSizeFormatted: formatBytesHelper(r.size_bytes),
  };
}

app.get("/api/v1/records", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  await ensureHealthRecordFilesTable();
  const res = await pool.query(
    `SELECT hr.*, fm.full_name AS member_name, (hrf.record_id IS NOT NULL) AS has_blob
     FROM health_records hr
     LEFT JOIN family_members fm ON fm.id = hr.family_member_id
     LEFT JOIN health_record_files hrf ON hrf.record_id = hr.id
     WHERE hr.household_id = $1
     ORDER BY hr.record_date DESC, hr.id DESC`,
    [auth.householdId]
  );
  const items = res.rows.map(toRecordDto);
  return c.json({
    items,
    page: 0,
    totalPages: 1,
    totalElements: items.length,
  });
});

app.post("/api/v1/records", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  await ensureHealthRecordFilesTable();

  const contentTypeHeader = c.req.header("content-type") || "";
  let title = "";
  let type = "OTHER";
  let recordDate = new Date().toISOString().substring(0, 10);
  let notes = "";
  let facility = "";
  let familyMemberId: number | null = null;
  let fileBuffer: Buffer | null = null;
  let fileName: string | null = null;
  let fileContentType: string | null = null;

  if (contentTypeHeader.includes("multipart/form-data")) {
    const form = await c.req.parseBody();
    title = String(form.title || "").trim();
    type = String(form.type || "OTHER").trim().toUpperCase();
    recordDate = String(form.recordDate || recordDate).trim().substring(0, 10);
    notes = String(form.notes || "").trim();
    facility = String(form.facility || "").trim();
    if (form.familyMemberId) {
      const parsed = Number(form.familyMemberId);
      if (Number.isFinite(parsed) && parsed > 0) familyMemberId = parsed;
    }
    const uploaded = form.file;
    if (uploaded && typeof uploaded === "object" && "arrayBuffer" in uploaded) {
      const f = uploaded as File;
      const ab = await f.arrayBuffer();
      fileBuffer = Buffer.from(ab);
      fileName = f.name || "document";
      fileContentType = f.type || "application/octet-stream";
    }
  } else {
    const b = await c.req.json().catch(() => ({}));
    title = String(b.title || "").trim();
    type = String(b.type || "OTHER").trim().toUpperCase();
    recordDate = String(b.recordDate || recordDate).trim().substring(0, 10);
    notes = String(b.notes || "").trim();
    facility = String(b.facility || "").trim();
    if (b.familyMemberId) {
      const parsed = Number(b.familyMemberId);
      if (Number.isFinite(parsed) && parsed > 0) familyMemberId = parsed;
    }
  }

  if (!title) {
    title = fileName || "Medical Record";
  }

  const sizeBytes = fileBuffer ? fileBuffer.length : 0;
  const storedName = fileBuffer ? `${crypto.randomUUID()}_${fileName || "file"}` : null;

  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const ins = await client.query(
      `INSERT INTO health_records (
        title, type, record_date, notes, facility,
        file_name, content_type, size_bytes, stored_name,
        family_member_id, user_id, household_id, created_at
      ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,NOW())
      RETURNING *`,
      [
        title,
        type,
        recordDate,
        notes || null,
        facility || null,
        fileName,
        fileContentType,
        sizeBytes,
        storedName,
        familyMemberId,
        auth.userId,
        auth.householdId,
      ]
    );
    const created = ins.rows[0];
    if (fileBuffer && fileBuffer.length > 0) {
      await client.query(
        `INSERT INTO health_record_files (record_id, content_type, file_name, data, created_at)
         VALUES ($1, $2, $3, $4, NOW())`,
        [created.id, fileContentType, fileName, fileBuffer]
      );
    }
    await client.query("COMMIT");

    let memberName = "Self / Family";
    if (familyMemberId) {
      const fmRes = await pool.query(
        "SELECT full_name FROM family_members WHERE id = $1 AND household_id = $2",
        [familyMemberId, auth.householdId]
      );
      if (fmRes.rows[0]?.full_name) memberName = fmRes.rows[0].full_name;
    }

    return c.json(
      toRecordDto({ ...created, member_name: memberName, has_blob: Boolean(fileBuffer) }),
      201
    );
  } catch (err) {
    await client.query("ROLLBACK");
    throw err;
  } finally {
    client.release();
  }
});

app.get("/api/v1/records/:id/file", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  await ensureHealthRecordFilesTable();
  const id = Number(c.req.param("id"));
  const res = await pool.query(
    `SELECT hrf.data, hrf.content_type, hrf.file_name
     FROM health_record_files hrf
     JOIN health_records hr ON hr.id = hrf.record_id
     WHERE hrf.record_id = $1 AND hr.household_id = $2`,
    [id, auth.householdId]
  );
  if (res.rows.length === 0) {
    return c.json({ error: "File not found." }, 404);
  }
  const row = res.rows[0];
  return new Response(row.data, {
    status: 200,
    headers: {
      "Content-Type": row.content_type || "application/octet-stream",
      "Content-Disposition": `inline; filename="${row.file_name || "record"}"`,
    },
  });
});

app.put("/api/v1/records/:id", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const id = Number(c.req.param("id"));
  const b = await c.req.json().catch(() => ({}));
  const res = await pool.query(
    `UPDATE health_records
     SET title = COALESCE(NULLIF($1, ''), title),
         type = COALESCE(NULLIF($2, ''), type),
         record_date = COALESCE($3::date, record_date),
         notes = COALESCE($4, notes)
     WHERE id = $5 AND household_id = $6
     RETURNING *`,
    [
      String(b.title || "").trim(),
      String(b.type || "").trim().toUpperCase(),
      b.recordDate ? String(b.recordDate).trim().substring(0, 10) : null,
      b.notes !== undefined ? String(b.notes) : null,
      id,
      auth.householdId,
    ]
  );
  if (res.rows.length === 0) return c.json({ error: "Record not found." }, 404);
  return c.json(toRecordDto(res.rows[0]));
});

app.delete("/api/v1/records/:id", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  await pool.query("DELETE FROM health_records WHERE id = $1 AND household_id = $2", [
    Number(c.req.param("id")),
    auth.householdId,
  ]);
  return c.json({ deleted: true });
});

// Activity Logs
app.get("/api/v1/activities", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const res = await pool.query(
    "SELECT * FROM activity_logs WHERE household_id = $1 ORDER BY occurred_at DESC, id DESC LIMIT 50",
    [auth.householdId]
  );
  return c.json({
    items: res.rows.map((r) => ({
      id: String(r.id),
      title: r.title,
      subtitle: r.description || "",
      type: r.type,
      timestamp: new Date(r.occurred_at).toISOString(),
    })),
  });
});

app.post("/api/v1/activities", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const b = await c.req.json().catch(() => ({}));
  const res = await pool.query(
    `INSERT INTO activity_logs (title, description, type, occurred_at, user_id, household_id, created_at)
     VALUES ($1,$2,$3,NOW(),$4,$5,NOW()) RETURNING *`,
    [
      b.title || "Activity",
      b.description || b.subtitle || "",
      b.type || "MEDICINE",
      auth.userId,
      auth.householdId,
    ]
  );
  const r = res.rows[0];
  return c.json(
    {
      id: String(r.id),
      title: r.title,
      subtitle: r.description || "",
      type: r.type,
      timestamp: new Date(r.occurred_at).toISOString(),
    },
    201
  );
});

// Notifications
app.get("/api/v1/notifications", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const res = await pool.query(
    `SELECT * FROM household_notifications
     WHERE household_id = $1 AND recipient_user_id = $2
     ORDER BY created_at DESC LIMIT 50`,
    [auth.householdId, auth.userId]
  );
  return c.json({
    items: res.rows.map((r) => ({
      id: String(r.id),
      message: r.message,
      type: r.notification_type,
      readAt: r.read_at ? new Date(r.read_at).toISOString() : null,
      createdAt: new Date(r.created_at).toISOString(),
    })),
  });
});

app.post("/api/v1/notifications/:id/read", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  await pool.query(
    "UPDATE household_notifications SET read_at = NOW() WHERE id = $1 AND recipient_user_id = $2",
    [Number(c.req.param("id")), auth.userId]
  );
  return c.json({ read: true });
});

app.post("/api/v1/notifications/read-all", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  await pool.query(
    "UPDATE household_notifications SET read_at = NOW() WHERE household_id = $1 AND recipient_user_id = $2 AND read_at IS NULL",
    [auth.householdId, auth.userId]
  );
  return c.json({ ok: true });
});

// Family Chat
app.get("/api/v1/chat/messages", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const res = await pool.query(
    `SELECT cm.*, u.full_name AS sender_name, u.role AS sender_role
     FROM chat_messages cm
     JOIN users u ON u.id = cm.sender_id
     WHERE cm.household_id = $1
     ORDER BY cm.created_at ASC, cm.id ASC
     LIMIT 100`,
    [auth.householdId]
  );
  return c.json({
    messages: res.rows.map((r) => ({
      id: String(r.id),
      body: r.body,
      senderName: r.sender_name || "Family Member",
      senderRole: r.sender_role || "FAMILY_MEMBER",
      ownMessage: Number(r.sender_id) === auth.userId,
      createdAt: new Date(r.created_at).toISOString(),
    })),
  });
});

app.post("/api/v1/chat/messages", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const b = await c.req.json().catch(() => ({}));
  const body = String(b.body || "").trim();
  if (!body) return c.json({ error: "Message body is required." }, 400);

  const ins = await pool.query(
    `INSERT INTO chat_messages (body, household_id, sender_id, created_at)
     VALUES ($1, $2, $3, NOW()) RETURNING *`,
    [body, auth.householdId, auth.userId]
  );
  const uRes = await pool.query("SELECT full_name, role FROM users WHERE id = $1", [auth.userId]);
  const r = ins.rows[0];
  return c.json(
    {
      id: String(r.id),
      body: r.body,
      senderName: uRes.rows[0]?.full_name || "Family Member",
      senderRole: uRes.rows[0]?.role || "FAMILY_MEMBER",
      ownMessage: true,
      createdAt: new Date(r.created_at).toISOString(),
    },
    201
  );
});

// Support Tickets
app.get("/api/v1/support/tickets", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const ticketsRes = await pool.query(
    "SELECT * FROM support_tickets WHERE user_id = $1 ORDER BY created_at DESC",
    [auth.userId]
  );
  const items = [];
  for (const t of ticketsRes.rows) {
    const msgsRes = await pool.query(
      "SELECT * FROM support_ticket_messages WHERE ticket_id = $1 ORDER BY created_at ASC",
      [t.id]
    );
    items.push({
      id: String(t.id),
      subject: t.subject,
      category: t.category || "GENERAL",
      priority: t.priority || "MEDIUM",
      status: t.status || "OPEN",
      createdAt: new Date(t.created_at).toISOString(),
      messages: msgsRes.rows.map((m) => ({
        id: String(m.id),
        body: m.body,
        authorType: m.author_type,
        createdAt: new Date(m.created_at).toISOString(),
      })),
    });
  }
  return c.json({ items });
});

app.post("/api/v1/support/tickets", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const b = await c.req.json().catch(() => ({}));
  const subject = String(b.subject || "").trim() || "Support Request";
  const bodyText = String(b.description || b.body || subject).trim();
  const category = String(b.category || "GENERAL").trim().toUpperCase();
  const priority = String(b.priority || "MEDIUM").trim().toUpperCase();

  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const tIns = await client.query(
      `INSERT INTO support_tickets (subject, category, priority, status, user_id, reopen_count, created_at)
       VALUES ($1,$2,$3,'OPEN',$4,0,NOW()) RETURNING *`,
      [subject, category, priority, auth.userId]
    );
    const t = tIns.rows[0];
    const mIns = await client.query(
      `INSERT INTO support_ticket_messages (ticket_id, author_type, author_user_id, body, created_at)
       VALUES ($1,'USER',$2,$3,NOW()) RETURNING *`,
      [t.id, auth.userId, bodyText]
    );
    await client.query("COMMIT");
    return c.json(
      {
        id: String(t.id),
        subject: t.subject,
        category: t.category,
        priority: t.priority,
        status: t.status,
        createdAt: new Date(t.created_at).toISOString(),
        messages: [
          {
            id: String(mIns.rows[0].id),
            body: mIns.rows[0].body,
            authorType: "USER",
            createdAt: new Date(mIns.rows[0].created_at).toISOString(),
          },
        ],
      },
      201
    );
  } catch (err) {
    await client.query("ROLLBACK");
    throw err;
  } finally {
    client.release();
  }
});

app.post("/api/v1/support/tickets/:id/reply", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const ticketId = Number(c.req.param("id"));
  const b = await c.req.json().catch(() => ({}));
  const bodyText = String(b.body || b.message || "").trim();
  if (!bodyText) return c.json({ error: "Reply body is required." }, 400);

  const mIns = await pool.query(
    `INSERT INTO support_ticket_messages (ticket_id, author_type, author_user_id, body, created_at)
     VALUES ($1,'USER',$2,$3,NOW()) RETURNING *`,
    [ticketId, auth.userId, bodyText]
  );
  return c.json({ id: String(mIns.rows[0].id), body: mIns.rows[0].body }, 201);
});

app.post("/api/v1/support/tickets/:id/reopen", async (c) => {
  const auth = c.get("auth" as never) as AuthContext;
  const res = await pool.query(
    "UPDATE support_tickets SET status = 'OPEN', reopen_count = reopen_count + 1 WHERE id = $1 AND user_id = $2 RETURNING *",
    [Number(c.req.param("id")), auth.userId]
  );
  if (res.rows.length === 0) return c.json({ error: "Ticket not found." }, 404);
  return c.json({ id: String(res.rows[0].id), status: res.rows[0].status });
});

export default app;
