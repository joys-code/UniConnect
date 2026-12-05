const express = require('express');
const { requireRole } = require('../auth');
const { tx } = require('../db');
const { bad, conflict, notFound } = require('../errors');
const { toUser, str, isEmail, requireFields } = require('../model');

/** Admin: list accounts (department-scoped for lab_admin; all with ?all=1 for central_admin). */
module.exports = function userRoutes(db, acc) {
  const r = express.Router();
  r.use(requireRole('admin'));

  const getDept = db.prepare('SELECT * FROM departments WHERE id = ?');

  const find = (req) => {
    const u = req.user.is_super
      ? db.prepare('SELECT * FROM users WHERE id = ?').get(req.params.id)
      : db
          .prepare('SELECT * FROM users WHERE id = ? AND department_id = ?')
          .get(req.params.id, req.user.department_id);
    if (!u) throw notFound('Account not found.');
    if (u.is_super && !req.user.is_super) throw bad('Only the main admin can change the main admin account.');
    return u;
  };

  const activeAdmins = (deptId) =>
    db
      .prepare("SELECT COUNT(*) AS n FROM users WHERE department_id = ? AND role = 'admin' AND is_active = 1")
      .get(deptId).n;

  const ensureNotLastAdmin = (u) => {
    if (u.role === 'admin' && u.is_active && activeAdmins(u.department_id) <= 1) {
      throw bad('At least one active admin is required.');
    }
  };

  r.get('/', (req, res) => {
    const wantsAll =
      Boolean(req.user.is_super) &&
      (req.user.department_id == null || ['1', 'true', 'all'].includes(String(req.query.all ?? '')));
    if (wantsAll) {
      const depts = new Map(db.prepare('SELECT * FROM departments').all().map((d) => [d.id, d]));
      const rows = db.prepare('SELECT * FROM users ORDER BY is_super DESC, role, name').all();
      return res.json(rows.map((u) => toUser(u, u.department_id ? depts.get(u.department_id) : null)));
    }
    const rows = db
      .prepare('SELECT * FROM users WHERE department_id = ? ORDER BY role, name')
      .all(req.user.department_id);
    const dept = req.user.department_id ? getDept.get(req.user.department_id) : null;
    res.json(rows.map((u) => toUser(u, dept)));
  });

  // Create another admin (teachers come from /teachers, students self-register).
  r.post('/', async (req, res) => {
    requireFields(req.body, [['name', 'Name'], ['email', 'Email'], ['password', 'Password']]);
    if (!isEmail(str(req.body.email))) throw bad('Enter a valid email.');
    if (String(req.body.password).length < 6) throw bad('Password must be at least 6 characters.');
    if (db.prepare('SELECT 1 FROM users WHERE email = ?').get(str(req.body.email))) {
      throw conflict('This email is already registered.');
    }
    const id = await acc.createAccount({
      departmentId: req.user.department_id,
      name: str(req.body.name),
      email: str(req.body.email),
      password: String(req.body.password),
      role: 'admin',
    });
    res.status(201).json(toUser(db.prepare('SELECT * FROM users WHERE id = ?').get(id)));
  });

  // { isActive?: bool, password?: string, role?: 'user'|'lab_admin'|'student'|'admin', departmentId?: number|null }
  r.patch('/:id', async (req, res) => {
    const u = find(req);
    const hasRoleChange = req.body.role !== undefined;
    const hasDeptChange = Object.prototype.hasOwnProperty.call(req.body, 'departmentId');

    if ((hasRoleChange || hasDeptChange) && !req.user.is_super) {
      throw bad('Only the central admin can change user roles or departments.');
    }
    if ((hasRoleChange || hasDeptChange) && u.is_super) {
      throw bad('Central admin role and scope cannot be modified here.');
    }
    if ((hasRoleChange || hasDeptChange) && (u.role === 'teacher' || u.teacher_id)) {
      throw bad('Teacher accounts are managed within their department Teachers directory.');
    }

    let nextRole = u.role;
    if (hasRoleChange) {
      const rawRole = str(req.body.role).toLowerCase();
      if (rawRole === 'lab_admin' || rawRole === 'admin') {
        nextRole = 'admin';
      } else if (rawRole === 'user' || rawRole === 'student') {
        nextRole = 'student';
      } else {
        throw bad('Role must be user or lab_admin.');
      }
    }

    let nextDeptId = u.department_id;
    if (hasDeptChange) {
      if (req.body.departmentId == null || req.body.departmentId === '') {
        nextDeptId = null;
      } else {
        const parsedDept = Number(req.body.departmentId);
        if (!Number.isInteger(parsedDept) || !getDept.get(parsedDept)) {
          throw bad('Choose a valid department.');
        }
        nextDeptId = parsedDept;
      }
    }

    if (nextRole === 'admin' && !u.is_super && nextDeptId == null) {
      throw bad('Choose a department for a lab admin.');
    }

    const change = {};
    if (typeof req.body.isActive === 'boolean' && req.body.isActive !== !!u.is_active) {
      if (u.id === req.user.id) throw bad('You cannot turn off your own access.');
      if (!req.body.isActive && !req.user.is_super) ensureNotLastAdmin(u);
      change.isActive = req.body.isActive;
    }
    if (req.body.password != null) {
      if (String(req.body.password).length < 6) throw bad('Password must be at least 6 characters.');
      change.password = String(req.body.password);
    }

    const roleOrDeptChanged = nextRole !== u.role || nextDeptId !== u.department_id;
    const nowSec = Math.floor(Date.now() / 1000);
    if (Object.keys(change).length || roleOrDeptChanged) {
      const login = Object.keys(change).length
        ? await acc.updateLogin(u, change)
        : { firebaseUid: null, validAfter: nowSec };
      const validAfter = roleOrDeptChanged ? Math.max(login.validAfter, nowSec) : login.validAfter;

      tx(db, () => {
        if (nextRole === 'admin' && nextDeptId != null) {
          // Enforce strictly one lab admin per department.
          db.prepare(
            `UPDATE users SET role = 'student', tokens_valid_after = ?
              WHERE department_id = ? AND role = 'admin' AND is_super = 0 AND id != ?`,
          ).run(nowSec, nextDeptId, u.id);
        }
        db.prepare(
          `UPDATE users SET is_active = ?, role = ?, department_id = ?,
                  firebase_uid = COALESCE(?, firebase_uid),
                  tokens_valid_after = ?, password_hash = CASE WHEN ? THEN '' ELSE password_hash END
            WHERE id = ?`,
        ).run(
          (change.isActive ?? !!u.is_active) ? 1 : 0,
          nextRole,
          nextDeptId,
          login.firebaseUid,
          validAfter,
          change.password ? 1 : 0,
          u.id,
        );
      });
    }
    const updated = db.prepare('SELECT * FROM users WHERE id = ?').get(u.id);
    const dept = updated.department_id ? getDept.get(updated.department_id) : null;
    res.json(toUser(updated, dept));
  });

  r.delete('/:id', async (req, res) => {
    const u = find(req);
    if (u.id === req.user.id) throw bad('You cannot delete your own account.');
    if (u.role === 'teacher') throw bad('Delete the teacher from the Teachers list instead.');
    ensureNotLastAdmin(u);
    db.prepare('DELETE FROM users WHERE id = ?').run(u.id);
    await acc.deleteLogins([u.firebase_uid]);
    res.status(204).end();
  });

  return r;
};
