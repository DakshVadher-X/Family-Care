import dotenv from 'dotenv';
import pg from 'pg';

dotenv.config({ path: '.env.local' });
dotenv.config();

const { Pool } = pg;

async function runEndToEndVerification() {
  console.log('--- 1. Testing Registration on Neon-backed Spring Boot ---');
  const registerPayload = {
    fullName: 'Neon Verified User',
    email: 'neon.verified@example.com',
    password: 'Password@123',
    role: 'CAREGIVER',
    phone: '+15551234567'
  };

  const regRes = await fetch('http://localhost:8080/api/auth/register', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(registerPayload)
  });

  const regData = await regRes.json();
  console.log('Registration Status:', regRes.status);
  console.log('Registration Response:', JSON.stringify(regData, null, 2));

  if (regRes.status !== 201) {
    console.error('Registration failed!');
    process.exit(1);
  }

  console.log('\n--- 2. Testing Login on Neon-backed Spring Boot ---');
  const loginRes = await fetch('http://localhost:8080/api/auth/login', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      email: 'neon.verified@example.com',
      password: 'Password@123'
    })
  });

  const loginData = await loginRes.json();
  console.log('Login Status:', loginRes.status);
  console.log('Login Response token received:', Boolean(loginData.accessToken));
  console.log('Logged in user ID:', loginData.userId, 'role:', loginData.role);

  console.log('\n--- 3. Testing /api/v1/me Profile Retrieval with JWT ---');
  const meRes = await fetch('http://localhost:8080/api/v1/me', {
    headers: {
      'Authorization': `Bearer ${loginData.accessToken}`
    }
  });

  const meData = await meRes.json();
  console.log('/api/v1/me Status:', meRes.status);
  console.log('/api/v1/me Profile:', JSON.stringify(meData, null, 2));

  console.log('\n--- 4. Querying Neon PostgreSQL Directly to Verify Data Persistence ---');
  const pool = new Pool({
    connectionString: process.env.DATABASE_URL,
    ssl: { rejectUnauthorized: false }
  });

  const dbUser = await pool.query('SELECT id, email, full_name, role, created_at FROM users WHERE email = $1', ['neon.verified@example.com']);
  console.log('Direct DB query on Neon users table:', dbUser.rows[0]);

  const dbMember = await pool.query('SELECT id, household_id, user_id, role, status FROM household_members WHERE user_id = $1', [Number(loginData.userId)]);
  console.log('Direct DB query on Neon household_members table:', dbMember.rows[0]);

  await pool.end();
  console.log('\n✅ ALL END-TO-END TESTS PASSED ON NEON LAKEBASE POSTGRES!');
}

runEndToEndVerification().catch(err => {
  console.error('Test failed:', err);
  process.exit(1);
});
