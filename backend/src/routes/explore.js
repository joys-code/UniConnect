const express = require('express');
const {
  DAYS, toDepartment, toTeacher, toCourse, toSchedule, toExam, toOffering,
  toNotice, toAchievement, toCalendarEvent, normalizeCode, todayIso,
} = require('../model');
const { HttpError } = require('../errors');

const OFFERING_SELECT = `
  SELECT o.*, c.title AS course_title, t.name AS teacher_name,
         t.designation AS teacher_designation, d.name AS department_name, d.code AS department_code
    FROM course_offerings o
    JOIN courses c ON c.department_id = o.department_id AND c.code = o.course_code
    LEFT JOIN teachers t ON t.id = o.teacher_id
    JOIN departments d ON d.id = o.department_id`;

const byDayAndTime = (a, b) =>
  DAYS.indexOf(a.day) - DAYS.indexOf(b.day) || a.start_minutes - b.start_minutes;

const uniq = (values) => [...new Set(values.filter(Boolean))];

/**
 * University-wide, read-only (everyone logged in, any department):
 *
 *   GET /explore/search?q=...        departments + courses of every
 *                                    department with current/historical
 *                                    offerings, exams and duty teachers
 *   GET /explore/course-search?q=... same, courses only (global code search)
 *   GET /explore/departments/:id     a full department portal
 */
module.exports = function exploreRoutes(db) {
  const r = express.Router();
  const today = todayIso();

  const departmentsWithCounts = () => db
    .prepare(
      `SELECT d.*,
              (SELECT COUNT(*) FROM courses c WHERE c.department_id = d.id) AS courses,
              (SELECT COUNT(*) FROM teachers t WHERE t.department_id = d.id) AS teachers,
              (SELECT COUNT(*) FROM users u WHERE u.department_id = d.id AND u.role = 'student') AS students,
              (SELECT COUNT(*) FROM schedules s WHERE s.department_id = d.id) AS classes
         FROM departments d ORDER BY d.faculty, d.name`,
    )
    .all()
    .map((d) => ({
      ...toDepartment(d),
      courses: Number(d.courses),
      teachers: Number(d.teachers),
      students: Number(d.students),
      classes: Number(d.classes),
    }));

  function examSummary(exams) {
    const mid = exams.find((e) => e.type === 'mid');
    const final = exams.find((e) => e.type === 'final');
    let status = 'not_scheduled';
    if (mid && mid.date < today) status = 'midterm_completed';
    if (final && final.date < today) status = 'completed';
    else if (final) status = 'scheduled';
    else if (mid) status = 'midterm_scheduled';
    return { status, midterm: mid ? toExam(mid) : null, final: final ? toExam(final) : null };
  }

  function dutiesFor(dept, code) {
    return db.prepare(
      `SELECT ed.*, t.name AS teacher_name, t.designation AS teacher_designation,
              e.type AS exam_type, e.date AS exam_date, e.start_minutes, e.end_minutes,
              e.room, e.course_code, e.session, e.status AS exam_status
         FROM exam_duties ed
         JOIN exams e ON e.id = ed.exam_id
         JOIN teachers t ON t.id = ed.teacher_id
        WHERE e.department_id = ? AND e.course_code = ?
        ORDER BY e.date, ed.role, t.name`,
    ).all(dept, code).map((d) => ({
      id: d.id,
      teacherId: d.teacher_id,
      teacherName: d.teacher_name,
      designation: d.teacher_designation,
      role: d.role,
      status: d.status,
      examType: d.exam_type,
      examDate: d.exam_date,
      startMinutes: d.start_minutes,
      endMinutes: d.end_minutes,
      room: d.room,
    }));
  }

  function courseDetails(dept, c, deptObj) {
    const code = c.code.toUpperCase();
    const offerings = db.prepare(
      `${OFFERING_SELECT} WHERE o.department_id = ? AND o.course_code = ? ORDER BY o.session DESC`,
    ).all(dept, c.code).map(toOffering);
    const currentOffering = offerings.find((o) => o.status === 'active') ?? offerings[0] ?? null;
    const exams = db.prepare(
      'SELECT * FROM exams WHERE department_id = ? AND course_code = ? ORDER BY date, start_minutes',
    ).all(dept, c.code);
    const schedules = db.prepare(
      'SELECT * FROM schedules WHERE department_id = ? AND course_code = ?',
    ).all(dept, c.code).sort(byDayAndTime);
    const teacherIds = uniq([
      ...offerings.map((o) => o.teacherId),
      ...schedules.map((s) => s.teacher_id),
    ]);
    const assignedTeachers = teacherIds
      .map((tid) => db.prepare('SELECT * FROM teachers WHERE id = ?').get(tid))
      .filter(Boolean)
      .map((t) => toTeacher(t, deptObj.name));
    const teachers = uniq([
      ...offerings.map((o) => o.teacherName),
      ...assignedTeachers.map((t) => t.name),
    ]);
    const previousTeachers = uniq(
      offerings
        .filter((o) => o.status === 'completed' || (currentOffering && o.session < currentOffering.session))
        .map((o) => o.teacherName),
    );
    const summary = examSummary(exams);
    return {
      department: deptObj,
      course: toCourse(c),
      currentOffering,
      offerings,
      teachers: assignedTeachers,
      currentCourseTeacher: currentOffering?.teacherName
        || teachers[0]
        || '',
      previousTeachers,
      classes: schedules.map(toSchedule),
      exams: exams.map(toExam),
      examStatus: summary.status,
      midterm: summary.midterm,
      final: summary.final,
      examRoom: summary.final?.room || summary.midterm?.room || '',
      dutyTeachers: dutiesFor(dept, c.code),
    };
  }

  function teacherCourses(t) {
    const map = new Map();
    const offered = db.prepare(
      `SELECT c.* FROM course_offerings o
         JOIN courses c ON c.department_id = o.department_id AND c.code = o.course_code
        WHERE o.teacher_id = ? AND o.department_id = ?`,
    ).all(t.id, t.department_id);
    for (const c of offered) map.set(c.code.toUpperCase(), toCourse(c));

    const scheduled = db.prepare(
      `SELECT DISTINCT c.* FROM schedules s
         JOIN courses c ON c.department_id = s.department_id AND c.code = s.course_code
        WHERE s.teacher_id = ? AND s.department_id = ?`,
    ).all(t.id, t.department_id);
    for (const c of scheduled) {
      if (!map.has(c.code.toUpperCase())) map.set(c.code.toUpperCase(), toCourse(c));
    }

    return [...map.values()].sort((a, b) => a.semester - b.semester || a.code.localeCompare(b.code));
  }

  function search(req, res, { coursesOnly = false } = {}) {
    const q = String(req.query.q ?? '').trim();
    const lower = q.toLowerCase();
    const all = departmentsWithCounts();
    if (!q) {
      return res.json({ query: '', departments: coursesOnly ? [] : all, courses: [], teachers: [] });
    }
    const departments = coursesOnly ? [] : all.filter((d) =>
      [d.name, d.code, d.faculty].some((v) => String(v).toLowerCase().includes(lower)));

    const codeQ = normalizeCode(q).toLowerCase();
    const found = db.prepare(
      `SELECT c.*, d.name AS department_name, d.code AS department_code, d.faculty AS department_faculty
         FROM courses c JOIN departments d ON d.id = c.department_id
        WHERE LOWER(REPLACE(REPLACE(c.code, ' ', ''), '-', '')) LIKE ? OR LOWER(c.title) LIKE ?
        ORDER BY d.name, c.semester, c.code LIMIT 60`,
    ).all(`%${codeQ}%`, `%${lower}%`);

    const deptById = new Map(all.map((d) => [d.id, d]));
    const courses = found.map((c) => {
      const dept = deptById.get(c.department_id) ?? {
        id: c.department_id, code: c.department_code, name: c.department_name, faculty: c.department_faculty,
      };
      return courseDetails(c.department_id, c, dept);
    });

    const foundTeachers = coursesOnly
      ? []
      : db.prepare(
          `SELECT t.*, d.name AS department_name, d.code AS department_code, d.faculty AS department_faculty
             FROM teachers t JOIN departments d ON d.id = t.department_id
            WHERE LOWER(t.name) LIKE ?
            ORDER BY t.name LIMIT 40`,
        ).all(`%${lower}%`);

    const teachers = foundTeachers.map((t) => {
      const dept = deptById.get(t.department_id) ?? {
        id: t.department_id, code: t.department_code, name: t.department_name, faculty: t.department_faculty,
      };
      return {
        teacher: toTeacher(t, dept.name),
        department: dept,
        courses: teacherCourses(t),
      };
    });

    res.json({ query: q, departments, courses, teachers });
  }

  r.get('/search', (req, res) => search(req, res));
  r.get('/course-search', (req, res) => search(req, res, { coursesOnly: true }));

  r.get('/departments/:id', (req, res) => {
    const id = Number(req.params.id);
    const d = db.prepare('SELECT * FROM departments WHERE id = ?').get(id);
    if (!d) throw new HttpError(404, 'Department not found.');
    const courses = db.prepare('SELECT * FROM courses WHERE department_id = ? ORDER BY semester, code').all(id);
    const teachers = db.prepare('SELECT * FROM teachers WHERE department_id = ? ORDER BY name').all(id);
    const schedules = db.prepare('SELECT * FROM schedules WHERE department_id = ?').all(id).sort(byDayAndTime);
    const exams = db.prepare('SELECT * FROM exams WHERE department_id = ? ORDER BY date, start_minutes').all(id);
    const offerings = db.prepare(`${OFFERING_SELECT} WHERE o.department_id = ? ORDER BY o.session DESC`)
      .all(id).map(toOffering);
    const notices = db.prepare(
      `SELECT n.*, d.name AS department_name, d.code AS department_code
         FROM notices n JOIN departments d ON d.id = n.department_id
        WHERE n.department_id = ? ORDER BY n.is_pinned DESC, n.published_at DESC LIMIT 30`,
    ).all(id).map(toNotice);
    const achievements = db.prepare(
      `SELECT a.*, d.name AS department_name, d.code AS department_code
         FROM achievements a JOIN departments d ON d.id = a.department_id
        WHERE a.department_id = ? ORDER BY a.year DESC LIMIT 60`,
    ).all(id).map(toAchievement);
    const calendar = db.prepare(
      `SELECT e.*, d.name AS department_name
         FROM calendar_events e LEFT JOIN departments d ON d.id = e.department_id
        WHERE e.department_id IS NULL OR e.department_id = ?
        ORDER BY e.start_date LIMIT 120`,
    ).all(id).map(toCalendarEvent);

    const offeringsByCourse = new Map();
    for (const o of offerings) {
      if (!offeringsByCourse.has(o.courseCode.toUpperCase())) offeringsByCourse.set(o.courseCode.toUpperCase(), []);
      offeringsByCourse.get(o.courseCode.toUpperCase()).push(o);
    }
    const teacherName = new Map(teachers.map((t) => [t.id, t.name]));

    const semesters = [];
    for (let n = 1; n <= 8; n++) {
      const list = courses.filter((c) => Number(c.semester) === n).map((c) => {
        const history = offeringsByCourse.get(c.code.toUpperCase()) ?? [];
        const current = history.find((o) => o.status === 'active') ?? history[0] ?? null;
        const classes = schedules.filter((s) => s.course_code.toUpperCase() === c.code.toUpperCase());
        return {
          ...toCourse(c),
          currentOffering: current,
          currentTeacher: current?.teacherName || teacherName.get(classes[0]?.teacher_id) || '',
          classes: classes.map(toSchedule),
          exams: exams.filter((e) => e.course_code.toUpperCase() === c.code.toUpperCase()).map(toExam),
        };
      });
      semesters.push({
        number: n,
        label: `${['1st', '2nd', '3rd', '4th', '5th', '6th', '7th', '8th'][n - 1]} Semester`,
        courses: list,
      });
    }

    const labAdmin = db.prepare(
      `SELECT name FROM users
        WHERE department_id = ? AND role = 'admin' AND is_active = 1
        ORDER BY is_super ASC, name LIMIT 1`,
    ).get(id);
    const labAdminName = labAdmin?.name || d.head_name || '';

    res.json({
      labAdminName,
      department: {
        ...toDepartment(d),
        labAdminName,
        counts: {
          teachers: teachers.length,
          courses: courses.length,
          students: Number(db.prepare(
            "SELECT COUNT(*) AS n FROM users WHERE department_id = ? AND role = 'student'",
          ).get(id).n),
          notices: notices.length,
          achievements: achievements.length,
        },
      },
      semesters,
      courses: courses.map(toCourse),
      teachers: teachers.map((t) => toTeacher(t, d.name)),
      schedules: schedules.map(toSchedule),
      exams: exams.map(toExam),
      offerings,
      notices,
      achievements,
      calendar,
    });
  });

  return r;
};
