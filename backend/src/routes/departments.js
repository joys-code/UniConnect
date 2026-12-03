const express = require('express');
const { requireSuper } = require('../auth');
const { tx } = require('../db');
const { bad, conflict, notFound } = require('../errors');
const { toUser, toDepartment, str, isEmail, requireFields, parseCsv } = require('../model');

/**
 * Main admin only: the university's departments.
 *
 *   GET    /departments              list + counts
 *   POST   /departments              { code, name, faculty }
 *   POST   /departments/upload       { csv } or { rows } — many at once (code,name,faculty)
 *   PUT    /departments/:id          { code, name, faculty }
 *   DELETE /departments/:id          only when it has no accounts
 *   GET    /departments/:id/admins
 *   POST   /departments/:id/admins   { email } of a registered account, or
 *                                     { name, email, password } for a new login
 *   DELETE /departments/:id/admins/:userId   no longer admin (becomes student)
 */
module.exports = function departmentRoutes(db, acc) {
  const r = express.Router();
  r.use(requireSuper);

  const byId = db.prepare('SELECT * FROM departments WHERE id = ?');
  const byCode = db.prepare('SELECT * FROM departments WHERE code = ?');

  const find = (id) => {
    const d = byId.get(Number(id));
    if (!d) throw notFound('Department not found.');
    return d;
  };

  const withCounts = (d) => {
    const n = (sql) => Number(db.prepare(sql).get(d.id).n);
    const labAdmin = db
      .prepare(
        "SELECT id, name, email FROM users WHERE department_id = ? AND role = 'admin' AND is_super = 0 ORDER BY created_at DESC LIMIT 1",
      )
      .get(d.id);
    return {
      ...toDepartment(d),
      admins: n("SELECT COUNT(*) AS n FROM users WHERE department_id = ? AND role = 'admin'"),
      teachers: n('SELECT COUNT(*) AS n FROM teachers WHERE department_id = ?'),
      students: n("SELECT COUNT(*) AS n FROM users WHERE department_id = ? AND role = 'student'"),
      courses: n('SELECT COUNT(*) AS n FROM courses WHERE department_id = ?'),
      classes: n('SELECT COUNT(*) AS n FROM schedules WHERE department_id = ?'),
      notices: n('SELECT COUNT(*) AS n FROM notices WHERE department_id = ?'),
      achievements: n('SELECT COUNT(*) AS n FROM achievements WHERE department_id = ?'),
      offerings: n('SELECT COUNT(*) AS n FROM course_offerings WHERE department_id = ?'),
      hasAdmin: n("SELECT COUNT(*) AS n FROM users WHERE department_id = ? AND role = 'admin'") > 0,
      labAdminId: labAdmin?.id ?? null,
      labAdminName: labAdmin?.name ?? '',
      labAdminEmail: labAdmin?.email ?? '',
    };
  };

  function parseDept(body) {
    const d = {
      code: str(body.code).toUpperCase().replace(/\s+/g, ''),
      name: str(body.name),
      faculty: str(body.faculty),
      overview: str(body.overview),
      headName: str(body.headName),
      headEmail: str(body.headEmail),
      headPhone: str(body.headPhone),
      headMessage: str(body.headMessage),
      established: str(body.established),
    };
    if (!d.code) throw bad('Department code is required (e.g. CSE).');
    if (!/^[A-Z0-9&-]{2,10}$/.test(d.code)) throw bad('Code must be 2–10 letters or numbers, e.g. CSE.');
    if (!d.name) throw bad('Department name is required.');
    if (d.headEmail && !isEmail(d.headEmail)) throw bad('Enter a valid department head email.');
    return d;
  }

  r.get('/', (_req, res) => {
    res.json(db.prepare('SELECT * FROM departments ORDER BY faculty, name').all().map(withCounts));
  });

  r.post('/', (req, res) => {
    const d = parseDept(req.body);
    if (byCode.get(d.code)) throw conflict(`Code ${d.code} is already used.`);
    const { id } = db
      .prepare(
        `INSERT INTO departments
           (code, name, faculty, overview, head_name, head_email, head_phone, head_message, established)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id`,
      )
      .get(
        d.code, d.name, d.faculty, d.overview, d.headName, d.headEmail,
        d.headPhone, d.headMessage, d.established,
      );
    res.status(201).json(withCounts(byId.get(id)));
  });

  // Many departments from a file. Existing codes are updated.
  r.post('/upload', (req, res) => {
    const rows = Array.isArray(req.body.rows) ? req.body.rows : parseCsv(req.body.csv ?? '');
    if (rows.length === 0) throw bad('The file has no rows.');
    const errors = [];
    const parsed = [];
    const seen = new Set();
    rows.forEach((row, i) => {
      try {
        const d = parseDept(row);
        if (seen.has(d.code)) throw bad(`code ${d.code} is used twice.`);
        seen.add(d.code);
        parsed.push(d);
      } catch (e) {
        errors.push(`Row ${i + 2}: ${e.message}`);
      }
    });
    if (errors.length) throw bad(`Nothing was saved. Fix these rows:\n${errors.slice(0, 10).join('\n')}`, errors);
    let added = 0;
    let updated = 0;
    tx(db, () => {
      for (const d of parsed) {
        if (byCode.get(d.code)) {
          db.prepare('UPDATE departments SET name = ?, faculty = ? WHERE code = ?').run(d.name, d.faculty, d.code);
          updated++;
        } else {
          db.prepare('INSERT INTO departments (code, name, faculty) VALUES (?, ?, ?)').run(d.code, d.name, d.faculty);
          added++;
        }
      }
    });
    res.json({ added, updated });
  });

  r.put('/:id', (req, res) => {
    const existing = find(req.params.id);
    const d = parseDept(req.body);
    const clash = byCode.get(d.code);
    if (clash && clash.id !== existing.id) throw conflict(`Code ${d.code} is already used.`);
    db.prepare(
      `UPDATE departments SET code = ?, name = ?, faculty = ?, overview = ?, head_name = ?,
              head_email = ?, head_phone = ?, head_message = ?, established = ? WHERE id = ?`,
    ).run(
      d.code, d.name, d.faculty, d.overview, d.headName, d.headEmail,
      d.headPhone, d.headMessage, d.established, existing.id,
    );
    res.json(withCounts(byId.get(existing.id)));
  });

  r.delete('/:id', (req, res) => {
    const d = find(req.params.id);
    const users = db.prepare('SELECT COUNT(*) AS n FROM users WHERE department_id = ?').get(d.id).n;
    if (users > 0) {
      throw bad(`${d.name} still has ${users} account(s). Remove them first.`);
    }
    tx(db, () => {
      for (const t of [
        'exam_duties', 'notices', 'achievements', 'calendar_events', 'notifications',
        'course_offerings', 'exams', 'schedules', 'teachers', 'courses',
      ]) {
        db.prepare(`DELETE FROM ${t} WHERE department_id = ?`).run(d.id);
      }
      db.prepare('DELETE FROM departments WHERE id = ?').run(d.id);
    });
    res.status(204).end();
  });

  r.get('/:id/admins', (req, res) => {
    const d = find(req.params.id);
    const rows = db
      .prepare(
        "SELECT * FROM users WHERE department_id = ? AND role = 'admin' AND is_super = 0 ORDER BY created_at DESC LIMIT 1",
      )
      .all(d.id);
    res.json(rows.map((u) => toUser(u)));
  });

  // Assigns or replaces the department's single lab admin:
  //  - an email that already has an account (e.g. registered user) -> becomes this department's sole lab admin
  //  - a new email -> creates a new lab admin account for this department
  // Any previous lab admin of this department is demoted to student (one lab admin per department).
  r.post('/:id/admins', async (req, res) => {
    const d = find(req.params.id);
    const email = str(req.body.email);
    if (!isEmail(email)) throw bad('Enter a valid email.');
    const existing = db.prepare('SELECT * FROM users WHERE email = ?').get(email);
    const validAfter = Math.floor(Date.now() / 1000);
    const demoteOthers = (keepUserId = '') => {
      db.prepare(
        `UPDATE users SET role = 'student', tokens_valid_after = ?
          WHERE department_id = ? AND role = 'admin' AND is_super = 0 AND id != ?`,
      ).run(validAfter, d.id, keepUserId);
    };

    if (existing) {
      if (existing.is_super) throw bad('The main admin already manages every department.');
      if (existing.role === 'teacher') {
        throw bad('This is a teacher login. Use another email for the lab admin.');
      }
      if (existing.role === 'admin' && existing.department_id === d.id) {
        throw conflict(`${existing.name} is already the lab admin of ${d.code}.`);
      }
      tx(db, () => {
        demoteOthers(existing.id);
        db.prepare(
          `UPDATE users SET role = 'admin', department_id = ?, teacher_id = NULL, is_active = 1,
                  tokens_valid_after = ? WHERE id = ?`,
        ).run(d.id, validAfter, existing.id);
      });
      return res.json(toUser(db.prepare('SELECT * FROM users WHERE id = ?').get(existing.id)));
    }
    requireFields(req.body, [['name', 'Name'], ['password', 'Password']]);
    if (String(req.body.password).length < 6) throw bad('Password must be at least 6 characters.');
    const id = await acc.createAccount(
      {
        departmentId: d.id,
        name: str(req.body.name),
        email,
        password: String(req.body.password),
        role: 'admin',
      },
      () => demoteOthers(''),
    );
    res.status(201).json(toUser(db.prepare('SELECT * FROM users WHERE id = ?').get(id)));
  });

  // No longer admin: the account stays (as a student of the department)
  // and must log in again.
  r.delete('/:id/admins/:userId', (req, res) => {
    const d = find(req.params.id);
    const u = db.prepare('SELECT * FROM users WHERE id = ? AND department_id = ?').get(req.params.userId, d.id);
    if (!u || u.role !== 'admin') throw notFound('Admin not found.');
    if (u.is_super) throw bad('The main admin cannot be removed here.');
    db.prepare("UPDATE users SET role = 'student', tokens_valid_after = ? WHERE id = ?")
      .run(Math.floor(Date.now() / 1000), u.id);
    res.status(204).end();
  });

  return r;
};
