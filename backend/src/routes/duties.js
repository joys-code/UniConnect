const express = require('express');
const { requireRole } = require('../auth');
const { bad, conflict, notFound } = require('../errors');
const { newId, nowIso, toDuty, str, DUTY_ROLES, DUTY_STATUSES } = require('../model');
const { resolveDept, wantsAll, assertDept, isSuper, logActivity } = require('../scope');

const SELECT = `
  SELECT ed.*, t.name AS teacher_name, t.designation AS teacher_designation,
         e.type AS exam_type, e.date AS exam_date, e.start_minutes, e.end_minutes,
         e.room, e.session, e.status AS exam_status, e.course_code,
         c.title AS course_title,
         EXISTS (
           SELECT 1 FROM course_offerings o
            WHERE o.department_id = e.department_id AND o.course_code = e.course_code
              AND o.teacher_id = ed.teacher_id
         ) OR EXISTS (
           SELECT 1 FROM schedules s
            WHERE s.department_id = e.department_id AND s.course_code = e.course_code
              AND s.teacher_id = ed.teacher_id
         ) AS is_course_teacher
    FROM exam_duties ed
    JOIN exams e ON e.id = ed.exam_id
    JOIN courses c ON c.department_id = e.department_id AND c.code = e.course_code
    JOIN teachers t ON t.id = ed.teacher_id`;

/**
 * Examination duty management. Course teachers (who teach the course) are
 * separate from examination duty teachers (invigilators / assistants).
 *
 *   GET    /duties?examId=&teacherId=&status=&departmentId=&all=1
 *   GET    /duties/exam/:examId
 *   GET    /duties/teacher/:teacherId   (teacher-wise duty history)
 *   POST / PUT / DELETE (admin)
 */
module.exports = function dutyRoutes(db) {
  const r = express.Router();
  const byId = db.prepare('SELECT * FROM exam_duties WHERE id = ?');

  const find = (req) => {
    const d = byId.get(req.params.id);
    if (!d) throw notFound('Duty not found.');
    if (!isSuper(req) && Number(d.department_id) !== Number(req.user.department_id)) {
      throw notFound('Duty not found.');
    }
    return d;
  };

  const out = (id) => {
    const row = db.prepare(`${SELECT} WHERE ed.id = ?`).get(id);
    return row ? { ...toDuty(row), isCourseTeacher: !!row.is_course_teacher } : null;
  };

  r.get('/', (req, res) => {
    const all = wantsAll(req);
    const dept = all ? null : resolveDept(req, req.query.departmentId);
    const where = [];
    const params = [];
    if (!all) {
      where.push('ed.department_id = ?');
      params.push(dept);
    } else if (req.query.departmentId) {
      where.push('ed.department_id = ?');
      params.push(Number(req.query.departmentId));
    }
    if (req.query.examId) {
      where.push('ed.exam_id = ?');
      params.push(String(req.query.examId));
    }
    if (req.query.teacherId) {
      where.push('ed.teacher_id = ?');
      params.push(String(req.query.teacherId));
    }
    if (req.query.status) {
      where.push('ed.status = ?');
      params.push(String(req.query.status));
    }
    const rows = db.prepare(
      `${SELECT} ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
       ORDER BY e.date DESC, e.start_minutes, t.name LIMIT 500`,
    ).all(...params);
    res.json(rows.map((row) => ({ ...toDuty(row), isCourseTeacher: !!row.is_course_teacher })));
  });

  r.get('/exam/:examId', (req, res) => {
    const rows = db.prepare(`${SELECT} WHERE ed.exam_id = ? ORDER BY ed.role, t.name`)
      .all(req.params.examId);
    if (rows.length && !isSuper(req) && Number(rows[0].department_id) !== Number(req.user.department_id)) {
      throw notFound('Exam not found.');
    }
    res.json(rows.map((row) => ({ ...toDuty(row), isCourseTeacher: !!row.is_course_teacher })));
  });

  r.get('/teacher/:teacherId', (req, res) => {
    const rows = db.prepare(
      `${SELECT} WHERE ed.teacher_id = ? ORDER BY e.date DESC, e.start_minutes`,
    ).all(req.params.teacherId);
    if (rows.length && !isSuper(req) && Number(rows[0].department_id) !== Number(req.user.department_id)) {
      throw notFound('Teacher not found.');
    }
    res.json({
      teacherId: req.params.teacherId,
      teacherName: rows[0]?.teacher_name ?? '',
      duties: rows.map((row) => ({ ...toDuty(row), isCourseTeacher: !!row.is_course_teacher })),
      total: rows.length,
      invigilated: rows.filter((d) => d.role === 'invigilator').length,
      assisted: rows.filter((d) => d.role === 'assistant').length,
    });
  });

  r.get('/:id', (req, res) => res.json(out(find(req).id)));

  function readBody(req, dept) {
    const examId = str(req.body.examId);
    if (!examId) throw bad('Choose an examination.');
    const exam = db.prepare('SELECT * FROM exams WHERE id = ? AND department_id = ?').get(examId, dept);
    if (!exam) throw bad('The selected examination is not in this department.');
    const teacherId = str(req.body.teacherId);
    if (!teacherId) throw bad('Choose a teacher.');
    const teacher = db.prepare('SELECT id FROM teachers WHERE id = ? AND department_id = ?').get(teacherId, dept);
    if (!teacher) throw bad('The selected teacher is not in this department.');
    const role = str(req.body.role) || 'invigilator';
    if (!DUTY_ROLES.includes(role)) throw bad('Duty role must be invigilator or assistant.');
    const status = str(req.body.status) || 'assigned';
    if (!DUTY_STATUSES.includes(status)) throw bad('Unknown duty status.');
    return { examId, teacherId, role, status, note: str(req.body.note) };
  }

  function ensureUnique(d, ignoreId) {
    const clash = db.prepare(
      'SELECT id FROM exam_duties WHERE exam_id = ? AND teacher_id = ? AND role = ? AND id != ?',
    ).get(d.examId, d.teacherId, d.role, ignoreId ?? '');
    if (clash) throw conflict('This teacher already has that duty for the examination.');
  }

  r.post('/', requireRole('admin'), (req, res) => {
    const dept = resolveDept(req, req.body.departmentId);
    const d = readBody(req, dept);
    ensureUnique(d);
    const id = newId('duty');
    db.prepare(
      `INSERT INTO exam_duties (id, department_id, exam_id, teacher_id, role, status, note, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
    ).run(id, dept, d.examId, d.teacherId, d.role, d.status, d.note, nowIso());
    const exam = db.prepare('SELECT course_code, type, date FROM exams WHERE id = ?').get(d.examId);
    const teacherUser = db.prepare('SELECT id FROM users WHERE teacher_id = ? AND is_active = 1').get(d.teacherId);
    if (teacherUser) {
      db.prepare(
        `INSERT INTO notifications (id, user_id, department_id, title, body, type, link, is_read, created_at)
         VALUES (?, ?, ?, ?, ?, 'exam_duty', '#/exams', 0, ?)`,
      ).run(
        newId('ntf'), teacherUser.id, dept,
        `Examination duty assigned: ${exam.course_code} ${exam.type}`,
        `${exam.date} · ${d.role}`, nowIso(),
      );
    }
    logActivity(db, req, {
      action: 'assign', entity: 'duty', entityId: id,
      details: `${exam.course_code} ${exam.type} · ${d.role}`, departmentId: dept,
    });
    res.status(201).json(out(id));
  });

  r.put('/:id', requireRole('admin'), (req, res) => {
    const old = find(req);
    assertDept(req, old.department_id, 'This duty');
    const dept = old.department_id;
    const d = readBody(req, dept);
    ensureUnique(d, old.id);
    db.prepare(
      'UPDATE exam_duties SET exam_id = ?, teacher_id = ?, role = ?, status = ?, note = ? WHERE id = ?',
    ).run(d.examId, d.teacherId, d.role, d.status, d.note, old.id);
    logActivity(db, req, {
      action: 'update', entity: 'duty', entityId: old.id, details: d.status, departmentId: dept,
    });
    res.json(out(old.id));
  });

  r.delete('/:id', requireRole('admin'), (req, res) => {
    const d = find(req);
    assertDept(req, d.department_id, 'This duty');
    db.prepare('DELETE FROM exam_duties WHERE id = ?').run(d.id);
    logActivity(db, req, {
      action: 'delete', entity: 'duty', entityId: d.id, departmentId: d.department_id,
    });
    res.status(204).end();
  });

  return r;
};
