const fs = require('node:fs');
const path = require('node:path');
const { openDb, seedDepartments } = require('./db');
const { createApp } = require('./app');
const { createSupabaseAuth, deriveSupabaseUrl } = require('./supabase_auth');

/**
 * Loads backend/.env (if present) into process.env. Values already set in
 * the real environment (e.g. Vercel → Settings → Environment Variables) win.
 */
function loadEnvFile() {
  const file = path.join(__dirname, '..', '.env');
  if (fs.existsSync(file) && typeof process.loadEnvFile === 'function') {
    process.loadEnvFile(file);
  }
}

/**
 * Supabase Auth configuration. SUPABASE_URL defaults to the Supabase project
 * derived from DATABASE_URL when omitted. With SUPABASE_SERVICE_ROLE_KEY the
 * backend has full admin privileges; without it, basic mode allows token
 * verification and signups using SUPABASE_ANON_KEY.
 */
function loadSupabaseAuth(databaseUrl) {
  const url = (process.env.SUPABASE_URL || deriveSupabaseUrl(databaseUrl)).trim();
  const anonKey = (
    process.env.SUPABASE_ANON_KEY ||
    process.env.SUPABASE_PUBLISHABLE_KEY ||
    process.env.SUPABASE_KEY ||
    ''
  ).trim();
  const serviceRoleKey = (
    process.env.SUPABASE_SERVICE_ROLE_KEY ||
    process.env.SUPABASE_SECRET_KEY ||
    ''
  ).trim();
  const jwtSecret = (process.env.SUPABASE_JWT_SECRET || '').trim();
  if (!serviceRoleKey) {
    console.warn(
      'SUPABASE_SERVICE_ROLE_KEY is not set: running in basic Supabase Auth mode (admins cannot change other users\' passwords or delete auth.users rows).',
    );
  }
  return createSupabaseAuth({ url, anonKey, serviceRoleKey, jwtSecret });
}

/**
 * Reads and checks DATABASE_URL (Supabase → Project Settings → Database →
 * Connection string → "Transaction pooler", port 6543). Throws a clear
 * message when it is missing or not a Postgres URL.
 */
function databaseConfig(env) {
  const url = (env.DATABASE_URL ?? '').trim();
  if (!url) {
    throw new Error('DATABASE_URL is not set. Copy the Supabase connection string (Project Settings → Database → Connection string → Transaction pooler) into backend/.env, and on Vercel into Settings → Environment Variables.');
  }
  if (!/^postgres(ql)?:\/\/[^/\s]+/i.test(url)) {
    throw new Error(`DATABASE_URL must start with postgresql:// (got "${url.slice(0, 20)}…").`);
  }
  if (/\[YOUR-PASSWORD\]/i.test(url)) {
    throw new Error('DATABASE_URL still contains [YOUR-PASSWORD] — put the database password in its place.');
  }
  const ca = (env.DATABASE_CA_CERT ?? '').trim().replace(/\\n/g, '\n') || null;
  return { url, ca };
}

/** Opens the database, seeds departments and returns the Express app. */
function buildApp() {
  loadEnvFile();
  const { url, ca } = databaseConfig(process.env);
  const serviceRoleKey = (
    process.env.SUPABASE_SERVICE_ROLE_KEY ||
    process.env.SUPABASE_SECRET_KEY ||
    ''
  ).trim();
  const config = {
    auth: loadSupabaseAuth(url),
    apiKey: process.env.API_KEY || null,
    storage: 'supabase',
    authMode: serviceRoleKey ? 'full' : 'basic',
  };
  const db = openDb(url, { ca });
  seedDepartments(db);
  return createApp(db, config);
}

module.exports = { buildApp, loadEnvFile, databaseConfig };
