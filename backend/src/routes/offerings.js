const express = require('express');
const { requireRole } = require('../auth');
const { bad, conflict, notFound } = require('../errors');
const {
  newId, nowIso, normalizeCode, parseSession, parseSemester, toOffering, str, OFFERING_STATUSES,
} = require('../model');
const { resolveDept, wantsAll, assertDept, isSuper, logActivity } = require('../scope');

const SELECT = `
  SELECT o.*, c.title AS course_title, c.credit AS course_credit,
         t.name AS teacher_name, t.designation AS teacher_designation,
         d.name AS department_name, d.code AS department_code
    FROM course_offerings o
    JOIN courses c ON c.department_id = o.department_id AND c.code = o.course_code
    LEFT JOIN teachers t ON t.id = o.teacher_id
    JOIN departments d ON d.id = o.department_id`;

/**
 * Course offerings per academic session. A course offered in 2025-2026 and
 * again in 2026-2027 has two rows, so previous teachers and offerings stay
 * available forever.
 *
 *   GET    /offerings?session=&semester=&courseCode=&status=&q=&departmentId=&all=1
 *   GET    /offerings/history?courseCode=...
 *   GET    /offerings/current?courseCode=...
 *   POST / PUT / DELETE (admin)
 */
module.exports = function offeringRoutes(db) {
  const r = express.Router();
  const byId = db.prepare('SELECT * FROM course_offerings WHERE id = ?');

  const find = (req) => {
    const o = byId.get(req.params.id);
    if (!o) throw notFound('Course offering not found.');
    if (!isSuper(req) && Number(o.department_id) !== Number(req.user.department_id)) {
      throw notFound('Course offering not found.');
    }
    return o;
  };

  const out = (id) => toOffering(db.prepare(`${SELECT} WHERE o.id = ?`).get(id));

  function readBody(req, existing, dept) {
    const courseCode = normalizeCode(req.body.courseCode ?? existing?.course_code);
    if (!courseCode) throw bad('Course is required.');
    const course = db.prepare('SELECT * FROM courses WHERE department_id = ? AND code = ?').get(dept, courseCode);
    if (!course) throw bad(`Course ${courseCode} is not in this department's syllabus.`);
    const session = parseSession(req.body.session ?? existing?.session);
    if (!session) throw bad('Academic session must look like 2025-2026.');
    const semester = req.body.semester == null || req.body.semester === ''
      ? (existing?.semester ?? course.semester)
      : parseSemester(req.body.semester);
    const teacherId = req.body.teacherId === undefined
      ? (existing?.teacher_id ?? null)
      : (str(req.body.teacherId) || null);
    if (teacherId) {
      const t = db.prepare('SELECT id FROM teachers WHERE id = ? AND department_id = ?').get(teacherId, dept);
      if (!t) throw bad('The selected teacher is not in this department.');
    }
    const status = str(req.body.status) || existing?.status || 'active';
    if (!OFFERING_STATUSES.includes(status)) throw bad('Unknown offering status.');
    return { courseCode, session, semester, teacherId, status, note: str(req.body.note) };
  }

  function ensureUnique(dept, o, ignoreId) {
    const clash = db.prepare(
      'SELECT id FROM course_offerings WHERE department_id = ? AND course_code = ? AND session = ? AND id != ?',
    ).get(dept, o.courseCode, o.session, ignoreId ?? '');
    if (clash) throw conflict(`${o.courseCode} is already offered in ${o.session}. Edit that offering instead.`);
  }

  r.get('/', (req, res) => {
    const all = wantsAll(req);
    const dept = all ? null : resolveDept(req, req.query.departmentId);
    const where = [];
    const params = [];
    if (!all) {
      where.push('o.department_id = ?');
      params.push(dept);
    } else if (req.query.departmentId) {
      where.push('o.department_id = ?');
      params.push(Number(req.query.departmentId));
    }
    if (req.query.session) {
      const session = parseSession(req.query.session);
      if (!session) throw bad('Academic session must look like 2025-2026.');
      where.push('o.session = ?');
      params.push(session);
    }
    if (req.query.semester) {
      where.push('o.semester = ?');
      params.push(parseSemester(req.query.semester));
    }
    if (req.query.courseCode) {
      where.push('o.course_code = ?');
      params.push(normalizeCode(req.query.courseCode));
    }
    if (req.query.status) {
      where.push('o.status = ?');
      params.push(String(req.query.status));
    }
    if (req.query.q) {
      where.push('(LOWER(c.title) LIKE ? OR LOWER(o.course_code) LIKE ? OR LOWER(t.name) LIKE ?)');
      const q = `%${String(req.query.q).trim().toLowerCase()}%`;
      params.push(q, q, q);
    }
    const rows = db.prepare(
      `${SELECT} ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
       ORDER BY o.session DESC, o.semester, o.course_code LIMIT 800`,
    ).all(...params);
    res.json(rows.map(toOffering));
  });

  r.get('/history', (req, res) => {
    const dept = resolveDept(req, req.query.departmentId);
    const code = normalizeCode(req.query.courseCode);
    if (!code) throw bad('Course code is required.');
    const rows = db.prepare(
      `${SELECT} WHERE o.department_id = ? AND o.course_code = ? ORDER BY o.session DESC`,
    ).all(dept, code);
    res.json(rows.map(toOffering));
  });

  r.get('/current', (req, res) => {
    const dept = resolveDept(req, req.query.departmentId);
    const code = normalizeCode(req.query.courseCode);
    if (!code) throw bad('Course code is required.');
    const row = db.prepare(
      `${SELECT} WHERE o.department_id = ? AND o.course_code = ?
        ORDER BY (o.status = 'active') DESC, o.session DESC LIMIT 1`,
    ).get(dept, code);
    res.json(row ? toOffering(row) : null);
  });

  r.get('/:id', (req, res) => res.json(out(find(req).id)));

  r.post('/', requireRole('admin'), (req, res) => {
    const dept = resolveDept(req, req.body.departmentId);
    const o = readBody(req, null, dept);
    ensureUnique(dept, o);
    const id = newId('off');
    db.prepare(
      `INSERT INTO course_offerings
         (id, department_id, course_code, session, semester, teacher_id, status, note, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    ).run(id, dept, o.courseCode, o.session, o.semester, o.teacherId, o.status, o.note, nowIso());
    logActivity(db, req, {
      action: 'create', entity: 'offering', entityId: id,
      details: `${o.courseCode} (${o.session})`, departmentId: dept,
    });
    res.status(201).json(out(id));
  });

  r.put('/:id', requireRole('admin'), (req, res) => {
    const old = find(req);
    assertDept(req, old.department_id, 'This offering');
    const dept = isSuper(req) && req.body.departmentId
      ? Number(req.body.departmentId)
      : old.department_id;
    const o = readBody(req, old, dept);
    ensureUnique(dept, o, old.id);
    db.prepare(
      `UPDATE course_offerings SET department_id = ?, course_code = ?, session = ?, semester = ?,
              teacher_id = ?, status = ?, note = ? WHERE id = ?`,
    ).run(dept, o.courseCode, o.session, o.semester, o.teacherId, o.status, o.note, old.id);
    logActivity(db, req, {
      action: 'update', entity: 'offering', entityId: old.id,
      details: `${o.courseCode} (${o.session})`, departmentId: dept,
    });
    res.json(out(old.id));
  });

  r.delete('/:id', requireRole('admin'), (req, res) => {
    const o = find(req);
    assertDept(req, o.department_id, 'This offering');
    db.prepare('DELETE FROM course_offerings WHERE id = ?').run(o.id);
    logActivity(db, req, {
      action: 'delete', entity: 'offering', entityId: o.id,
      details: `${o.course_code} (${o.session})`, departmentId: o.department_id,
    });
    res.status(204).end();
  });

  return r;
};
