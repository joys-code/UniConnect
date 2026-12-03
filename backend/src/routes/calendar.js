const express = require('express');
const { requireRole } = require('../auth');
const { bad, notFound } = require('../errors');
const { newId, nowIso, parseDate, toCalendarEvent, str, CALENDAR_TYPES } = require('../model');
const { isSuper, wantsAll, logActivity, notifyDepartment } = require('../scope');

/**
 * Academic calendar: university-wide events (department_id IS NULL) and
 * department events. A department sees its own events plus the university
 * calendar; the super admin can publish for the whole university.
 *
 *   GET    /calendar?from=&to=&departmentId=&all=1
 *   POST   /calendar        (admin)
 *   PUT    /calendar/:id    (admin)
 *   DELETE /calendar/:id    (admin)
 */
module.exports = function calendarRoutes(db) {
  const r = express.Router();
  const byId = db.prepare('SELECT * FROM calendar_events WHERE id = ?');

  const targetDept = (req, requested, { allowGlobal = false } = {}) => {
    if (!isSuper(req)) return req.user.department_id;
    if (requested == null || requested === '' || Number(requested) === 0) {
      if (allowGlobal) return null;
      throw bad('Choose a department, or publish a university-wide event.');
    }
    return Number(requested);
  };

  const find = (req) => {
    const e = byId.get(req.params.id);
    if (!e) throw notFound('Calendar event not found.');
    if (!isSuper(req) && e.department_id != null
      && Number(e.department_id) !== Number(req.user.department_id)) {
      throw notFound('Calendar event not found.');
    }
    return e;
  };

  const out = (id) => toCalendarEvent(db.prepare(
    `SELECT e.*, d.name AS department_name
       FROM calendar_events e LEFT JOIN departments d ON d.id = e.department_id
      WHERE e.id = ?`,
  ).get(id));

  r.get('/', (req, res) => {
    const all = wantsAll(req);
    const where = [];
    const params = [];
    if (!all) {
      const dept = isSuper(req) && req.query.departmentId
        ? Number(req.query.departmentId)
        : req.user.department_id;
      if (isSuper(req) && !req.query.departmentId) {
        where.push('1 = 1');
      } else {
        where.push('(e.department_id IS NULL OR e.department_id = ?)');
        params.push(dept);
      }
    }
    if (req.query.from) {
      const from = parseDate(req.query.from);
      if (!from) throw bad('The "from" date is not valid.');
      where.push('(e.end_date = \'\' OR e.end_date >= ?)');
      params.push(from);
    }
    if (req.query.to) {
      const to = parseDate(req.query.to);
      if (!to) throw bad('The "to" date is not valid.');
      where.push('e.start_date <= ?');
      params.push(to);
    }
    if (req.query.type) {
      if (!CALENDAR_TYPES.includes(String(req.query.type))) throw bad('Unknown calendar event type.');
      where.push('e.type = ?');
      params.push(String(req.query.type));
    }
    const rows = db.prepare(
      `SELECT e.*, d.name AS department_name
         FROM calendar_events e LEFT JOIN departments d ON d.id = e.department_id
        ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
        ORDER BY e.start_date, e.title LIMIT 500`,
    ).all(...params);
    res.json(rows.map(toCalendarEvent));
  });

  r.get('/:id', (req, res) => res.json(out(find(req).id)));

  function readBody(req, existing) {
    const title = str(req.body.title);
    if (!title) throw bad('Event title is required.');
    const type = str(req.body.type) || 'academic_event';
    if (!CALENDAR_TYPES.includes(type)) throw bad('Unknown calendar event type.');
    const startDate = parseDate(req.body.startDate ?? existing?.start_date);
    if (!startDate) throw bad('Start date is not valid.');
    const endDate = req.body.endDate ? parseDate(req.body.endDate) : (existing?.end_date ?? '');
    if (req.body.endDate && !endDate) throw bad('End date is not valid.');
    if (endDate && endDate < startDate) throw bad('End date cannot be before the start date.');
    return { title, type, startDate, endDate, description: str(req.body.description) };
  }

  r.post('/', requireRole('admin'), (req, res) => {
    const dept = targetDept(req, req.body.departmentId, { allowGlobal: true });
    const e = readBody(req);
    const id = newId('cal');
    db.prepare(
      `INSERT INTO calendar_events
         (id, department_id, title, type, start_date, end_date, description, created_by, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    ).run(id, dept, e.title, e.type, e.startDate, e.endDate, e.description, req.user.id, nowIso());
    if (dept) {
      notifyDepartment(db, dept, {
        title: `Calendar update: ${e.title}`,
        body: `${e.startDate}${e.endDate ? ` – ${e.endDate}` : ''}`,
        type: 'calendar',
        link: '#/calendar',
        exceptUserId: req.user.id,
      });
    }
    logActivity(db, req, {
      action: 'create', entity: 'calendar', entityId: id, details: e.title, departmentId: dept,
    });
    res.status(201).json(out(id));
  });

  r.put('/:id', requireRole('admin'), (req, res) => {
    const old = find(req);
    if (!isSuper(req) && old.department_id == null) {
      throw bad('Only the university administrator can change the university calendar.');
    }
    const e = readBody(req, old);
    const dept = req.body.departmentId === undefined
      ? old.department_id
      : targetDept(req, req.body.departmentId, { allowGlobal: true });
    db.prepare(
      `UPDATE calendar_events SET department_id = ?, title = ?, type = ?, start_date = ?,
              end_date = ?, description = ? WHERE id = ?`,
    ).run(dept, e.title, e.type, e.startDate, e.endDate, e.description, old.id);
    logActivity(db, req, {
      action: 'update', entity: 'calendar', entityId: old.id, details: e.title, departmentId: dept,
    });
    res.json(out(old.id));
  });

  r.delete('/:id', requireRole('admin'), (req, res) => {
    const e = find(req);
    if (!isSuper(req) && e.department_id == null) {
      throw bad('Only the university administrator can change the university calendar.');
    }
    db.prepare('DELETE FROM calendar_events WHERE id = ?').run(e.id);
    logActivity(db, req, {
      action: 'delete', entity: 'calendar', entityId: e.id, details: e.title,
      departmentId: e.department_id,
    });
    res.status(204).end();
  });

  return r;
};
