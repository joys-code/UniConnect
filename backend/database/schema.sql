-- =============================================================================
-- University Student Management System — PostgreSQL / Supabase Schema
-- =============================================================================
-- Defines the 10 core tables, relationships, composite foreign keys,
-- integrity triggers, and indexes. Security policies live in rls_policies.sql.
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS citext;

-- -----------------------------------------------------------------------------
-- 1. Departments & Users (with safe circular FK handling)
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS departments (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name         TEXT NOT NULL UNIQUE CHECK (char_length(trim(name)) > 0),
  short_name   CITEXT NOT NULL UNIQUE CHECK (short_name ~ '^[A-Za-z0-9&-]{2,12}$'),
  lab_admin_id UUID,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS users (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  auth_uid      TEXT NOT NULL UNIQUE,
  name          TEXT NOT NULL CHECK (char_length(trim(name)) > 0),
  email         CITEXT NOT NULL UNIQUE,
  role          TEXT NOT NULL DEFAULT 'user'
                CHECK (role IN ('central_admin', 'lab_admin', 'user')),
  department_id UUID REFERENCES departments(id) ON DELETE RESTRICT,
  photo_url     TEXT NOT NULL DEFAULT '',
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- central_admin is university-wide (department_id MUST be NULL);
  -- lab_admin MUST be bound to a department so writes can be scoped.
  CONSTRAINT chk_user_role_department CHECK (
    (role = 'central_admin' AND department_id IS NULL)
    OR (role = 'lab_admin' AND department_id IS NOT NULL)
    OR (role = 'user')
  )
);

-- Added after users exists; DEFERRABLE allows assigning lab_admin_id within the
-- same transaction when creating/promoting a department admin.
ALTER TABLE departments
  DROP CONSTRAINT IF EXISTS fk_departments_lab_admin;

ALTER TABLE departments
  ADD CONSTRAINT fk_departments_lab_admin
  FOREIGN KEY (lab_admin_id)
  REFERENCES users(id)
  ON DELETE SET NULL
  DEFERRABLE INITIALLY DEFERRED;

-- -----------------------------------------------------------------------------
-- 2. Academic Structure: Syllabus, Semesters, Courses, Teachers
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS syllabus (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  department_id UUID NOT NULL REFERENCES departments(id) ON DELETE CASCADE,
  file_url     TEXT,
  content_text TEXT,
  session_year TEXT NOT NULL CHECK (char_length(trim(session_year)) > 0),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_syllabus_payload CHECK (
    (file_url IS NOT NULL AND char_length(trim(file_url)) > 0)
    OR (content_text IS NOT NULL AND char_length(trim(content_text)) > 0)
  ),
  UNIQUE (department_id, session_year)
);

CREATE TABLE IF NOT EXISTS semesters (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  department_id UUID NOT NULL REFERENCES departments(id) ON DELETE CASCADE,
  number        INTEGER NOT NULL CHECK (number BETWEEN 1 AND 12),
  name          TEXT NOT NULL CHECK (char_length(trim(name)) > 0),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (department_id, number),
  -- Supports composite FKs to prevent cross-department links.
  UNIQUE (id, department_id)
);

CREATE TABLE IF NOT EXISTS courses (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  department_id UUID NOT NULL REFERENCES departments(id) ON DELETE CASCADE,
  semester_id   UUID NOT NULL,
  code          CITEXT NOT NULL CHECK (char_length(trim(code)) > 0),
  title         TEXT NOT NULL CHECK (char_length(trim(title)) > 0),
  credit        NUMERIC(3, 1) NOT NULL CHECK (credit > 0 AND credit <= 20),
  type          TEXT NOT NULL CHECK (type IN ('theory', 'lab')),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (department_id, code),
  -- Supports composite FKs from course_assignments.
  UNIQUE (id, department_id),
  CONSTRAINT fk_courses_semester_dept
    FOREIGN KEY (semester_id, department_id)
    REFERENCES semesters(id, department_id)
    ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS teachers (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  department_id UUID NOT NULL REFERENCES departments(id) ON DELETE CASCADE,
  name          TEXT NOT NULL CHECK (char_length(trim(name)) > 0),
  designation   TEXT NOT NULL DEFAULT 'Lecturer'
                CHECK (char_length(trim(designation)) > 0),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Supports composite FKs from course_assignments and teacher_duties.
  UNIQUE (id, department_id)
);

-- -----------------------------------------------------------------------------
-- 3. Teaching Assignments, Routines, Teacher Duties & Notices
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS course_assignments (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  -- Stored and constrained against course, teacher, and semester so RLS stays
  -- direct and cross-department assignments are impossible.
  department_id    UUID NOT NULL REFERENCES departments(id) ON DELETE CASCADE,
  course_id        UUID NOT NULL,
  teacher_id       UUID NOT NULL,
  semester_id      UUID NOT NULL,
  academic_session TEXT NOT NULL CHECK (academic_session ~ '^\d{4}(-\d{4})?$'),
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (course_id, teacher_id, semester_id, academic_session),
  CONSTRAINT fk_assign_course_dept
    FOREIGN KEY (course_id, department_id)
    REFERENCES courses(id, department_id)
    ON DELETE CASCADE,
  CONSTRAINT fk_assign_teacher_dept
    FOREIGN KEY (teacher_id, department_id)
    REFERENCES teachers(id, department_id)
    ON DELETE RESTRICT,
  CONSTRAINT fk_assign_semester_dept
    FOREIGN KEY (semester_id, department_id)
    REFERENCES semesters(id, department_id)
    ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS routines (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  department_id UUID NOT NULL REFERENCES departments(id) ON DELETE CASCADE,
  semester_id   UUID NOT NULL,
  type          TEXT NOT NULL CHECK (type IN ('class', 'midterm', 'final')),
  file_url      TEXT,
  entries       JSONB,
  published_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT fk_routines_semester_dept
    FOREIGN KEY (semester_id, department_id)
    REFERENCES semesters(id, department_id)
    ON DELETE CASCADE,
  CONSTRAINT chk_routine_payload CHECK (
    (file_url IS NOT NULL AND char_length(trim(file_url)) > 0)
    OR (entries IS NOT NULL AND jsonb_typeof(entries) = 'array')
  )
);

CREATE TABLE IF NOT EXISTS teacher_duties (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  -- Stored and constrained against teachers so lab_admin RLS checks are direct.
  department_id UUID NOT NULL REFERENCES departments(id) ON DELETE CASCADE,
  teacher_id    UUID NOT NULL,
  date          DATE NOT NULL,
  duty_type     TEXT NOT NULL CHECK (char_length(trim(duty_type)) > 0),
  note          TEXT NOT NULL DEFAULT '',
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT fk_duty_teacher_dept
    FOREIGN KEY (teacher_id, department_id)
    REFERENCES teachers(id, department_id)
    ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS notices (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  department_id UUID NOT NULL REFERENCES departments(id) ON DELETE CASCADE,
  title         TEXT NOT NULL CHECK (char_length(trim(title)) > 0),
  body          TEXT NOT NULL DEFAULT '',
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- -----------------------------------------------------------------------------
-- 4. Integrity Triggers (Derived department_id & Lab Admin validation)
-- -----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION fn_touch_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION fn_sync_assignment_department()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.department_id IS NULL THEN
    SELECT c.department_id INTO NEW.department_id
    FROM courses c
    WHERE c.id = NEW.course_id;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION fn_sync_duty_department()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.department_id IS NULL THEN
    SELECT t.department_id INTO NEW.department_id
    FROM teachers t
    WHERE t.id = NEW.teacher_id;
  END IF;
  RETURN NEW;
END;
$$;

-- Ensures departments.lab_admin_id points to a lab_admin of that department.
CREATE OR REPLACE FUNCTION fn_validate_department_lab_admin()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  v_role TEXT;
  v_dept UUID;
BEGIN
  IF NEW.lab_admin_id IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT u.role, u.department_id
    INTO v_role, v_dept
  FROM users u
  WHERE u.id = NEW.lab_admin_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'lab_admin_id % does not exist', NEW.lab_admin_id;
  END IF;
  IF v_role <> 'lab_admin' OR v_dept IS DISTINCT FROM NEW.id THEN
    RAISE EXCEPTION 'User % must have role lab_admin in department %', NEW.lab_admin_id, NEW.id;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_departments_updated ON departments;
CREATE TRIGGER trg_departments_updated
  BEFORE UPDATE ON departments
  FOR EACH ROW EXECUTE FUNCTION fn_touch_updated_at();

DROP TRIGGER IF EXISTS trg_users_updated ON users;
CREATE TRIGGER trg_users_updated
  BEFORE UPDATE ON users
  FOR EACH ROW EXECUTE FUNCTION fn_touch_updated_at();

DROP TRIGGER IF EXISTS trg_syllabus_updated ON syllabus;
CREATE TRIGGER trg_syllabus_updated
  BEFORE UPDATE ON syllabus
  FOR EACH ROW EXECUTE FUNCTION fn_touch_updated_at();

DROP TRIGGER IF EXISTS trg_courses_updated ON courses;
CREATE TRIGGER trg_courses_updated
  BEFORE UPDATE ON courses
  FOR EACH ROW EXECUTE FUNCTION fn_touch_updated_at();

DROP TRIGGER IF EXISTS trg_teachers_updated ON teachers;
CREATE TRIGGER trg_teachers_updated
  BEFORE UPDATE ON teachers
  FOR EACH ROW EXECUTE FUNCTION fn_touch_updated_at();

DROP TRIGGER IF EXISTS trg_routines_updated ON routines;
CREATE TRIGGER trg_routines_updated
  BEFORE UPDATE ON routines
  FOR EACH ROW EXECUTE FUNCTION fn_touch_updated_at();

DROP TRIGGER IF EXISTS trg_notices_updated ON notices;
CREATE TRIGGER trg_notices_updated
  BEFORE UPDATE ON notices
  FOR EACH ROW EXECUTE FUNCTION fn_touch_updated_at();

DROP TRIGGER IF EXISTS trg_assignments_fill_dept ON course_assignments;
CREATE TRIGGER trg_assignments_fill_dept
  BEFORE INSERT ON course_assignments
  FOR EACH ROW EXECUTE FUNCTION fn_sync_assignment_department();

DROP TRIGGER IF EXISTS trg_duties_fill_dept ON teacher_duties;
CREATE TRIGGER trg_duties_fill_dept
  BEFORE INSERT ON teacher_duties
  FOR EACH ROW EXECUTE FUNCTION fn_sync_duty_department();

DROP TRIGGER IF EXISTS trg_validate_dept_lab_admin ON departments;
CREATE CONSTRAINT TRIGGER trg_validate_dept_lab_admin
  AFTER INSERT OR UPDATE OF lab_admin_id ON departments
  DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION fn_validate_department_lab_admin();

-- Keeps departments.lab_admin_id in sync if a user is demoted or moved.
CREATE OR REPLACE FUNCTION fn_clear_stale_lab_admin()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.role <> 'lab_admin' OR NEW.department_id IS DISTINCT FROM OLD.department_id THEN
    UPDATE departments
    SET lab_admin_id = NULL
    WHERE lab_admin_id = OLD.id
      AND (NEW.role <> 'lab_admin' OR id IS DISTINCT FROM NEW.department_id);
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_clear_stale_lab_admin ON users;
CREATE TRIGGER trg_clear_stale_lab_admin
  AFTER UPDATE OF role, department_id ON users
  FOR EACH ROW EXECUTE FUNCTION fn_clear_stale_lab_admin();

-- -----------------------------------------------------------------------------
-- 5. Indexes
-- -----------------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_users_role ON users(role);
CREATE INDEX IF NOT EXISTS idx_users_department ON users(department_id);
CREATE INDEX IF NOT EXISTS idx_syllabus_dept_session ON syllabus(department_id, session_year);
CREATE INDEX IF NOT EXISTS idx_semesters_dept ON semesters(department_id, number);
CREATE INDEX IF NOT EXISTS idx_courses_dept_sem ON courses(department_id, semester_id);
CREATE INDEX IF NOT EXISTS idx_assignments_dept ON course_assignments(department_id, semester_id, academic_session);
CREATE INDEX IF NOT EXISTS idx_assignments_teacher ON course_assignments(teacher_id);
CREATE INDEX IF NOT EXISTS idx_teachers_dept ON teachers(department_id);
CREATE INDEX IF NOT EXISTS idx_routines_dept_sem ON routines(department_id, semester_id, type, published_at DESC);
CREATE INDEX IF NOT EXISTS idx_duties_dept_date ON teacher_duties(department_id, date DESC);
CREATE INDEX IF NOT EXISTS idx_duties_teacher_date ON teacher_duties(teacher_id, date DESC);
CREATE INDEX IF NOT EXISTS idx_notices_dept_created ON notices(department_id, created_at DESC);
