const express = require('express');
const { requireRole } = require('../auth');
const { isSuper, wantsAll } = require('../scope');

/**
 * Admin activity history. Department admins see their own department;
 * the super admin sees everything.
 *
 *   GET /activity?entity=&action=&q=&limit=&all=1
 */
module.exports = function activityRoutes(db) {
  const r = express.Router();
  r.use(requireRole('admin'));

  r.get('/', (req, res) => {
    const all = isSuper(req) && (wantsAll(req) || !req.query.departmentId);
    const where = [];
    const params = [];
    if (!all) {
      where.push('a.department_id = ?');
      params.push(req.query.departmentId && isSuper(req)
        ? Number(req.query.departmentId)
        : req.user.department_id);
    }
    if (req.query.entity) {
      where.push('a.entity = ?');
      params.push(String(req.query.entity));
    }
    if (req.query.action) {
      where.push('a.action = ?');
      params.push(String(req.query.action));
    }
    if (req.query.q) {
      where.push('(LOWER(a.actor_name) LIKE ? OR LOWER(a.details) LIKE ? OR LOWER(a.entity) LIKE ?)');
      const q = `%${String(req.query.q).trim().toLowerCase()}%`;
      params.push(q, q, q);
    }
    const limit = Math.min(Math.max(Number(req.query.limit) || 200, 1), 500);
    const rows = db.prepare(
      `SELECT a.*, d.name AS department_name, d.code AS department_code
         FROM activity_logs a LEFT JOIN departments d ON d.id = a.department_id
        ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
        ORDER BY a.created_at DESC LIMIT ${limit}`,
    ).all(...params);
    res.json(rows.map((a) => ({
      id: a.id,
      actorId: a.actor_id,
      actorName: a.actor_name,
      departmentId: a.department_id,
      departmentName: a.department_name ?? '',
      departmentCode: a.department_code ?? '',
      action: a.action,
      entity: a.entity,
      entityId: a.entity_id,
      details: a.details,
      createdAt: a.created_at,
    })));
  });

  return r;
};
