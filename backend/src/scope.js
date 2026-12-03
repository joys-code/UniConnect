const { bad, HttpError } = require('./errors');
const { newId, nowIso } = require('./model');

/**
 * Department scoping rules for UniConnect.
 *
 * - A department admin (role "admin", is_super = 0) always works inside
 *   their own department, whatever the request says.
 * - The super admin (is_super = 1) can work inside the department sent as
 *   X-Department-Id, or the departmentId in the body / query.
 * - Everyone can read university-wide data through /explore.
 */

const isSuper = (req) => Boolean(req.user?.is_super);

/** The department the request is acting on. */
function resolveDept(req, requested) {
  const own = req.user?.department_id ?? null;
  if (!isSuper(req)) {
    if (requested != null && Number(requested) !== own) {
      throw new HttpError(403, 'You can only access your own department.');
    }
    if (own == null) throw bad('Open a department first.');
    return own;
  }
  const id = Number(requested ?? own);
  if (!id) throw bad('Choose a department first.');
  return id;
}

/** True when a super admin asks for a university-wide list. */
const wantsAll = (req) => isSuper(req) && ['1', 'true', 'all'].includes(String(req.query.all ?? ''));

/** Makes sure a row belongs to the department being worked in. */
function assertDept(req, deptId, label = 'This record') {
  if (!isSuper(req) && Number(deptId) !== Number(req.user.department_id)) {
    throw new HttpError(403, `${label} belongs to another department.`);
  }
}

function departmentName(db, id) {
  return db.prepare('SELECT name FROM departments WHERE id = ?').get(id)?.name ?? '';
}

function logActivity(db, req, { action, entity = '', entityId = '', details = '', departmentId } = {}) {
  try {
    db.prepare(
      `INSERT INTO activity_logs
         (id, actor_id, actor_name, department_id, action, entity, entity_id, details, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    ).run(
      newId('log'),
      req.user?.id ?? '',
      req.user?.name ?? '',
      departmentId ?? req.user?.department_id ?? null,
      action,
      entity,
      String(entityId ?? ''),
      typeof details === 'string' ? details : JSON.stringify(details ?? ''),
      nowIso(),
    );
  } catch (e) {
    // Logging must never make a successful admin action fail.
    console.error('Activity log:', e.message);
  }
}

/** A notification row for every active user of a department. */
function notifyDepartment(db, departmentId, { title, body = '', type = 'general', link = '', exceptUserId = null }) {
  if (!departmentId) return 0;
  const users = db
    .prepare('SELECT id FROM users WHERE department_id = ? AND is_active = 1 AND id != ?')
    .all(departmentId, exceptUserId ?? '');
  if (users.length === 0) return 0;
  const created = nowIso();
  db.prepare(
    `INSERT INTO notifications (id, user_id, department_id, title, body, type, link, is_read, created_at)
     VALUES ${users.map(() => '(?, ?, ?, ?, ?, ?, ?, 0, ?)').join(', ')}`,
  ).run(...users.flatMap((u) => [
    newId('ntf'), u.id, departmentId, title, body, type, link, created,
  ]));
  return users.length;
}

module.exports = {
  isSuper,
  resolveDept,
  wantsAll,
  assertDept,
  departmentName,
  logActivity,
  notifyDepartment,
};
