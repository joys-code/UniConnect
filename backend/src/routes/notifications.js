const express = require('express');
const { notFound } = require('../errors');
const { toNotification } = require('../model');

/**
 * The logged-in user's notification inbox. Rows are created when a notice,
 * examination, duty or calendar event is published for their department.
 *
 *   GET    /notifications?unread=1&limit=
 *   GET    /notifications/unread-count
 *   POST   /notifications/read-all
 *   POST   /notifications/:id/read
 *   DELETE /notifications/:id
 */
module.exports = function notificationRoutes(db) {
  const r = express.Router();

  r.get('/', (req, res) => {
    const where = ['user_id = ?'];
    const params = [req.user.id];
    if (['1', 'true'].includes(String(req.query.unread ?? ''))) where.push('is_read = 0');
    const limit = Math.min(Math.max(Number(req.query.limit) || 100, 1), 300);
    const rows = db.prepare(
      `SELECT * FROM notifications WHERE ${where.join(' AND ')}
        ORDER BY created_at DESC LIMIT ${limit}`,
    ).all(...params);
    res.json(rows.map(toNotification));
  });

  r.get('/unread-count', (req, res) => {
    const n = db.prepare(
      'SELECT COUNT(*) AS n FROM notifications WHERE user_id = ? AND is_read = 0',
    ).get(req.user.id).n;
    res.json({ unread: Number(n) });
  });

  r.post('/read-all', (req, res) => {
    db.prepare('UPDATE notifications SET is_read = 1 WHERE user_id = ?').run(req.user.id);
    res.json({ ok: true });
  });

  r.post('/:id/read', (req, res) => {
    const info = db.prepare(
      'UPDATE notifications SET is_read = 1 WHERE id = ? AND user_id = ?',
    ).run(req.params.id, req.user.id);
    if (info.changes === 0) throw notFound('Notification not found.');
    res.json({ ok: true });
  });

  r.delete('/:id', (req, res) => {
    const info = db.prepare('DELETE FROM notifications WHERE id = ? AND user_id = ?')
      .run(req.params.id, req.user.id);
    if (info.changes === 0) throw notFound('Notification not found.');
    res.status(204).end();
  });

  return r;
};
