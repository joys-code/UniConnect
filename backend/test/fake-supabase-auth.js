const crypto = require('node:crypto');
const { HttpError } = require('../src/errors');

/**
 * In-memory stand-in for src/supabase_auth.js. signIn() plays the client's
 * part (Supabase GoTrueClient.signInWithPassword) and returns an access token.
 */
function fakeSupabaseAuth() {
  const users = new Map(); // uid → { email, password, disabled, validSince, google, name }
  const tokens = new Map(); // token → { uid, authTime, provider }
  let clock = 0; // seconds; strictly monotonic so authTime ordering is clear

  const fail = (code, status = 400) => Object.assign(new HttpError(status, code), { authCode: code });
  const byEmail = (email) =>
    [...users.entries()].find(([, u]) => u.email.toLowerCase() === String(email).toLowerCase());
  const now = () => (clock = Math.max(clock + 1, Math.floor(Date.now() / 1000)));

  return {
    users,
    canManage: true,

    async verifyIdToken(token) {
      const t = tokens.get(token);
      const u = t && users.get(t.uid);
      if (!t || !u || u.disabled || t.authTime < u.validSince) {
        throw new HttpError(401, 'Session expired. Please log in again.');
      }
      return {
        uid: t.uid,
        email: u.email,
        emailVerified: !!u.google,
        name: u.name ?? null,
        provider: t.provider ?? 'email',
        authTime: t.authTime,
      };
    },

    async createUser({ email, password, disabled = false }) {
      if (byEmail(email)) throw fail('EMAIL_EXISTS');
      if (String(password).length < 6) throw fail('WEAK_PASSWORD');
      const uid = `sb_${crypto.randomUUID()}`;
      users.set(uid, { email, password, disabled, validSince: 0 });
      return uid;
    },

    async findUidByEmail(email) {
      return byEmail(email)?.[0] ?? null;
    },

    async updateUser(uid, { email, password, disabled, revoke }) {
      const u = users.get(uid);
      if (!u) throw fail('USER_NOT_FOUND');
      if (email != null) u.email = email;
      if (password != null) u.password = password;
      if (disabled != null) u.disabled = disabled;
      if (revoke) u.validSince = now();
    },

    async deleteUser(uid) {
      users.delete(uid);
    },

    /**
     * The app's "Continue with Google". Like Supabase Auth (one account per
     * email when email-linking is enabled), an existing login with the same email is reused.
     */
    signInWithGoogle(email, name) {
      let found = byEmail(email);
      if (!found) {
        const uid = `sb_${crypto.randomUUID()}`;
        users.set(uid, { email, password: null, disabled: false, validSince: 0 });
        found = [uid, users.get(uid)];
      }
      const [uid, u] = found;
      u.google = true;
      u.name = name;
      if (u.disabled) return { error: 'user_banned' };
      const token = `fake-${crypto.randomUUID()}`;
      tokens.set(token, { uid, authTime: now(), provider: 'google' });
      return { token };
    },

    /** The app's sign-in. Returns { token } or { error: 'invalid_credentials' | ... }. */
    signIn(email, password) {
      const found = byEmail(email);
      if (!found) return { error: 'invalid_credentials' };
      const [uid, u] = found;
      if (u.password !== password) return { error: 'invalid_credentials' };
      if (u.disabled) return { error: 'user_banned' };
      const token = `fake-${crypto.randomUUID()}`;
      tokens.set(token, { uid, authTime: now(), provider: 'email' });
      return { token };
    },
  };
}

module.exports = { fakeSupabaseAuth };
