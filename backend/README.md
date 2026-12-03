# EduTrack API

Node.js + Express + **Supabase Postgres** (via `pg`). Login is
**Supabase Authentication** (email/password & Google); the API checks the
Supabase access token (JWT) and keeps role / department / access in its own
`users` table (linked by `users.auth_uid`).
Every teacher, course, class and exam belongs to a **department**; a user
only ever sees their own department's data.

| Role | How they get an account | Can do |
|---|---|---|
| **admin** | First admin of a department via `POST /api/auth/setup`, more admins from the app | Full CRUD: syllabus, teachers (+ their login), routine (add / edit / delete / CSV upload / replace), exams, accounts |
| **teacher** | Created by admin | Read only |
| **student** | Self sign-up (`POST /api/auth/register`) | Read only |

Access is checked on every request (the user row is re-read), so when the
admin turns an account off or resets its password, the old session stops
working immediately. Admin-made accounts (teachers, admins) and sign-ups
are created in Supabase Auth by the backend (`SUPABASE_SERVICE_ROLE_KEY`), so passwords
set by the admin work in Supabase Auth straight away.

Accounts made before the switch to Supabase Auth move over on their first
login: Supabase Auth rejects invalid credentials, the app sends email + password to
`POST /auth/migrate`, and if it matches the old password a Supabase Auth login
with the same password is created.

### Supabase Auth setup

1. Supabase Dashboard → **Authentication → Providers → Email → Enable**.
2. Enable **Google** provider and add your Web Client ID (`GOOGLE_WEB_CLIENT_ID`) if using Google Sign-In.
3. Copy **Project URL**, **anon public key**, and **service_role secret key** from **Project Settings → API** into `backend/.env` (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`) and client `.env` (`SUPABASE_URL`, `SUPABASE_ANON_KEY`). Never commit secrets.

## Run

```bash
cd backend
npm install
npm start          # http://0.0.0.0:3000/api
npm test           # API tests
```

Data is stored in Supabase: set `DATABASE_URL` in `backend/.env` (see
below) — the server won't start without it. Set `SUPABASE_SERVICE_ROLE_KEY`
for full Supabase Auth account management. `npm test` needs no live Supabase: it
runs on PGlite, a real Postgres inside the test process.

| Env | Default |
|---|---|
| `PORT` | `3000` |
| `SUPABASE_SERVICE_ROLE_KEY` | recommended — service_role key from Supabase API settings. Without it: **basic mode** (`/api/health` shows `"auth": "basic"`): token checks and sign-ups work; admin password/email changes and deleting `auth.users` rows require `SUPABASE_SERVICE_ROLE_KEY` |
| `SUPABASE_URL` / `SUPABASE_ANON_KEY` | `SUPABASE_URL` defaults from `DATABASE_URL`; `SUPABASE_ANON_KEY` is used for basic auth calls and token fallback |
| `SUPABASE_JWT_SECRET` | optional — needed only for local HS256 JWT verification when asymmetric JWKS isn't used |
| `DATABASE_URL` | **required** — Supabase Postgres connection string |
| `DATABASE_CA_CERT` | optional — Supabase's SSL certificate (PEM, `\n` for line breaks). Set → the server certificate is verified |
| `API_KEY` | unset → off. Set → every request except `/health` needs `X-API-Key` |

### Database: Supabase

1. [supabase.com](https://supabase.com) → New project, region **South Asia
   (Mumbai)** (same as Vercel `bom1`). Save the database password.
2. Project → **Connect** (or Project Settings → Database) → Connection
   string → **Transaction pooler** (port 6543, works well with Vercel). It
   looks like
   `postgresql://postgres.<ref>:<password>@aws-0-ap-south-1.pooler.supabase.com:6543/postgres`.
3. Put it in `backend/.env` as `DATABASE_URL=…` (local), and on Vercel →
   Settings → Environment Variables as `DATABASE_URL` (with
   `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_ANON_KEY` and `API_KEY`), then redeploy.

Tables and the Psychology seed are created on first start; `GET
/api/health` shows `"storage": "supabase"`. Row level security is on for
every table with no policies, so Supabase's public REST API (anon key)
can't read them — only the backend (database owner) can.

`src/postgres.js` keeps the small synchronous API the routes use
(`db.prepare(sql).get/all/run`, `?` placeholders) and runs `pg` in a
worker thread (`src/pg-worker.js`). Tests use an in-memory fake auth provider
(`test/fake-supabase-auth.js`) and PGlite.

To keep cold starts fast, the database remembers what was done in a `meta`
table: `schema_version` (`SCHEMA_VERSION` in `src/db.js`) and `seed_hash` (a hash of the seed files).
A known database costs one query for each instead of re-running everything.
When you change the schema, bump `SCHEMA_VERSION` and write the change so
it also works on an existing database (`ALTER TABLE … ADD COLUMN IF NOT EXISTS`).

Request bodies are limited to 4.5 MB (Vercel's limit). Uploaded files go as
base64, so a file can be about 3 MB; the app refuses bigger ones.

## Adding more departments (up to all 34)

Each file in `seed/departments/*.json` is one department plus its
syllabus (see `psy.json`, generated from the Psychology syllabus). Add a
file like:

```json
{ "code": "CSE", "name": "Department of CSE", "faculty": "Faculty of Engineering",
  "courses": [ { "code": "CSE 101", "title": "…", "credit": 3, "semester": 1, "marks": 100 } ] }
```

and restart. The seed runs again only when a seed file changes (so a
department the main admin deleted doesn't come back on every restart).
Existing courses are never overwritten by the seed. Then
open the app → "Set up admin for …" to create that department's admin.
The syllabus can also be uploaded later from the app as CSV.

## Endpoints (all under `/api`)

Public: `GET /health`, `GET /auth/status`, `GET /auth/departments`,
`POST /auth/setup`, `POST /auth/register` (create the account; the app then
signs in with Supabase Auth), `POST /auth/migrate`

Logged in (`Authorization: Bearer <Supabase access token>`):

| | GET (everyone) | Write (admin) |
|---|---|---|
| `/courses` | list, `/:code` | POST, PUT `/:code`, DELETE `/:code`, POST `/upload` (CSV) |
| `/teachers` | list | POST, PUT `/:id`, DELETE `/:id` |
| `/schedules` | list (`?day=&teacherId=&courseCode=`) | POST, PUT `/:id`, DELETE `/:id`, POST `/upload` (CSV, `mode: append \| replace`), DELETE `/` (whole routine) |
| `/exams` | list (`?courseCode=`) | POST, PUT `/:id`, DELETE `/:id` |
| `/search?q=` | teacher name → full routine; course code/title → classes + mid/final exams | — |
| `/users` | admin only | POST (new admin), PATCH `/:id` (`isActive`, `password`), DELETE `/:id` |

Also `POST /auth/session` (`{ role, departmentId }` — checked right after
login), `GET /auth/me`, `POST /admin/erase`. Users change their own
password in the app through Supabase Auth.

Uploads are all-or-nothing: every row is checked (course exists, teacher
exists, valid day/time, no room/teacher clash) and nothing is saved if
any row fails. Templates: `samples/routine_template.csv`,
`samples/psychology_syllabus.csv`.
