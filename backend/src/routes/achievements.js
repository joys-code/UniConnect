const express = require('express');
const { requireRole } = require('../auth');
const { bad, notFound } = require('../errors');
const {
  newId, nowIso, parseYear, parseUpload, toAchievement, str, ACHIEVEMENT_CATEGORIES,
} = require('../model');
const { resolveDept, wantsAll, assertDept, isSuper, logActivity } = require('../scope');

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
 * Department achievements / hall of fame.
 *   GET    /achievements?year=&category=&departmentId=&all=1
 *   GET    /achievements/:id
 *   GET    /achievements/:id/image | /certificate
 *   POST / PUT / DELETE (admin)
 */
module.exports = function achievementRoutes(db) {
  const r = express.Router();
  const byId = db.prepare('SELECT * FROM achievements WHERE id = ?');

  const visible = (req, a) =>
    a && (isSuper(req) || Number(a.department_id) === Number(req.user.department_id));

  const find = (req) => {
    const a = byId.get(req.params.id);
    if (!visible(req, a)) throw notFound('Achievement not found.');
    return a;
  };

  const out = (id) => toAchievement(db.prepare(
    `SELECT a.*, d.name AS department_name, d.code AS department_code
       FROM achievements a JOIN departments d ON d.id = a.department_id WHERE a.id = ?`,
  ).get(id));

  r.get('/', (req, res) => {
    const all = wantsAll(req);
    const dept = all ? null : resolveDept(req, req.query.departmentId);
    const where = [];
    const params = [];
    if (!all) {
      where.push('a.department_id = ?');
      params.push(dept);
    } else if (req.query.departmentId) {
      where.push('a.department_id = ?');
      params.push(Number(req.query.departmentId));
    }
    if (req.query.category) {
      if (!ACHIEVEMENT_CATEGORIES.includes(String(req.query.category))) throw bad('Unknown achievement category.');
      where.push('a.category = ?');
      params.push(String(req.query.category));
    }
    if (req.query.year) {
      where.push('a.year = ?');
      params.push(parseYear(req.query.year));
    }
    if (req.query.q) {
      where.push('(LOWER(a.title) LIKE ? OR LOWER(a.description) LIKE ?)');
      const q = `%${String(req.query.q).trim().toLowerCase()}%`;
      params.push(q, q);
    }
    const rows = db.prepare(
      `SELECT a.*, d.name AS department_name, d.code AS department_code
         FROM achievements a JOIN departments d ON d.id = a.department_id
        ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
        ORDER BY a.year DESC, a.created_at DESC LIMIT 300`,
    ).all(...params);
    res.json(rows.map(toAchievement));
  });

  r.get('/:id/image', (req, res) => {
    const a = find(req);
    sendFile(res, a.image_data, a.image_mime, a.image_name);
  });

  r.get('/:id/certificate', (req, res) => {
    const a = find(req);
    sendFile(res, a.certificate_data, a.certificate_mime, a.certificate_name);
  });

  r.get('/:id', (req, res) => res.json(out(find(req).id)));

  function readBody(req, existing) {
    const title = str(req.body.title);
    if (!title) throw bad('Achievement title is required.');
    const category = str(req.body.category) || 'student';
    if (!ACHIEVEMENT_CATEGORIES.includes(category)) throw bad('Unknown achievement category.');
    const year = req.body.year == null || req.body.year === ''
      ? (existing?.year ?? new Date().getFullYear())
      : parseYear(req.body.year);
    const image = req.body.imageData
      ? parseUpload(req.body, 'image')
      : { name: existing?.image_name ?? '', mime: existing?.image_mime ?? '', data: existing?.image_data ?? '' };
    const certificate = req.body.certificateData
      ? parseUpload(req.body, 'certificate')
      : {
          name: existing?.certificate_name ?? '',
          mime: existing?.certificate_mime ?? '',
          data: existing?.certificate_data ?? '',
        };
    return {
      title,
      description: str(req.body.description),
      year,
      category,
      image,
      certificate,
      videoUrl: str(req.body.videoUrl),
    };
  }

  r.post('/', requireRole('admin'), (req, res) => {
    const dept = resolveDept(req, req.body.departmentId);
    const a = readBody(req);
    const id = newId('ach');
    db.prepare(
      `INSERT INTO achievements
         (id, department_id, title, description, year, category, image_name, image_mime,
          image_data, certificate_name, certificate_mime, certificate_data, video_url, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    ).run(
      id, dept, a.title, a.description, a.year, a.category, a.image.name, a.image.mime,
      a.image.data, a.certificate.name, a.certificate.mime, a.certificate.data,
      a.videoUrl, nowIso(),
    );
    logActivity(db, req, {
      action: 'create', entity: 'achievement', entityId: id, details: a.title, departmentId: dept,
    });
    res.status(201).json(out(id));
  });

  r.put('/:id', requireRole('admin'), (req, res) => {
    const old = find(req);
    assertDept(req, old.department_id, 'This achievement');
    const a = readBody(req, old);
    db.prepare(
      `UPDATE achievements SET title = ?, description = ?, year = ?, category = ?,
              image_name = ?, image_mime = ?, image_data = ?,
              certificate_name = ?, certificate_mime = ?, certificate_data = ?, video_url = ?
        WHERE id = ?`,
    ).run(
      a.title, a.description, a.year, a.category, a.image.name, a.image.mime, a.image.data,
      a.certificate.name, a.certificate.mime, a.certificate.data, a.videoUrl, old.id,
    );
    logActivity(db, req, {
      action: 'update', entity: 'achievement', entityId: old.id, details: a.title,
      departmentId: old.department_id,
    });
    res.json(out(old.id));
  });

  r.delete('/:id', requireRole('admin'), (req, res) => {
    const a = find(req);
    assertDept(req, a.department_id, 'This achievement');
    db.prepare('DELETE FROM achievements WHERE id = ?').run(a.id);
    logActivity(db, req, {
      action: 'delete', entity: 'achievement', entityId: a.id, details: a.title,
      departmentId: a.department_id,
    });
    res.status(204).end();
  });

  return r;
};
