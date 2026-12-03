const express = require('express');
const { requireRole } = require('../auth');
const { bad, notFound } = require('../errors');
const {
  newId, nowIso, todayIso, parseDate, parseSemester, parseUpload, toBool, str,
  toNotice, NOTICE_CATEGORIES,
} = require('../model');
const { resolveDept, wantsAll, assertDept, isSuper, logActivity, notifyDepartment } = require('../scope');

const sendFile = (res, data, mime, name, { inline = true } = {}) => {
  if (!data) throw notFound('No file is attached.');
  res.setHeader('Content-Type', mime || 'application/octet-stream');
  res.setHeader(
    'Content-Disposition',
    `${inline ? 'inline' : 'attachment'}; filename="${String(name || 'file').replace(/["\r\n]/g, '')}"`,
  );
  res.send(Buffer.from(data, 'base64'));
};

/**
 * Notice boards. Every department has its own board; the super admin can
 * read / publish in any department (X-Department-Id or ?departmentId=).
 *
 *   GET    /notices?category=&semester=&q=&departmentId=&all=1
 *   GET    /notices/:id
 *   GET    /notices/:id/attachment
 *   POST   /notices            (admin)
 *   PUT    /notices/:id        (admin)
 *   DELETE /notices/:id        (admin)
 *   GET    /notices/bookmarks
 *   POST   /notices/:id/bookmark
 *   DELETE /notices/:id/bookmark
 */
module.exports = function noticeRoutes(db) {
  const r = express.Router();
  const byId = db.prepare('SELECT * FROM notices WHERE id = ?');

  const visible = (req, notice) => {
    if (!notice) return false;
    return isSuper(req) || Number(notice.department_id) === Number(req.user.department_id);
  };

  const find = (req) => {
    const n = byId.get(req.params.id);
    if (!visible(req, n)) throw notFound('Notice not found.');
    return n;
  };

  const withBookmark = (req, rows) => {
    const marks = new Set(
      db.prepare('SELECT notice_id FROM bookmarks WHERE user_id = ?').all(req.user.id).map((b) => b.notice_id),
    );
    return rows.map((n) => ({ ...toNotice(n), bookmarked: marks.has(n.id) }));
  };

  r.get('/', (req, res) => {
    const all = wantsAll(req);
    const dept = all ? null : resolveDept(req, req.query.departmentId);
    const where = [];
    const params = [];
    if (!all) {
      where.push('n.department_id = ?');
      params.push(dept);
    } else if (req.query.departmentId) {
      where.push('n.department_id = ?');
      params.push(Number(req.query.departmentId));
    }
    if (req.query.category) {
      if (!NOTICE_CATEGORIES.includes(String(req.query.category))) throw bad('Unknown notice category.');
      where.push('n.category = ?');
      params.push(String(req.query.category));
    }
    if (req.query.semester) {
      where.push('n.semester = ?');
      params.push(parseSemester(req.query.semester));
    }
    if (req.query.q) {
      where.push('(LOWER(n.title) LIKE ? OR LOWER(n.body) LIKE ?)');
      const q = `%${String(req.query.q).trim().toLowerCase()}%`;
      params.push(q, q);
    }
    const rows = db.prepare(
      `SELECT n.*, d.name AS department_name, d.code AS department_code
         FROM notices n JOIN departments d ON d.id = n.department_id
        ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
        ORDER BY n.is_pinned DESC, n.published_at DESC, n.created_at DESC
        LIMIT 300`,
    ).all(...params);
    res.json(withBookmark(req, rows));
  });

  r.get('/bookmarks', (req, res) => {
    const rows = db.prepare(
      `SELECT n.*, d.name AS department_name, d.code AS department_code
         FROM bookmarks b
         JOIN notices n ON n.id = b.notice_id
         JOIN departments d ON d.id = n.department_id
        WHERE b.user_id = ?
        ORDER BY b.created_at DESC`,
    ).all(req.user.id);
    res.json(rows.map((n) => ({ ...toNotice(n), bookmarked: true })));
  });

  r.get('/:id/attachment', (req, res) => {
    const n = find(req);
    sendFile(res, n.attachment_data, n.attachment_mime, n.attachment_name);
  });

  r.get('/:id', (req, res) => {
    const n = find(req);
    res.json(withBookmark(req, [n])[0]);
  });

  function readBody(req, existing) {
    const body = req.body;
    const title = str(body.title);
    if (!title) throw bad('Notice title is required.');
    const category = str(body.category) || 'general';
    if (!NOTICE_CATEGORIES.includes(category)) throw bad('Unknown notice category.');
    const publishedAt = body.publishedAt
      ? parseDate(body.publishedAt)
      : (existing?.published_at ?? todayIso());
    if (!publishedAt) throw bad('Publication date is not valid.');
    const attachment = body.attachmentData
      ? parseUpload(body, 'attachment')
      : {
          name: existing?.attachment_name ?? '',
          mime: existing?.attachment_mime ?? '',
          data: existing?.attachment_data ?? '',
        };
    return {
      title,
      body: str(body.body),
      category,
      semester: parseSemester(body.semester, { nullable: true }),
      publishedAt,
      attachment,
      isPinned: toBool(body.isPinned),
    };
  }

  r.post('/', requireRole('admin'), (req, res) => {
    const dept = resolveDept(req, req.body.departmentId);
    const n = readBody(req);
    const id = newId('ntc');
    db.prepare(
      `INSERT INTO notices
         (id, department_id, title, body, category, semester, published_at,
          attachment_name, attachment_mime, attachment_data, published_by,
          published_by_name, is_pinned, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    ).run(
      id, dept, n.title, n.body, n.category, n.semester, n.publishedAt,
      n.attachment.name, n.attachment.mime, n.attachment.data,
      req.user.id, req.user.name, n.isPinned ? 1 : 0, nowIso(),
    );
    notifyDepartment(db, dept, {
      title: `New notice: ${n.title}`,
      body: n.body.slice(0, 180),
      type: `notice_${n.category}`,
      link: `#/notices`,
      exceptUserId: req.user.id,
    });
    logActivity(db, req, {
      action: 'create', entity: 'notice', entityId: id,
      details: n.title, departmentId: dept,
    });
    res.status(201).json(toNotice(db.prepare(
      `SELECT n.*, d.name AS department_name, d.code AS department_code
         FROM notices n JOIN departments d ON d.id = n.department_id WHERE n.id = ?`,
    ).get(id)));
  });

  r.put('/:id', requireRole('admin'), (req, res) => {
    const old = find(req);
    assertDept(req, old.department_id, 'This notice');
    const n = readBody(req, old);
    db.prepare(
      `UPDATE notices SET title = ?, body = ?, category = ?, semester = ?, published_at = ?,
              attachment_name = ?, attachment_mime = ?, attachment_data = ?, is_pinned = ?
        WHERE id = ?`,
    ).run(
      n.title, n.body, n.category, n.semester, n.publishedAt,
      n.attachment.name, n.attachment.mime, n.attachment.data, n.isPinned ? 1 : 0, old.id,
    );
    logActivity(db, req, {
      action: 'update', entity: 'notice', entityId: old.id,
      details: n.title, departmentId: old.department_id,
    });
    res.json(toNotice(db.prepare(
      `SELECT n.*, d.name AS department_name, d.code AS department_code
         FROM notices n JOIN departments d ON d.id = n.department_id WHERE n.id = ?`,
    ).get(old.id)));
  });

  r.delete('/:id', requireRole('admin'), (req, res) => {
    const n = find(req);
    assertDept(req, n.department_id, 'This notice');
    db.prepare('DELETE FROM notices WHERE id = ?').run(n.id);
    logActivity(db, req, {
      action: 'delete', entity: 'notice', entityId: n.id,
      details: n.title, departmentId: n.department_id,
    });
    res.status(204).end();
  });

  r.post('/:id/bookmark', (req, res) => {
    const n = find(req);
    db.prepare(
      'INSERT INTO bookmarks (user_id, notice_id, created_at) VALUES (?, ?, ?) ON CONFLICT DO NOTHING',
    ).run(req.user.id, n.id, nowIso());
    res.json({ bookmarked: true });
  });

  r.delete('/:id/bookmark', (req, res) => {
    const n = find(req);
    db.prepare('DELETE FROM bookmarks WHERE user_id = ? AND notice_id = ?').run(req.user.id, n.id);
    res.json({ bookmarked: false });
  });

  return r;
};
