const crypto = require('crypto');
const jwt = require('jsonwebtoken');
const { HttpError } = require('./errors');

/**
 * Supabase Auth without needing @supabase/supabase-js on the server:
 *   verifyIdToken(token)          -> verifies a Supabase Auth access token (JWT)
 *   signInWithPassword(email, pw) -> POST /auth/v1/token?grant_type=password
 *   refreshIdToken(refreshToken)  -> POST /auth/v1/token?grant_type=refresh_token
 *   createUser / findUidByEmail / updateUser / deleteUser -> Supabase Auth REST
 *
 * Two modes:
 *  - with SUPABASE_SERVICE_ROLE_KEY: full admin — create auto-confirmed users,
 *    update passwords/emails, ban/unban, and delete Supabase Auth users.
 *  - without it (basic mode, SUPABASE_ANON_KEY only): token verification,
 *    login/refresh, signup-based creation, and Postgres-level enable/disable work;
 *    admin password/email changes and deleting users from auth.users require
 *    SUPABASE_SERVICE_ROLE_KEY.
 */

const MESSAGES = {
  invalid_credentials: 'Wrong email or password.',
  email_not_confirmed: 'Email address is not confirmed in Supabase Auth.',
  email_provider_disabled:
    'Email/Password sign-in is disabled in Supabase Dashboard -> Authentication -> Providers -> Email.',
  signup_disabled:
    'Sign-ups are disabled in Supabase Dashboard -> Authentication -> Providers -> Email (or set SUPABASE_SERVICE_ROLE_KEY on the backend).',
  provider_disabled:
    'This login provider is disabled in Supabase Dashboard -> Authentication -> Providers.',
  weak_password: 'Password must be at least 6 characters.',
  over_request_rate_limit: 'Too many requests to Supabase Auth. Wait a moment and try again.',
  over_email_send_rate_limit: 'Too many verification emails sent. Please wait a minute and try again.',
  otp_expired: 'Verification code is invalid or expired.',
  user_banned: 'This login is disabled.',
};

function deriveSupabaseUrl(databaseUrl) {
  const s = String(databaseUrl ?? '');
  const pooler = s.match(/postgres\.([a-z0-9]{10,})[:@]/i);
  if (pooler) return `https://${pooler[1].toLowerCase()}.supabase.co`;
  const direct = s.match(/db\.([a-z0-9]{10,})\.supabase\.co/i);
  if (direct) return `https://${direct[1].toLowerCase()}.supabase.co`;
  return '';
}

function normalizeUrl(url) {
  const trimmed = String(url ?? '').trim().replace(/\/+$/, '');
  if (!trimmed) return '';
  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol && parsed.host) return parsed.origin;
  } catch {
    // Fall back to trimmed value if not a full URL.
  }
  return trimmed;
}

function isSupabaseEmailExists(status, code, msg) {
  const c = String(code || '').toLowerCase();
  const m = String(msg || '').toLowerCase();
  return (
    c === 'email_exists' ||
    c === 'user_already_exists' ||
    (status === 422 && (m.includes('already') || m.includes('exists')))
  );
}

function createSupabaseAuth(
  { url = '', anonKey = '', serviceRoleKey = '', jwtSecret = '' } = {},
  { fetchImpl = fetch } = {},
) {
  const baseUrl = normalizeUrl(url);
  if (!baseUrl) {
    throw new Error('SUPABASE_URL is missing (or could not be derived from DATABASE_URL).');
  }
  const canManage = Boolean(serviceRoleKey);
  const publicKey = anonKey || serviceRoleKey;
  const issuer = `${baseUrl}/auth/v1`;

  const needAdmin = (what) =>
    new HttpError(
      503,
      `${what} needs SUPABASE_SERVICE_ROLE_KEY configured on the backend. ` +
        'Add it in backend/.env from Supabase Dashboard -> Project Settings -> API.',
    );

  // Cached JWKS public keys (KeyObject keyed by kid, refreshed hourly or on unknown kid).
  let cachedKeys = null;
  let keysLoadedAt = 0;

  async function loadJwks(force = false) {
    if (!force && cachedKeys && Date.now() - keysLoadedAt < 3600_000) {
      return cachedKeys;
    }
    const headers = {};
    if (publicKey) headers.apikey = publicKey;
    const res = await fetchImpl(`${issuer}/.well-known/jwks.json`, { headers });
    if (!res.ok) {
      throw new Error(`Could not load Supabase JWKS (${res.status}).`);
    }
    const body = await res.json();
    const keys = new Map();
    for (const jwk of body.keys || []) {
      const keyObj = crypto.createPublicKey({ key: jwk, format: 'jwk' });
      keys.set(jwk.kid || '__default__', keyObj);
    }
    cachedKeys = keys;
    keysLoadedAt = Date.now();
    return keys;
  }

  async function verifyViaAuthEndpoint(token) {
    if (!publicKey) {
      throw new HttpError(
        503,
        'Set SUPABASE_JWT_SECRET or SUPABASE_ANON_KEY on the backend to verify HS256 tokens.',
      );
    }
    let res;
    try {
      res = await fetchImpl(`${issuer}/user`, {
        headers: {
          apikey: publicKey,
          Authorization: `Bearer ${token}`,
        },
      });
    } catch (e) {
      throw new HttpError(502, `Could not reach Supabase Auth: ${e.message}`);
    }
    if (res.status === 401 || res.status === 403) {
      throw new HttpError(401, 'Invalid or expired login.');
    }
    if (!res.ok) {
      throw new HttpError(502, `Supabase Auth check failed (${res.status}).`);
    }
    return res.json();
  }

  function claimsFromPayload(p) {
    const provider =
      p.app_metadata?.provider ??
      (Array.isArray(p.app_metadata?.providers) ? p.app_metadata.providers[0] : null);
    const meta = p.user_metadata || {};
    return {
      uid: String(p.sub || ''),
      email: p.email ? String(p.email).toLowerCase() : null,
      emailVerified: Boolean(
        p.email_verified === true ||
          meta.email_verified === true ||
          provider === 'google',
      ),
      name: String(meta.full_name || meta.name || '').trim(),
      provider,
      authTime: Number(p.iat ?? 0),
    };
  }

  async function verifyIdToken(token) {
    const decoded = jwt.decode(token, { complete: true });
    if (!decoded || typeof decoded === 'string' || !decoded.header || !decoded.payload) {
      throw new HttpError(401, 'Invalid or expired login.');
    }

    const { alg, kid } = decoded.header;
    let payload = decoded.payload;

    if (alg === 'HS256') {
      if (jwtSecret) {
        try {
          payload = jwt.verify(token, jwtSecret, {
            algorithms: ['HS256'],
            audience: 'authenticated',
            issuer,
          });
        } catch {
          throw new HttpError(401, 'Invalid or expired login.');
        }
      } else {
        // Fallback when legacy HS256 secret is unset on the backend.
        const user = await verifyViaAuthEndpoint(token);
        const provider =
          user.app_metadata?.provider ??
          (Array.isArray(user.app_metadata?.providers) ? user.app_metadata.providers[0] : null);
        return {
          uid: String(user.id || decoded.payload.sub || ''),
          email: user.email ? String(user.email).toLowerCase() : null,
          emailVerified: Boolean(
            user.email_confirmed_at ||
              user.confirmed_at ||
              user.user_metadata?.email_verified ||
              provider === 'google',
          ),
          name: String(user.user_metadata?.full_name || user.user_metadata?.name || '').trim(),
          provider,
          authTime: Number(decoded.payload.iat ?? 0),
        };
      }
    } else if (alg === 'ES256' || alg === 'RS256' || alg === 'EdDSA') {
      let keys;
      try {
        keys = await loadJwks(false);
        if (kid && !keys.has(kid)) {
          keys = await loadJwks(true);
        }
      } catch (e) {
        throw new HttpError(502, `Could not reach Supabase Auth: ${e.message}`);
      }
      const key = kid ? keys.get(kid) : (keys.size === 1 ? keys.values().next().value : null);
      if (!key) {
        throw new HttpError(401, 'Unknown Supabase Auth signing key.');
      }
      try {
        payload = jwt.verify(token, key, {
          algorithms: [alg],
          audience: 'authenticated',
          issuer,
        });
      } catch {
        throw new HttpError(401, 'Invalid or expired login.');
      }
    } else {
      throw new HttpError(401, 'Invalid or expired login.');
    }

    const claims = claimsFromPayload(payload);
    if (!claims.uid) throw new HttpError(401, 'Invalid or expired login.');
    return claims;
  }

  async function requestAuth(path, { method = 'POST', body, useAdmin = false } = {}) {
    const key = useAdmin ? serviceRoleKey : publicKey;
    if (!key) {
      throw useAdmin
        ? needAdmin('Managing Supabase Auth accounts')
        : new HttpError(
            503,
            'SUPABASE_ANON_KEY is missing on the backend. Add it to backend/.env.',
          );
    }
    const headers = {
      apikey: key,
      'Content-Type': 'application/json',
    };
    if (useAdmin && String(serviceRoleKey).split('.').length === 3) {
      headers.Authorization = `Bearer ${serviceRoleKey}`;
    }
    let res;
    try {
      res = await fetchImpl(`${issuer}${path}`, {
        method,
        headers,
        body: body !== undefined ? JSON.stringify(body) : undefined,
      });
    } catch (e) {
      throw new HttpError(502, `Could not reach Supabase Auth: ${e.message}`);
    }
    const text = await res.text();
    let data = {};
    if (text) {
      try {
        data = JSON.parse(text);
      } catch {
        data = { msg: text };
      }
    }
    if (!res.ok) {
      const code = String(data.error_code || data.error || '').trim();
      const rawMsg = String(data.msg || data.message || data.error_description || '').trim();
      const lower = rawMsg.toLowerCase();
      if (isSupabaseEmailExists(res.status, code, rawMsg)) {
        const err = new HttpError(409, 'Email is already registered in Supabase Auth.');
        err.authCode = 'EMAIL_EXISTS';
        throw err;
      }
      if (lower.includes('user not found') || code === 'user_not_found') {
        const err = new HttpError(404, 'User not found.');
        err.authCode = 'USER_NOT_FOUND';
        throw err;
      }
      if (lower.includes('invalid login credentials') || code === 'invalid_credentials') {
        const err = new HttpError(401, MESSAGES.invalid_credentials);
        err.authCode = 'INVALID_LOGIN_CREDENTIALS';
        throw err;
      }
      const message =
        MESSAGES[code] ||
        rawMsg ||
        `Supabase Auth error (${res.status}).`;
      const err = new HttpError(res.status >= 500 ? 502 : 400, message);
      err.authCode = code || String(res.status);
      throw err;
    }
    return data;
  }

  async function signInWithPassword(email, password) {
    const data = await requestAuth('/token?grant_type=password', {
      body: { email, password },
    });
    return {
      idToken: data.access_token,
      refreshToken: data.refresh_token,
      uid: data.user?.id ?? '',
      expiresIn: Number(data.expires_in || 3600),
    };
  }

  async function refreshIdToken(refreshToken) {
    const data = await requestAuth('/token?grant_type=refresh_token', {
      body: { refresh_token: refreshToken },
    });
    return {
      idToken: data.access_token,
      refreshToken: data.refresh_token,
      uid: data.user?.id ?? '',
      expiresIn: Number(data.expires_in || 3600),
    };
  }

  async function createUser({ email, password, displayName, disabled = false }) {
    if (canManage) {
      const data = await requestAuth('/admin/users', {
        useAdmin: true,
        body: {
          email,
          password,
          email_confirm: true,
          ...(displayName ? { user_metadata: { full_name: displayName, name: displayName } } : {}),
          ...(disabled ? { ban_duration: '876000h' } : {}),
        },
      });
      const id = data.id || data.user?.id;
      if (!id) throw new HttpError(502, 'Supabase Auth did not return a user id.');
      return String(id);
    }

    // Basic mode (anon key only): /signup creates a user when autoconfirm & signup are enabled.
    const data = await requestAuth('/signup', {
      body: {
        email,
        password,
        ...(displayName ? { data: { full_name: displayName, name: displayName } } : {}),
      },
    });
    const user = data.user || data;
    // Supabase returns obfuscated user with empty identities when email already exists & confirm is on.
    if (Array.isArray(user?.identities) && user.identities.length === 0) {
      const err = new HttpError(409, 'Email is already registered in Supabase Auth.');
      err.authCode = 'EMAIL_EXISTS';
      throw err;
    }
    const id = user?.id;
    if (!id) {
      throw new HttpError(
        502,
        'Supabase Auth signup succeeded without a user id. Configure SUPABASE_SERVICE_ROLE_KEY on the backend.',
      );
    }
    return String(id);
  }

  async function findUidByEmail(email, password) {
    const wanted = String(email || '').trim().toLowerCase();
    if (canManage) {
      const data = await requestAuth(
        `/admin/users?filter=${encodeURIComponent(wanted)}&page=1&per_page=50`,
        { method: 'GET', useAdmin: true },
      );
      const match = (data.users || []).find(
        (u) => String(u.email || '').toLowerCase() === wanted,
      );
      return match ? String(match.id) : null;
    }
    if (!password) return null;
    try {
      const session = await signInWithPassword(wanted, password);
      return session.uid || null;
    } catch {
      return null;
    }
  }

  async function updateUser(uid, { email, password, displayName, disabled, revoke }) {
    const hasEmail = Boolean(email);
    const hasPassword = Boolean(password);
    const hasName = displayName != null;
    const hasDisabled = disabled != null;
    if (!canManage) {
      if (hasEmail || hasPassword) throw needAdmin('Changing email or password');
      // In basic mode (no service role key), Postgres access toggles / name edits still succeed.
      return;
    }
    const body = {};
    if (hasEmail) {
      body.email = email;
      body.email_confirm = true;
    }
    if (hasPassword) body.password = password;
    if (hasName) {
      body.user_metadata = { full_name: displayName, name: displayName };
    }
    if (hasDisabled) {
      body.ban_duration = disabled ? '876000h' : 'none';
    }
    if (Object.keys(body).length === 0) return;
    await requestAuth(`/admin/users/${encodeURIComponent(uid)}`, {
      method: 'PUT',
      useAdmin: true,
      body,
    });
  }

  async function deleteUser(uid) {
    if (!canManage) return; // Postgres deletion blocks access; cleanup in auth.users needs admin key.
    try {
      await requestAuth(`/admin/users/${encodeURIComponent(uid)}`, {
        method: 'DELETE',
        useAdmin: true,
      });
    } catch (e) {
      if (e.authCode !== 'USER_NOT_FOUND') throw e;
    }
  }

  return {
    canManage,
    verifyIdToken,
    signInWithPassword,
    refreshIdToken,
    createUser,
    findUidByEmail,
    updateUser,
    deleteUser,
  };
}

module.exports = { createSupabaseAuth, deriveSupabaseUrl };
