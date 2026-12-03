-- =============================================================================
-- University Student Management System — Security Rules (PostgreSQL RLS)
-- =============================================================================
-- Role matrix:
--   1. central_admin -> manages `departments` and user roles (`users`) ONLY.
--                       Cannot write department academic/operational data.
--   2. lab_admin     -> writes ONLY academic/operational tables where
--                       `department_id` matches their own `users.department_id`.
--                       Cannot manage `departments` or `users` roles.
--   3. user          -> reads everything across all 10 tables; writes nothing.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Auth & Role Context Helpers (SECURITY DEFINER avoids RLS recursion)
-- -----------------------------------------------------------------------------

-- Resolves the authenticated caller's external auth UID from either:
--   - Supabase/Firebase JWT claims (`request.jwt.claims` -> `sub`), or
--   - Per-transaction session setting (`app.current_auth_uid`) for backend pools.
CREATE OR REPLACE FUNCTION current_actor_auth_uid()
RETURNS TEXT
LANGUAGE sql
STABLE
AS $$
  SELECT COALESCE(
    NULLIF(current_setting('app.current_auth_uid', true), ''),
    NULLIF((NULLIF(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'), '')
  );
$$;

CREATE OR REPLACE FUNCTION current_actor_role()
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT u.role
  FROM users u
  WHERE u.auth_uid = current_actor_auth_uid()
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION current_actor_department_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT u.department_id
  FROM users u
  WHERE u.auth_uid = current_actor_auth_uid()
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION is_authenticated_user()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT current_actor_role() IN ('central_admin', 'lab_admin', 'user');
$$;

CREATE OR REPLACE FUNCTION is_central_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT current_actor_role() = 'central_admin';
$$;

CREATE OR REPLACE FUNCTION is_lab_admin_for(target_department_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT current_actor_role() = 'lab_admin'
     AND target_department_id IS NOT NULL
     AND current_actor_department_id() = target_department_id;
$$;

-- Ensure `authenticated` role exists even outside hosted Supabase (e.g. local Postgres).
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
END
$$;

REVOKE ALL ON FUNCTION current_actor_role() FROM PUBLIC;
REVOKE ALL ON FUNCTION current_actor_department_id() FROM PUBLIC;
REVOKE ALL ON FUNCTION is_authenticated_user() FROM PUBLIC;
REVOKE ALL ON FUNCTION is_central_admin() FROM PUBLIC;
REVOKE ALL ON FUNCTION is_lab_admin_for(UUID) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION current_actor_auth_uid() TO authenticated;
GRANT EXECUTE ON FUNCTION is_authenticated_user() TO authenticated;
GRANT EXECUTE ON FUNCTION is_central_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION is_lab_admin_for(UUID) TO authenticated;

-- Grant base table privileges to authenticated; RLS policies below enforce
-- exact role and department boundaries.
GRANT SELECT, INSERT, UPDATE, DELETE ON
  users,
  departments,
  syllabus,
  semesters,
  courses,
  course_assignments,
  teachers,
  routines,
  teacher_duties,
  notices
TO authenticated;

-- -----------------------------------------------------------------------------
-- 2. Column-level protection on `users` for central_admin
-- -----------------------------------------------------------------------------
-- Enforces "central_admin can manage departments and user roles only":
-- when updating an existing user, only `role`, `department_id`, and `updated_at`
-- may be changed; identity fields (`id`, `auth_uid`, `name`, `email`, `photo_url`)
-- remain immutable via role-management updates.

CREATE OR REPLACE FUNCTION fn_guard_user_role_update()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF is_central_admin() THEN
    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.auth_uid IS DISTINCT FROM OLD.auth_uid
       OR NEW.name IS DISTINCT FROM OLD.name
       OR NEW.email IS DISTINCT FROM OLD.email
       OR NEW.photo_url IS DISTINCT FROM OLD.photo_url THEN
      RAISE EXCEPTION 'central_admin can only modify user role and department_id';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_user_role_update ON users;
CREATE TRIGGER trg_guard_user_role_update
  BEFORE UPDATE ON users
  FOR EACH ROW EXECUTE FUNCTION fn_guard_user_role_update();

-- -----------------------------------------------------------------------------
-- 3. Enable Row Level Security on all 10 tables
-- -----------------------------------------------------------------------------

ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE departments ENABLE ROW LEVEL SECURITY;
ALTER TABLE syllabus ENABLE ROW LEVEL SECURITY;
ALTER TABLE semesters ENABLE ROW LEVEL SECURITY;
ALTER TABLE courses ENABLE ROW LEVEL SECURITY;
ALTER TABLE course_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE teachers ENABLE ROW LEVEL SECURITY;
ALTER TABLE routines ENABLE ROW LEVEL SECURITY;
ALTER TABLE teacher_duties ENABLE ROW LEVEL SECURITY;
ALTER TABLE notices ENABLE ROW LEVEL SECURITY;

-- -----------------------------------------------------------------------------
-- 4. Policies: Read-All for authenticated users (central_admin, lab_admin, user)
-- -----------------------------------------------------------------------------

CREATE POLICY users_read_all ON users
  FOR SELECT USING (is_authenticated_user());

CREATE POLICY departments_read_all ON departments
  FOR SELECT USING (is_authenticated_user());

CREATE POLICY syllabus_read_all ON syllabus
  FOR SELECT USING (is_authenticated_user());

CREATE POLICY semesters_read_all ON semesters
  FOR SELECT USING (is_authenticated_user());

CREATE POLICY courses_read_all ON courses
  FOR SELECT USING (is_authenticated_user());

CREATE POLICY course_assignments_read_all ON course_assignments
  FOR SELECT USING (is_authenticated_user());

CREATE POLICY teachers_read_all ON teachers
  FOR SELECT USING (is_authenticated_user());

CREATE POLICY routines_read_all ON routines
  FOR SELECT USING (is_authenticated_user());

CREATE POLICY teacher_duties_read_all ON teacher_duties
  FOR SELECT USING (is_authenticated_user());

CREATE POLICY notices_read_all ON notices
  FOR SELECT USING (is_authenticated_user());

-- -----------------------------------------------------------------------------
-- 5. Policies: central_admin ONLY on `departments` and `users`
-- -----------------------------------------------------------------------------

CREATE POLICY departments_central_admin_insert ON departments
  FOR INSERT WITH CHECK (is_central_admin());

CREATE POLICY departments_central_admin_update ON departments
  FOR UPDATE
  USING (is_central_admin())
  WITH CHECK (is_central_admin());

CREATE POLICY departments_central_admin_delete ON departments
  FOR DELETE USING (is_central_admin());

CREATE POLICY users_central_admin_insert ON users
  FOR INSERT WITH CHECK (is_central_admin());

CREATE POLICY users_central_admin_update ON users
  FOR UPDATE
  USING (is_central_admin())
  WITH CHECK (is_central_admin());

CREATE POLICY users_central_admin_delete ON users
  FOR DELETE USING (is_central_admin());

-- -----------------------------------------------------------------------------
-- 6. Policies: lab_admin ONLY on department-scoped academic tables
--    (both USING and WITH CHECK enforce department_id = own department_id)
-- -----------------------------------------------------------------------------

-- syllabus
CREATE POLICY syllabus_lab_admin_insert ON syllabus
  FOR INSERT WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY syllabus_lab_admin_update ON syllabus
  FOR UPDATE
  USING (is_lab_admin_for(department_id))
  WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY syllabus_lab_admin_delete ON syllabus
  FOR DELETE USING (is_lab_admin_for(department_id));

-- semesters
CREATE POLICY semesters_lab_admin_insert ON semesters
  FOR INSERT WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY semesters_lab_admin_update ON semesters
  FOR UPDATE
  USING (is_lab_admin_for(department_id))
  WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY semesters_lab_admin_delete ON semesters
  FOR DELETE USING (is_lab_admin_for(department_id));

-- courses
CREATE POLICY courses_lab_admin_insert ON courses
  FOR INSERT WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY courses_lab_admin_update ON courses
  FOR UPDATE
  USING (is_lab_admin_for(department_id))
  WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY courses_lab_admin_delete ON courses
  FOR DELETE USING (is_lab_admin_for(department_id));

-- course_assignments
CREATE POLICY course_assignments_lab_admin_insert ON course_assignments
  FOR INSERT WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY course_assignments_lab_admin_update ON course_assignments
  FOR UPDATE
  USING (is_lab_admin_for(department_id))
  WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY course_assignments_lab_admin_delete ON course_assignments
  FOR DELETE USING (is_lab_admin_for(department_id));

-- teachers
CREATE POLICY teachers_lab_admin_insert ON teachers
  FOR INSERT WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY teachers_lab_admin_update ON teachers
  FOR UPDATE
  USING (is_lab_admin_for(department_id))
  WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY teachers_lab_admin_delete ON teachers
  FOR DELETE USING (is_lab_admin_for(department_id));

-- routines
CREATE POLICY routines_lab_admin_insert ON routines
  FOR INSERT WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY routines_lab_admin_update ON routines
  FOR UPDATE
  USING (is_lab_admin_for(department_id))
  WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY routines_lab_admin_delete ON routines
  FOR DELETE USING (is_lab_admin_for(department_id));

-- teacher_duties
CREATE POLICY teacher_duties_lab_admin_insert ON teacher_duties
  FOR INSERT WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY teacher_duties_lab_admin_update ON teacher_duties
  FOR UPDATE
  USING (is_lab_admin_for(department_id))
  WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY teacher_duties_lab_admin_delete ON teacher_duties
  FOR DELETE USING (is_lab_admin_for(department_id));

-- notices
CREATE POLICY notices_lab_admin_insert ON notices
  FOR INSERT WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY notices_lab_admin_update ON notices
  FOR UPDATE
  USING (is_lab_admin_for(department_id))
  WITH CHECK (is_lab_admin_for(department_id));
CREATE POLICY notices_lab_admin_delete ON notices
  FOR DELETE USING (is_lab_admin_for(department_id));
