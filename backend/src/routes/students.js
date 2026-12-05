const express = require('express');
const { requireRole } = require('../auth');
const { bad, conflict, notFound } = require('../errors');
const {
  toUser, str, isEmail, requireFields, parseSemester, parseSession, newId, nowIso, toBool,
} = require('../model');
const { resolveDept, wantsAll, assertDept, isSuper, logActivity } = require('../scope');

const SELECT = `
  SELECT u.*, d.name AS department_name, d.code AS department_code
    FROM users u LEFT JOIN departments d ON d.id = u.department_id
   WHERE u.role = 'student'`;

/**
 * Student directory. Students may also register themselves from the app;
 * those rows appear here and an admin can complete their profile.
 *
 *   GET    /students?semester=&session=&q=&status=&departmentId=&all=1
 *   GET    /students/stats
 *   POST / PUT / DELETE (admin)
 */
module.exports = function studentRoutes(db, acc) {
  const r = express.Router();
  const byId = db.prepare("SELECT * FROM users WHERE id = ? AND role = 'student'");

  const find = (req) => {
    const u = byId.get(req.params.id);
    if (!u) throw notFound('Student not found.');
    if (!isSuper(req) && Number(u.department_id) !== Number(req.user.department_id)) {
      throw notFound('Student not found.');
    }
    return u;
  };

  const out = (id) => {
    const row = db.prepare(
      `SELECT u.*, d.name AS department_name, d.code AS department_code
         FROM users u LEFT JOIN departments d ON d.id = u.department_id
        WHERE u.id = ? AND u.role = 'student'`,
    ).get(id);
    if (!row) throw notFound('Student not found.');
    return toUser(row, {
      id: row.department_id, code: row.department_code ?? '', name: row.department_name ?? '', faculty: '',
    });
  };

  r.get('/', (req, res) => {
    const all = wantsAll(req);
    const dept = all ? null : resolveDept(req, req.query.departmentId);
    const where = [];
    const params = [];
    if (!all) {
      where.push('u.department_id = ?');
      params.push(dept);
    } else if (req.query.departmentId) {
      where.push('u.department_id = ?');
      params.push(Number(req.query.departmentId));
    }
    if (req.query.semester) {
      where.push('u.semester = ?');
      params.push(parseSemester(req.query.semester));
    }
    if (req.query.session) {
      const session = parseSession(req.query.session);
      if (!session) throw bad('Academic session must look like 2025-2026.');
      where.push('u.academic_session = ?');
      params.push(session);
    }
    if (req.query.status === 'active') where.push('u.is_active = 1');
    if (req.query.status === 'inactive') where.push('u.is_active = 0');
    if (req.query.q) {
      where.push('(LOWER(u.name) LIKE ? OR LOWER(u.email) LIKE ? OR LOWER(u.student_id) LIKE ?)');
      const q = `%${String(req.query.q).trim().toLowerCase()}%`;
      params.push(q, q, q);
    }
    const rows = db.prepare(
      `${SELECT} ${where.length ? `AND ${where.join(' AND ')}` : ''}
       ORDER BY u.name LIMIT 1000`,
    ).all(...params);
    res.json(rows.map((u) => toUser(u, {
      id: u.department_id, code: u.department_code ?? '', name: u.department_name ?? '', faculty: '',
    })));
  });

  r.get('/stats', (req, res) => {
    const all = wantsAll(req);
    const dept = all ? null : resolveDept(req, req.query.departmentId);
    const filter = all ? '' : 'AND u.department_id = ?';
    const params = all ? [] : [dept];
    const total = db.prepare(`SELECT COUNT(*) AS n FROM users u WHERE u.role = 'student' ${filter}`).get(...params).n;
    const active = db.prepare(`SELECT COUNT(*) AS n FROM users u WHERE u.role = 'student' AND u.is_active = 1 ${filter}`).get(...params).n;
    const bySemester = db.prepare(
      `SELECT u.semester, COUNT(*) AS n FROM users u
        WHERE u.role = 'student' ${filter} GROUP BY u.semester ORDER BY u.semester`,
    ).all(...params).map((x) => ({ semester: x.semester, count: Number(x.n) }));
    const bySession = db.prepare(
      `SELECT u.academic_session AS session, COUNT(*) AS n FROM users u
        WHERE u.role = 'student' ${filter} GROUP BY u.academic_session ORDER BY u.academic_session DESC`,
    ).all(...params).map((x) => ({ session: x.session || 'Not set', count: Number(x.n) }));
    res.json({ total: Number(total), active: Number(active), bySemester, bySession });
  });

  r.get('/:id', (req, res) => res.json(out(find(req).id)));

  r.post('/', requireRole('admin'), async (req, res) => {
    const dept = resolveDept(req, req.body.departmentId);
    requireFields(req.body, [['name', 'Student name'], ['email', 'Email'], ['password', 'Password']]);
    const email = str(req.body.email);
    if (!isEmail(email)) throw bad('Enter a valid email.');
    if (String(req.body.password).length < 6) throw bad('Password must be at least 6 characters.');
    if (db.prepare('SELECT 1 FROM users WHERE email = ?').get(email)) {
      throw conflict('This email is already registered.');
    }
    const year = new Date().getFullYear();
    const studentId = str(req.body.studentId) || `STU-${year}-${newId('').slice(-6).toUpperCase()}`;
    if (db.prepare('SELECT 1 FROM users WHERE student_id = ?').get(studentId)) {
      throw conflict('This student ID is already registered.');
    }
    const id = await acc.createAccount({
      departmentId: dept,
      name: str(req.body.name),
      email,
      password: String(req.body.password),
      role: 'student',
      isActive: req.body.isActive === undefined ? true : toBool(req.body.isActive),
      studentId,
      semester: req.body.semester == null || req.body.semester === '' ? null : parseSemester(req.body.semester),
      academicSession: parseSession(req.body.academicSession),
      phone: str(req.body.phone),
      address: str(req.body.address),
    });
    logActivity(db, req, {
      action: 'create', entity: 'student', entityId: id, details: str(req.body.name), departmentId: dept,
    });
    res.status(201).json(out(id));
  });

  r.put('/:id', requireRole('admin'), async (req, res) => {
    const u = find(req);
    assertDept(req, u.department_id, 'This student');
    const name = str(req.body.name) || u.name;
    const email = str(req.body.email) || u.email;
    if (!isEmail(email)) throw bad('Enter a valid email.');
    if (email.toLowerCase() !== u.email.toLowerCase()) {
      const owner = db.prepare('SELECT id FROM users WHERE email = ?').get(email);
      if (owner && owner.id !== u.id) throw conflict('This email is already registered.');
    }
    const studentId = req.body.studentId === undefined ? u.student_id : (str(req.body.studentId) || null);
    if (studentId && studentId !== u.student_id) {
      const owner = db.prepare('SELECT id FROM users WHERE student_id = ?').get(studentId);
      if (owner && owner.id !== u.id) throw conflict('This student ID is already registered.');
    }
    const isActive = req.body.isActive === undefined ? !!u.is_active : toBool(req.body.isActive);
    const password = req.body.password ? String(req.body.password) : '';
    if (password && password.length < 6) throw bad('Password must be at least 6 characters.');
    const login = await acc.updateLogin(u, {
      name: name !== u.name ? name : null,
      email: email !== u.email ? email : null,
      password: password || null,
      isActive,
    });
    db.prepare(
      `UPDATE users SET name = ?, email = ?, student_id = ?, semester = ?, academic_session = ?,
              phone = ?, address = ?, is_active = ?, firebase_uid = COALESCE(?, firebase_uid),
              tokens_valid_after = ?, password_hash = CASE WHEN ? THEN '' ELSE password_hash END
        WHERE id = ?`,
    ).run(
      name, email, studentId,
      req.body.semester === undefined ? (u.semester ?? null) : parseSemester(req.body.semester, { nullable: true }),
      req.body.academicSession === undefined ? (u.academic_session ?? '') : parseSession(req.body.academicSession),
      req.body.phone === undefined ? (u.phone ?? '') : str(req.body.phone),
      req.body.address === undefined ? (u.address ?? '') : str(req.body.address),
      isActive ? 1 : 0, login.firebaseUid, login.validAfter, password ? 1 : 0, u.id,
    );
    logActivity(db, req, {
      action: 'update', entity: 'student', entityId: u.id, details: name, departmentId: u.department_id,
    });
    res.json(out(u.id));
  });

  r.delete('/:id', requireRole('admin'), async (req, res) => {
    const u = find(req);
    assertDept(req, u.department_id, 'This student');
    if (u.id === req.user.id) throw bad('You cannot delete your own account.');
    db.prepare('DELETE FROM users WHERE id = ?').run(u.id);
    await acc.deleteLogins([u.firebase_uid]);
    logActivity(db, req, {
      action: 'delete', entity: 'student', entityId: u.id, details: u.name, departmentId: u.department_id,
    });
    res.status(204).end();
  });

  return r;
};
