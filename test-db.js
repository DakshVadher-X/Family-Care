import dotenv from 'dotenv';
import pg from 'pg';

dotenv.config({ path: '.env.local' });
dotenv.config(); // fallback to .env if present

const { Pool } = pg;

const connectionString = process.env.DATABASE_URL;

if (!connectionString) {
  console.error('ERROR: DATABASE_URL is not set in environment or .env.local');
  process.exit(1);
}

console.log('Connecting to Neon PostgreSQL using DATABASE_URL...');
const pool = new Pool({
  connectionString,
  ssl: {
    rejectUnauthorized: false,
  },
});

async function testConnection() {
  try {
    const client = await pool.connect();
    console.log('Connected successfully to Neon Postgres!');

    const res = await client.query(`
      SELECT 
        current_database() AS database, 
        current_user AS user, 
        version() AS version,
        now() AS server_time
    `);
    console.log('Database Query Result:');
    console.log(JSON.stringify(res.rows[0], null, 2));

    const tablesRes = await client.query(`
      SELECT table_name 
      FROM information_schema.tables 
      WHERE table_schema = 'public' 
      ORDER BY table_name
    `);
    console.log(`Found ${tablesRes.rows.length} existing tables in public schema:`, tablesRes.rows.map(r => r.table_name));

    // Test a read/write transaction to prove full end-to-end functionality
    await client.query('CREATE TABLE IF NOT EXISTS _neon_health_check (id serial primary key, checked_at timestamptz default now(), note text)');
    const insertRes = await client.query('INSERT INTO _neon_health_check (note) VALUES ($1) RETURNING *', ['Neon PostgreSQL integration verified']);
    console.log('Test record inserted:', insertRes.rows[0]);

    const countRes = await client.query('SELECT count(*) AS total_checks FROM _neon_health_check');
    console.log('Total verification checks:', countRes.rows[0].total_checks);

    client.release();
    await pool.end();
    console.log('Neon Postgres connection test completed successfully.');
  } catch (err) {
    console.error('Failed to connect to Neon Postgres:', err);
    process.exit(1);
  }
}

testConnection();
