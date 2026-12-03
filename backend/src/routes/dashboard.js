const express = require('express');
const { toExam, toNotice, toCalendarEvent, toDepartment, todayIso } = require('../model');
const { isSuper } = require('../scope');

const EXAM_SELECT = `
  SELECT e.*, c.title AS course_title, d.name AS department_name, d.code AS department_code,
         (SELECT COUNT(*) FROM exam_duties ed WHERE ed.exam_id = e.id) AS duty_count
    FROM exams e
    JOIN courses c ON c.department_id = e.department_id AND c.code = e.course_code
    JOIN departments d ON d.id = e.department_id`;

const examOut = (e) => ({
  ...toExam(e),
  courseTitle: e.course_title,
  departmentName: e.department_name,
  departmentCode: e.department_code,
  dutyCount: Number(e.duty_count ?? 0),
});

/**
 * Role-aware dashboard data: university totals for the super admin, and
 * department totals + upcoming exams/notices/calendar for everyone else.
 *
 *   GET /dashboard
 */
module.exports = function dashboardRoutes(db) {
  const r = express.Router();

  const count = (sql, ...params) => Number(db.prepare(sql).get(...params)?.n ?? 0);

  r.get('/', (req, res) => {
    const today = todayIso();
    const dept = req.user.department_id;
    const superAdmin = isSuper(req);
    const scope = superAdmin ? '' : 'WHERE department_id = ?';
    const p = superAdmin ? [] : [dept];

    const totals = {
      departments: count('SELECT COUNT(*) AS n FROM departments'),
      students: count(`SELECT COUNT(*) AS n FROM users ${superAdmin ? "WHERE role = 'student'" : "WHERE role = 'student' AND department_id = ?"}`, ...p),
      teachers: count(`SELECT COUNT(*) AS n FROM teachers ${scope}`, ...p),
      courses: count(`SELECT COUNT(*) AS n FROM courses ${scope}`, ...p),
      notices: count(`SELECT COUNT(*) AS n FROM notices ${scope}`, ...p),
      offerings: count(`SELECT COUNT(*) AS n FROM course_offerings ${scope}`, ...p),
      exams: count(`SELECT COUNT(*) AS n FROM exams ${scope}`, ...p),
      achievements: count(`SELECT COUNT(*) AS n FROM achievements ${scope}`, ...p),
      pendingDuties: count(
        `SELECT COUNT(*) AS n FROM exam_duties ${superAdmin ? "WHERE status IN ('assigned','confirmed')" : "WHERE status IN ('assigned','confirmed') AND department_id = ?"}`,
        ...p,
      ),
    };

    const examWhere = superAdmin
      ? 'WHERE e.date >= ?'
      : 'WHERE e.date >= ? AND e.department_id = ?';
    const upcomingExams = db.prepare(
      `${EXAM_SELECT} ${examWhere} ORDER BY e.date, e.start_minutes LIMIT 12`,
    ).all(today, ...p).map(examOut);

    const noticeWhere = superAdmin ? '' : 'WHERE n.department_id = ?';
    const latestNotices = db.prepare(
      `SELECT n.*, d.name AS department_name, d.code AS department_code
         FROM notices n JOIN departments d ON d.id = n.department_id
         ${noticeWhere}
        ORDER BY n.is_pinned DESC, n.published_at DESC LIMIT 8`,
    ).all(...p).map(toNotice);

    const calWhere = superAdmin
      ? "WHERE e.start_date >= ?"
      : "WHERE e.start_date >= ? AND (e.department_id IS NULL OR e.department_id = ?)";
    const calendar = db.prepare(
      `SELECT e.*, d.name AS department_name
         FROM calendar_events e LEFT JOIN departments d ON d.id = e.department_id
         ${calWhere} ORDER BY e.start_date LIMIT 10`,
    ).all(today, ...p).map(toCalendarEvent);

    const unread = count(
      'SELECT COUNT(*) AS n FROM notifications WHERE user_id = ? AND is_read = 0',
      req.user.id,
    );

    const body = {
      role: req.user.role,
      isSuper: superAdmin,
      today,
      totals,
      upcomingExams,
      latestNotices,
      calendar,
      unreadNotifications: unread,
    };

    if (superAdmin) {
      body.departments = db.prepare(
        `SELECT d.*,
                (SELECT COUNT(*) FROM users u WHERE u.department_id = d.id AND u.role = 'student') AS students,
                (SELECT COUNT(*) FROM teachers t WHERE t.department_id = d.id) AS teachers,
                (SELECT COUNT(*) FROM courses c WHERE c.department_id = d.id) AS courses,
                (SELECT COUNT(*) FROM users u WHERE u.department_id = d.id AND u.role = 'admin') AS admins
           FROM departments d ORDER BY d.faculty, d.name`,
      ).all().map((d) => ({
        ...toDepartment(d),
        students: Number(d.students),
        teachers: Number(d.teachers),
        courses: Number(d.courses),
        admins: Number(d.admins),
      }));
      body.facultyDistribution = db.prepare(
        `SELECT faculty, COUNT(*) AS n FROM departments GROUP BY faculty ORDER BY n DESC`,
      ).all().map((x) => ({ faculty: x.faculty || 'Other', count: Number(x.n) }));
      body.recentActivity = db.prepare(
        `SELECT * FROM activity_logs ORDER BY created_at DESC LIMIT 12`,
      ).all();
      body.recentStudents = db.prepare(
        `SELECT u.id, u.name, u.student_id, u.email, u.semester, u.created_at,
                d.code AS department_code
           FROM users u LEFT JOIN departments d ON d.id = u.department_id
          WHERE u.role = 'student' ORDER BY u.created_at DESC LIMIT 8`,
      ).all();
    } else {
      const d = db.prepare('SELECT * FROM departments WHERE id = ?').get(dept);
      body.department = d ? toDepartment(d) : null;
      body.departmentStats = {
        students: count("SELECT COUNT(*) AS n FROM users WHERE role = 'student' AND department_id = ?", dept),
        teachers: count('SELECT COUNT(*) AS n FROM teachers WHERE department_id = ?', dept),
        courses: count('SELECT COUNT(*) AS n FROM courses WHERE department_id = ?', dept),
        activeOfferings: count("SELECT COUNT(*) AS n FROM course_offerings WHERE status = 'active' AND department_id = ?", dept),
        notices: count('SELECT COUNT(*) AS n FROM notices WHERE department_id = ?', dept),
        achievements: count('SELECT COUNT(*) AS n FROM achievements WHERE department_id = ?', dept),
      };
      body.recentActivity = db.prepare(
        `SELECT * FROM activity_logs WHERE department_id = ? ORDER BY created_at DESC LIMIT 10`,
      ).all(dept);
      if (req.user.role === 'teacher' && req.user.teacher_id) {
        body.myDuties = db.prepare(
          `SELECT ed.*, e.type AS exam_type, e.date AS exam_date, e.start_minutes, e.end_minutes,
                  e.room, e.course_code, c.title AS course_title
             FROM exam_duties ed
             JOIN exams e ON e.id = ed.exam_id
             JOIN courses c ON c.department_id = e.department_id AND c.code = e.course_code
            WHERE ed.teacher_id = ? ORDER BY e.date DESC LIMIT 10`,
        ).all(req.user.teacher_id);
        body.myCourses = db.prepare(
          `SELECT o.*, c.title AS course_title, c.credit
             FROM course_offerings o
             JOIN courses c ON c.department_id = o.department_id AND c.code = o.course_code
            WHERE o.teacher_id = ? ORDER BY o.session DESC LIMIT 12`,
        ).all(req.user.teacher_id);
      }
    }

    res.json(body);
  });

  return r;
};
