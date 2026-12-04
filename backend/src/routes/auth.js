const express = require('express');
const { checkPassword, authenticate, verifyLogin, linkByEmail, accounts, ROLES, NO_ACCOUNT } = require('../auth');
const { tx } = require('../db');
const { newId, dhakaYear, nowIso } = require('../model');
const { bad, conflict, HttpError } = require('../errors');
const {
  toUser, toDepartment, str, isEmail, requireFields, parseSemester, parseSession,
} = require('../model');
const { logActivity } = require('../scope');

/**
 * Logging in happens in the app with Supabase Authentication; the app then
 * sends the Supabase access token as "Authorization: Bearer <token>".
 *
 * Public:  GET /status, GET /departments,
 *          POST /setup (main admin, once), POST /register (student),
 *          POST /migrate (moves a legacy password_hash account to Supabase Auth)
 * Logged in: POST /session (checks role + department after login), GET /me,
 *            POST /google (student sign-up with a Google login)
 */
module.exports = function authRoutes(db, config) {
  const r = express.Router();
  const acc = accounts(db, config.auth);
  const getDept = db.prepare('SELECT * FROM departments WHERE id = ?');
  const byEmail = db.prepare('SELECT * FROM users WHERE email = ?');
  const byId = db.prepare('SELECT * FROM users WHERE id = ?');

  const userOut = (user) => ({ user: toUser(user, getDept.get(user.department_id)) });

  function validateAccount(body) {
    requireFields(body, [['name', 'Name'], ['email', 'Email'], ['password', 'Password']]);
    if (!isEmail(str(body.email))) throw bad('Enter a valid email.');
    if (String(body.password).length < 6) throw bad('Password must be at least 6 characters.');
  }

  function findDepartment(body) {
    const dept = body.departmentId
      ? getDept.get(Number(body.departmentId))
      : db.prepare('SELECT * FROM departments WHERE code = ?').get(str(body.departmentCode));
    if (!dept) throw bad('Choose a valid department.');
    return dept;
  }

  const hasDepartment = (body) => !!(body.departmentId || str(body.departmentCode));

  const anyAdmin = () => !!db.prepare("SELECT 1 FROM users WHERE role = 'admin'").get();

  // Departments for the login screen (+ whether the app needs first-time setup).
  r.get('/status', (_req, res) => {
    const depts = db
      .prepare(
        `SELECT d.*, (SELECT COUNT(*) FROM users u
                       WHERE u.department_id = d.id AND u.role = 'admin') AS admins
           FROM departments d ORDER BY d.faculty, d.name`,
      )
      .all();
    res.json({
      needsSetup: !anyAdmin(),
      departments: depts.map((d) => ({ ...toDepartment(d), hasAdmin: d.admins > 0 })),
    });
  });

  r.get('/departments', (_req, res) => {
    res.json(db.prepare('SELECT * FROM departments ORDER BY faculty, name').all().map(toDepartment));
  });

  /**
   * Web admin panel login. The browser posts email + password here; the
   * server talks to Supabase Auth and returns the access token used for API calls.
   * The user still has to be an admin (checked by GET /auth/me).
   */
  r.post('/login', async (req, res) => {
    const email = str(req.body.email);
    const password = String(req.body.password ?? '');
    if (!isEmail(email)) throw bad('Enter a valid email.');
    if (!password) throw bad('Enter your password.');
    const session = await config.auth.signInWithPassword(email, password);
    res.json({
      idToken: session.idToken,
      refreshToken: session.refreshToken,
      expiresIn: Number(session.expiresIn ?? 3600),
      email: session.email ?? email,
      localId: session.uid ?? session.localId ?? null,
    });
  });

  r.post('/refresh', async (req, res) => {
    const refreshToken = str(req.body.refreshToken);
    if (!refreshToken) throw bad('No refresh token.');
    const session = await config.auth.refreshIdToken(refreshToken);
    res.json({
      idToken: session.idToken,
      refreshToken: session.refreshToken,
      expiresIn: Number(session.expiresIn ?? 3600),
    });
  });

  // First-time setup: the university's main admin (only while no admin exists).
  // Department admins are added later by the main admin. The app signs in
  // with Supabase Auth afterwards.
  r.post('/setup', async (req, res) => {
    validateAccount(req.body);
    if (anyAdmin()) throw conflict('EduTrack is already set up. Please log in.');
    const dept = findDepartment(req.body);
    const email = str(req.body.email);
    if (byEmail.get(email)) throw conflict('This email is already registered.');
    // The Supabase Auth call above takes a while, so a second setup request can
    // pass the first check meanwhile. Check again inside the transaction
    // that saves the account (createAccount then removes the new login).
    const id = await acc.createAccount(
      {
        departmentId: dept.id,
        name: str(req.body.name),
        email,
        password: String(req.body.password),
        role: 'admin',
        isSuper: true,
      },
      () => {
        if (anyAdmin()) throw conflict('EduTrack is already set up. Please log in.');
      },
    );
    res.status(201).json(userOut(byId.get(id)));
  });

  // Students create their own account; Admin can turn it off later.
  // The department is optional: without one the student can still log in
  // and search every department (GET /explore).
  r.post('/register', async (req, res) => {
    validateAccount(req.body);
    const dept = hasDepartment(req.body) ? findDepartment(req.body) : null;
    const email = str(req.body.email);
    if (byEmail.get(email)) throw conflict('This email is already registered.');
    const year = new Date().getFullYear();
    const generatedId = `STU-${year}-${newId('').slice(-6).toUpperCase()}`;
    const studentId = str(req.body.studentId) || generatedId;
    if (db.prepare('SELECT 1 FROM users WHERE student_id = ?').get(studentId)) {
      throw conflict('This student ID is already registered.');
    }
    const semester = req.body.semester == null || req.body.semester === ''
      ? null
      : parseSemester(req.body.semester);
    const id = await acc.createAccount({
      departmentId: dept?.id ?? null,
      name: str(req.body.name),
      email,
      password: String(req.body.password),
      role: 'student',
      studentId,
      semester,
      academicSession: parseSession(req.body.academicSession),
      phone: str(req.body.phone),
    });
    res.status(201).json(userOut(byId.get(id)));
  });

  // Legacy accounts without Supabase Auth yet: when Supabase Auth says
  // "invalid credentials", the app sends email + password here once. If they
  // match the old password, a Supabase Auth login with the same password is created.
  r.post('/migrate', async (req, res) => {
    const user = byEmail.get(str(req.body.email));
    const password = String(req.body.password ?? '');
    if (!user || user.auth_uid || !checkPassword(password, user.password_hash)) {
      throw new HttpError(401, 'Wrong email or password.');
    }
    const login = await acc.createLogin({
      email: user.email,
      password,
      name: user.name,
      isActive: !!user.is_active,
    });
    db.prepare("UPDATE users SET auth_uid = ?, password_hash = '' WHERE id = ?").run(login.uid, user.id);
    res.json({ ok: true });
  });

  // Called right after a Supabase Auth login: is this the right role and
  // department? (The main admin may log in from any department.)
  r.post('/session', authenticate(db, config.auth), (req, res) => {
    const user = req.user;
    const role = str(req.body.role);
    if (role && ROLES.includes(role) && user.role !== role) {
      const label = role[0].toUpperCase() + role.slice(1);
      throw new HttpError(403, `This is not a ${label} account.`);
    }
    const deptId = Number(req.body.departmentId);
    if (deptId && !user.is_super && user.department_id !== deptId) {
      const home = getDept.get(user.department_id);
      throw new HttpError(403, `This account belongs to ${home ? home.name : 'another department'}. Choose that department and try again.`);
    }
    res.json(userOut(user));
  });

  // Finishes account setup after a verified client Supabase Auth flow
  // ("Continue with Google" or Email OTP sign-up verification).
  // Body: { role: 'student' | 'admin', departmentId, name }.
  // If this Supabase user has no EduTrack account yet:
  //  - student → a student account in the optional chosen department;
  //  - admin   → only while EduTrack has no admin at all (first-time setup):
  //              the university's main admin.
  // Teachers and later admins are never created here.
  const completeVerifiedSignup = (req, res) => {
    const claims = req.claims;
    const linked = db.prepare('SELECT * FROM users WHERE auth_uid = ?').get(claims.uid)
      ?? linkByEmail(db, claims);
    if (linked) return res.json(userOut(linked));
    const role = str(req.body.role) || 'student';
    if (role !== 'student' && role !== 'admin') throw new HttpError(401, NO_ACCOUNT);
    if (role === 'admin' && anyAdmin()) throw new HttpError(401, NO_ACCOUNT);
    if (!claims.email) throw bad('This account has no email address.');
    if (byEmail.get(claims.email)) {
      throw conflict('This email is already registered. Log in with your email and password.');
    }
    // A student may sign up without a department; the main admin needs one.
    const dept = role === 'student' && !hasDepartment(req.body) ? null : findDepartment(req.body);
    const id = newId('usr');
    const name = str(req.body.name) || str(claims.name) || claims.email.split('@')[0];
    const studentId = role === 'student'
      ? `STU-${dhakaYear()}-${newId('').slice(-6).toUpperCase()}`
      : null;
    tx(db, () => {
      // Checked again inside the transaction: two first-time setups at once.
      if (role === 'admin' && anyAdmin()) throw new HttpError(401, NO_ACCOUNT);
      db.prepare(
        `INSERT INTO users (id, department_id, name, email, password_hash, role, is_active, is_super, auth_uid, student_id, created_at)
         VALUES (?, ?, ?, ?, '', ?, 1, ?, ?, ?, ?)`,
      ).run(
        id,
        dept?.id ?? null,
        name,
        claims.email,
        role,
        role === 'admin' ? 1 : 0,
        claims.uid,
        studentId,
        nowIso(),
      );
    });
    res.status(201).json(userOut(byId.get(id)));
  };

  r.post('/google', verifyLogin(config.auth), completeVerifiedSignup);
  r.post('/complete-signup', verifyLogin(config.auth), completeVerifiedSignup);

  r.get('/me', authenticate(db, config.auth), (req, res) => {
    res.json(toUser(req.user, getDept.get(req.user.department_id)));
  });

  /** A user's own profile (name, contact, photo, notification preferences). */
  r.patch('/me', authenticate(db, config.auth), async (req, res) => {
    const u = req.user;
    const name = str(req.body.name) || u.name;
    const phone = req.body.phone == null ? (u.phone ?? '') : str(req.body.phone);
    const address = req.body.address == null ? (u.address ?? '') : str(req.body.address);
    const rawPhoto = req.body.photo !== undefined ? req.body.photo : req.body.photoUrl;
    const photo = rawPhoto == null ? (u.photo ?? '') : str(rawPhoto);
    const preferences = req.body.preferences && typeof req.body.preferences === 'object'
      ? JSON.stringify(req.body.preferences)
      : (u.preferences ?? '{}');
    const semester = req.body.semester == null || req.body.semester === ''
      ? (u.semester ?? null)
      : parseSemester(req.body.semester);
    const session = req.body.academicSession == null
      ? (u.academic_session ?? '')
      : parseSession(req.body.academicSession);
    if (name !== u.name) await acc.updateLogin(u, { name });
    db.prepare(
      `UPDATE users SET name = ?, phone = ?, address = ?, photo = ?, preferences = ?,
              semester = ?, academic_session = ? WHERE id = ?`,
    ).run(name, phone, address, photo, preferences, semester, session, u.id);
    if (u.teacher_id) {
      db.prepare('UPDATE teachers SET name = ?, phone = ?, photo = ? WHERE id = ?')
        .run(name, phone, photo, u.teacher_id);
    }
    logActivity(db, req, { action: 'update', entity: 'profile', entityId: u.id });
    res.json(toUser(byId.get(u.id), getDept.get(u.department_id)));
  });

  return r;
};
