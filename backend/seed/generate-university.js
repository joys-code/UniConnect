/**
 * Generates the 33 UniConnect department seed files (Psychology already has
 * its own detailed syllabus in psy.json, so it is left untouched).
 *
 * Run from backend/:  node seed/generate-university.js
 *
 * The output is a normal seed/departments/*.json file, so the server keeps
 * using the same simple "one department or an array of departments" format.
 */
const fs = require('node:fs');
const path = require('node:path');

const DEPARTMENTS = [
  ['CSE', 'Department of Computer Science & Engineering', 'Faculty of Engineering', 'Computer Science'],
  ['EEE', 'Department of Electrical & Electronic Engineering', 'Faculty of Engineering', 'Electrical Engineering'],
  ['ME', 'Department of Mechanical Engineering', 'Faculty of Engineering', 'Mechanical Engineering'],
  ['CE', 'Department of Civil Engineering', 'Faculty of Engineering', 'Civil Engineering'],
  ['SWE', 'Department of Software Engineering', 'Faculty of Engineering', 'Software Engineering'],
  ['ARC', 'Department of Architecture', 'Faculty of Engineering', 'Architecture'],
  ['BBA', 'Department of Business Administration', 'Faculty of Business', 'Business Administration'],
  ['ACC', 'Department of Accounting & Information Systems', 'Faculty of Business', 'Accounting'],
  ['FIN', 'Department of Finance', 'Faculty of Business', 'Finance'],
  ['MKT', 'Department of Marketing', 'Faculty of Business', 'Marketing'],
  ['ECO', 'Department of Economics', 'Faculty of Social Science', 'Economics'],
  ['ENG', 'Department of English', 'Faculty of Arts', 'English Literature'],
  ['BEN', 'Department of Bengali', 'Faculty of Arts', 'Bengali Literature'],
  ['HIS', 'Department of History', 'Faculty of Arts', 'History'],
  ['PHI', 'Department of Philosophy', 'Faculty of Arts', 'Philosophy'],
  ['ISL', 'Department of Islamic Studies', 'Faculty of Arts', 'Islamic Studies'],
  ['SOC', 'Department of Sociology', 'Faculty of Social Science', 'Sociology'],
  ['POL', 'Department of Political Science', 'Faculty of Social Science', 'Political Science'],
  ['IR', 'Department of International Relations', 'Faculty of Social Science', 'International Relations'],
  ['LAW', 'Department of Law', 'Faculty of Law', 'Law'],
  ['MAT', 'Department of Mathematics', 'Faculty of Science', 'Mathematics'],
  ['PHY', 'Department of Physics', 'Faculty of Science', 'Physics'],
  ['CHE', 'Department of Chemistry', 'Faculty of Science', 'Chemistry'],
  ['BIO', 'Department of Biology', 'Faculty of Life Science', 'Biology'],
  ['GEO', 'Department of Geography & Environment', 'Faculty of Life Science', 'Geography'],
  ['STA', 'Department of Statistics', 'Faculty of Science', 'Statistics'],
  ['PHA', 'Department of Pharmacy', 'Faculty of Life Science', 'Pharmacy'],
  ['MED', 'Department of Medicine', 'Faculty of Medicine', 'Medicine'],
  ['NUR', 'Department of Nursing', 'Faculty of Medicine', 'Nursing'],
  ['FT', 'Department of Food Technology', 'Faculty of Life Science', 'Food Technology'],
  ['AGRI', 'Department of Agriculture', 'Faculty of Agriculture', 'Agriculture'],
  ['EDU', 'Department of Education', 'Faculty of Education', 'Education'],
  ['JMC', 'Department of Journalism & Media Studies', 'Faculty of Social Science', 'Journalism'],
];

const FIRST = ['Prof. Dr. Aminul', 'Prof. Dr. Farhana', 'Dr. Rezaul', 'Dr. Nusrat', 'Prof. Dr. Shahidul',
  'Dr. Tanvir', 'Dr. Sabina', 'Prof. Dr. Kamrul', 'Dr. Mehedi', 'Dr. Shirin'];
const LAST = ['Islam', 'Akter', 'Hossain', 'Rahman', 'Chowdhury', 'Karim', 'Sultana', 'Ahmed', 'Alam', 'Jahan'];

const TITLES = [
  (f) => `Introduction to ${f}`,
  (f) => `Fundamentals of ${f}`,
  (f) => `Mathematics for ${f}`,
  () => 'Communication Skills',
  () => 'Computer Applications',
  (f) => `${f} Systems`,
  (f) => `Applied ${f}`,
  (f) => `Statistics for ${f}`,
  () => 'Academic Writing',
  (f) => `Laboratory on ${f} I`,
  (f) => `Intermediate ${f}`,
  (f) => `${f} Design`,
  (f) => `Data Analysis for ${f}`,
  () => 'Research Methods',
  (f) => `Laboratory on ${f} II`,
  (f) => `Advanced ${f}`,
  (f) => `${f} Management`,
  () => 'Professional Ethics',
  () => 'Project Management',
  (f) => `Laboratory on ${f} III`,
  (f) => `${f} Theory`,
  (f) => `${f} Practice`,
  () => 'Entrepreneurship',
  (f) => `Digital ${f}`,
  () => 'Seminar I',
  (f) => `Modern ${f}`,
  (f) => `${f} Policy`,
  (f) => `Sustainable ${f}`,
  () => 'Internship Preparation',
  () => 'Seminar II',
  (f) => `Advanced Topics in ${f}`,
  (f) => `${f} Capstone Project`,
  (f) => `Innovation in ${f}`,
  () => 'Research Project I',
  () => 'Elective I',
  (f) => `${f} Internship`,
  () => 'Research Project II',
  () => 'Professional Development',
  () => 'Elective II',
  () => 'Comprehensive Examination',
];

const creditFor = (title) => (/Laboratory|Seminar|Internship|Project|Comprehensive/.test(title) ? 2 : 3);

function coursesFor(code, field) {
  const courses = [];
  for (let semester = 1; semester <= 8; semester++) {
    for (let i = 0; i < 5; i++) {
      const n = (semester - 1) * 5 + i;
      const title = TITLES[n](field);
      courses.push({
        code: `${code} ${semester}0${i + 1}`,
        title,
        credit: creditFor(title),
        marks: 100,
        semester,
        description: `${title} is a core course of the ${field} programme.`,
        outline: `Unit 1: Foundations and key concepts.\nUnit 2: Methods, tools and applications.\nUnit 3: Contemporary issues and case studies.\nUnit 4: Project work and presentation.`,
        books: `1. Principal textbook for ${title}.\n2. Recommended readings supplied by the course teacher.`,
        courseType: /Laboratory/.test(title) ? 'lab' : 'theory',
      });
    }
  }
  return courses;
}

function department(index, [code, name, faculty, field]) {
  const head = `${FIRST[index % FIRST.length]} ${LAST[index % LAST.length]}`;
  const head2 = `${FIRST[(index + 3) % FIRST.length]} ${LAST[(index + 5) % LAST.length]}`;
  const overview = `The ${name.replace('Department of ', '')} at UniConnect is a centre of excellence for teaching, research and community engagement. The department offers a four-year undergraduate programme organised into eight semesters, with a strong emphasis on ${field.toLowerCase()}, critical thinking, practical skills and professional ethics.`;
  return {
    code,
    name,
    faculty,
    overview,
    headName: head,
    headEmail: `head.${code.toLowerCase()}@uniconnect.edu`,
    headPhone: `+880 17${String(10000000 + index * 137).slice(0, 8)}`,
    headMessage: `Welcome to the ${name}. Our curriculum combines a solid academic foundation with hands-on experience, and our faculty members are committed to helping every student succeed.`,
    established: String(1995 + (index % 25)),
    courses: coursesFor(code, field),
    notices: [
      {
        title: `${name} — Semester Orientation`,
        body: `An orientation for newly admitted students of the ${name} will be held in the department seminar room. Attendance is mandatory for all first-semester students.`,
        category: 'academic',
        semester: 1,
        publishedAt: '2026-09-02',
        isPinned: true,
      },
      {
        title: `Midterm Examination Routine — ${code}`,
        body: `The midterm examination routine for the ${name} has been published. Students should check the examination schedule and bring their student ID cards.`,
        category: 'midterm',
        publishedAt: '2026-11-01',
      },
    ],
    calendar: [
      { title: 'Semester begins', type: 'semester_start', startDate: '2026-09-01', description: 'Classes start for the Fall 2026 semester.' },
      { title: 'Midterm examinations', type: 'midterm', startDate: '2026-11-15', endDate: '2026-11-22', description: 'Midterm examination week.' },
      { title: 'Victory Day', type: 'holiday', startDate: '2026-12-16', description: 'University closed.' },
      { title: 'Final examinations', type: 'final', startDate: '2027-01-10', endDate: '2027-01-22', description: 'Final examination week.' },
      { title: 'Semester ends', type: 'semester_end', startDate: '2027-01-31', description: 'End of the Fall 2026 semester.' },
    ],
  };
}

const departments = DEPARTMENTS.map((d, i) => department(i, d));
const out = path.join(__dirname, 'departments', '00-university.json');
fs.writeFileSync(out, `${JSON.stringify(departments, null, 2)}\n`);
console.log(`Wrote ${departments.length} departments (${departments.reduce((n, d) => n + d.courses.length, 0)} courses) to ${out}`);
