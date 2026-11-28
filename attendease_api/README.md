# AttendEase API

Backend for **AttendEase – Student Attendance Management System** (CSC452 final project).

Node.js + Express + MySQL (TiDB Cloud). Only 4 npm packages: `express`, `mysql2`, `dotenv`, `cors`.
Passwords and login tokens use Node's built-in `crypto` module (no bcrypt / jsonwebtoken).

The full API contract is in [`../docs/API_SPEC.md`](../docs/API_SPEC.md).

## Project structure

```
attendease_api/
  index.js                 # creates the Express app, mounts routes, error handlers, exports app
  db.js                    # mysql2 connection pool (reads DATABASE_URL)
  routes/health.js         # GET /api/health
  routes/auth.js           # /api/auth  (register, login, me)
  routes/students.js       # /api/students
  routes/attendance.js     # /api/attendance
  routes/dashboard.js      # /api/dashboard
  middleware/auth.js       # requireAuth: checks "Authorization: Bearer <token>"
  utils/security.js        # hashPassword / verifyPassword (scrypt), signToken / verifyToken (HS256)
  utils/validate.js        # small validation helpers (dates, ids, status, today)
  database/schema.sql      # tables
  database/seed.sql        # demo data
  thunder-collection.json  # Thunder Client collection (import it in VS Code)
  vercel.json              # Vercel deployment config
  .env.example             # template for your .env
```

## Setup (local)

1. **Create the database** – open your TiDB Cloud connection in DBeaver and run:
   ```sql
   CREATE DATABASE IF NOT EXISTS attendease;
   USE attendease;
   ```
2. **Create the tables** – open `database/schema.sql` and execute it as a script (Alt+X).
   (Warning: it drops the existing AttendEase tables first.)
3. **Insert demo data** – execute `database/seed.sql` the same way.
4. **Configure environment** – copy `.env.example` to `.env`:
   ```bash
   cp .env.example .env
   ```
   - `DATABASE_URL`: in TiDB Cloud click **Connect**, choose **Node.js (mysql2)** and paste the
     connection string. Make sure the database name in the URL is `attendease` and that it ends with
     `?ssl={"rejectUnauthorized":true}` (mysql2 reads this and uses TLS).
   - `TOKEN_SECRET`: generate a random secret:
     ```bash
     node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
     ```
   - `PORT=3000`, `APP_TIMEZONE=Asia/Bangkok` (optional).
5. **Install packages**
   ```bash
   npm install
   ```
6. **Run the server** (restarts automatically when you save a file):
   ```bash
   npm run dev
   ```
   Open http://localhost:3000 → `AttendEase API is running`
   and http://localhost:3000/api/health → `{"status":"ok","database":"connected"}`.

### Demo login (from seed.sql)

| Email | Password |
|---|---|
| `teacher@attendease.com` | `password123` |

## Testing with Thunder Client

1. In VS Code open Thunder Client → **Collections** → menu → **Import** → choose `thunder-collection.json`.
2. Create an **Environment** (e.g. "AttendEase Local") with:
   - `baseUrl` = `http://localhost:3000` (no `/api` – the requests already include it)
   - `token` = *(leave empty)*
3. Run **Auth → Login demo teacher**. Its test copies `json.token` into the `{{token}}` variable
   automatically. (If not, copy the `token` from the response into the environment by hand.)
4. All other requests send `Authorization: Bearer {{token}}`.

## Endpoints

All responses are JSON. Errors always look like `{ "message": "..." }`.
🔒 = needs `Authorization: Bearer <token>`.

| Method | URL | Body | Success | Errors |
|---|---|---|---|---|
| GET | `/` | – | 200 text `AttendEase API is running` | |
| GET | `/api/health` | – | 200 `{status, database}` | 503 |
| POST | `/api/auth/register` | `{name, email, password}` | 201 Teacher | 400, 409 |
| POST | `/api/auth/login` | `{email, password}` | 200 `{token, teacher}` | 400, 401 |
| GET | `/api/auth/me` 🔒 | – | 200 Teacher | 401 |
| GET | `/api/students?search=&class_name=` 🔒 | – | 200 Student[] | 401 |
| GET | `/api/students/classes` 🔒 | – | 200 string[] | 401 |
| GET | `/api/students/:id` 🔒 | – | 200 Student | 400, 404 |
| POST | `/api/students` 🔒 | `{student_no, full_name, email?, class_name}` | 201 Student | 400, 409 |
| PUT | `/api/students/:id` 🔒 | `{student_no, full_name, email?, class_name}` | 200 Student | 400, 404, 409 |
| DELETE | `/api/students/:id` 🔒 | – | 200 `{message, id}` | 400, 404 |
| GET | `/api/students/:id/attendance?from=&to=` 🔒 | – | 200 `{student, summary, records}` | 400, 404 |
| GET | `/api/attendance?date=&from=&to=&status=&class_name=&student_id=` 🔒 | – | 200 AttendanceRecord[] | 400 |
| GET | `/api/attendance/sheet?date=&class_name=` 🔒 | – | 200 sheet rows | 400 |
| POST | `/api/attendance/bulk` 🔒 | `{attendance_date, records:[{student_id, status, remarks?}]}` | 200 `{message, saved}` | 400, 404 |
| GET | `/api/attendance/:id` 🔒 | – | 200 AttendanceRecord | 400, 404 |
| POST | `/api/attendance` 🔒 | `{student_id, attendance_date, status, remarks?}` | 201 AttendanceRecord | 400, 404, 409 |
| PUT | `/api/attendance/:id` 🔒 | `{status, remarks?}` | 200 AttendanceRecord | 400, 404 |
| DELETE | `/api/attendance/:id` 🔒 | – | 200 `{message, id}` | 400, 404 |
| GET | `/api/dashboard/stats?date=` 🔒 | – | 200 stats object | 400 |
| GET | `/api/dashboard/trend?days=&end_date=` 🔒 | – | 200 `[{date, present, absent, late}]` | 400 |

Notes:
- Dates are `YYYY-MM-DD` and must be real dates (`2026-02-30` → 400). `status` is `present`, `absent` or `late` (any case is accepted and stored lowercase).
- Bulk save is an upsert inside one transaction: existing rows for the same student + date are updated. Max 500 records; the same `student_id` twice in one request → 400.
- `PUT /api/attendance/:id`: if `remarks` is left out the old remarks are kept; send `null` or `""` to clear them. The record's `teacher_id` becomes the teacher who made the change (same as bulk save).
- Dashboard "today" uses `APP_TIMEZONE` (default `Asia/Bangkok`).
- Student `search` is case-insensitive (`min` finds "Min Thant") on both MySQL and TiDB (TiDB's default collation is case-sensitive, so the query uses `LOWER()`).
- Deleting a student also deletes their attendance rows (foreign key `ON DELETE CASCADE`, plus an explicit delete so it also works where foreign keys are not enforced).

### Thunder Client requests (fallback list)

The ids in the requests (students 1, 7-10, 13; attendance record 1) assume a freshly seeded database.
TiDB does not always hand out consecutive AUTO_INCREMENT ids, so if a request returns 404, check the
real ids with **List students** / **List attendance** first.

If importing the collection does not work, create these requests by hand
(`{{baseUrl}}` = `http://localhost:3000`):

| # | Name | Method | URL | Body | Expect |
|---|---|---|---|---|---|
| 1 | Root | GET | `{{baseUrl}}/` | – | 200 |
| 2 | Health | GET | `{{baseUrl}}/api/health` | – | 200 (503 if DB down) |
| 3 | Register | POST | `{{baseUrl}}/api/auth/register` | `{"name":"New Teacher","email":"new.teacher@attendease.com","password":"secret123"}` | 201 |
| 4 | Register duplicate | POST | `{{baseUrl}}/api/auth/register` | `{"name":"Aye Aye","email":"teacher@attendease.com","password":"password123"}` | 409 |
| 5 | Register short password | POST | `{{baseUrl}}/api/auth/register` | `{"name":"X","email":"x@attendease.com","password":"123"}` | 400 |
| 6 | Login | POST | `{{baseUrl}}/api/auth/login` | `{"email":"teacher@attendease.com","password":"password123"}` | 200 (copy token) |
| 7 | Login wrong password | POST | `{{baseUrl}}/api/auth/login` | `{"email":"teacher@attendease.com","password":"wrongpass"}` | 401 |
| 8 | Login malformed JSON | POST | `{{baseUrl}}/api/auth/login` | `{ "email": ` | 400 |
| 9 | Me | GET | `{{baseUrl}}/api/auth/me` | – | 200 |
| 10 | Me without token | GET | `{{baseUrl}}/api/auth/me` (no auth header) | – | 401 |
| 11 | List students | GET | `{{baseUrl}}/api/students` | – | 200 |
| 12 | Search students | GET | `{{baseUrl}}/api/students?search=min&class_name=CSC452-A` | – | 200 |
| 13 | Classes | GET | `{{baseUrl}}/api/students/classes` | – | 200 |
| 14 | Get student | GET | `{{baseUrl}}/api/students/1` | – | 200 |
| 15 | Get student bad id | GET | `{{baseUrl}}/api/students/abc` | – | 400 |
| 16 | Get student not found | GET | `{{baseUrl}}/api/students/99999` | – | 404 |
| 17 | Create student | POST | `{{baseUrl}}/api/students` | `{"student_no":"CSC2024099","full_name":"Test Student","email":"test.student@uni.ac.th","class_name":"CSC452-A"}` | 201 |
| 18 | Create duplicate student_no | POST | `{{baseUrl}}/api/students` | `{"student_no":"CSC2024001","full_name":"Duplicate","email":"","class_name":"CSC452-A"}` | 409 |
| 19 | Create student missing fields | POST | `{{baseUrl}}/api/students` | `{"full_name":"No Number"}` | 400 |
| 20 | Update student | PUT | `{{baseUrl}}/api/students/1` | `{"student_no":"CSC2024001","full_name":"Min Thant","email":"min.thant@uni.ac.th","class_name":"CSC452-A"}` | 200 |
| 21 | Student history | GET | `{{baseUrl}}/api/students/1/attendance?from=2026-11-01&to=2026-11-30` | – | 200 |
| 22 | Delete student | DELETE | `{{baseUrl}}/api/students/13` (id of the student from #17) | – | 200 |
| 23 | List attendance | GET | `{{baseUrl}}/api/attendance` | – | 200 |
| 24 | Filter attendance | GET | `{{baseUrl}}/api/attendance?from=2026-11-20&to=2026-11-28&status=late&class_name=CSC452-B` | – | 200 |
| 25 | Bad date | GET | `{{baseUrl}}/api/attendance?date=2026-02-30` | – | 400 |
| 26 | Sheet | GET | `{{baseUrl}}/api/attendance/sheet?date=2026-11-28&class_name=CSC452-B` | – | 200 |
| 27 | Sheet missing date | GET | `{{baseUrl}}/api/attendance/sheet` | – | 400 |
| 28 | Bulk save | POST | `{{baseUrl}}/api/attendance/bulk` | `{"attendance_date":"2026-11-28","records":[{"student_id":7,"status":"present"},{"student_id":8,"status":"late","remarks":"Bus delay"},{"student_id":9,"status":"absent","remarks":""}]}` | 200 |
| 29 | Bulk unknown student | POST | `{{baseUrl}}/api/attendance/bulk` | `{"attendance_date":"2026-11-28","records":[{"student_id":99999,"status":"present"}]}` | 404 |
| 30 | Bulk empty | POST | `{{baseUrl}}/api/attendance/bulk` | `{"attendance_date":"2026-11-28","records":[]}` | 400 |
| 31 | Create attendance | POST | `{{baseUrl}}/api/attendance` | `{"student_id":10,"attendance_date":"2026-11-29","status":"present","remarks":"Make-up class"}` | 201 |
| 32 | Duplicate attendance | POST | `{{baseUrl}}/api/attendance` | `{"student_id":1,"attendance_date":"2026-11-20","status":"present"}` | 409 |
| 33 | Bad status | POST | `{{baseUrl}}/api/attendance` | `{"student_id":1,"attendance_date":"2026-11-29","status":"sleeping"}` | 400 |
| 34 | Get attendance | GET | `{{baseUrl}}/api/attendance/1` | – | 200 |
| 35 | Attendance not found | GET | `{{baseUrl}}/api/attendance/99999` | – | 404 |
| 36 | Update attendance | PUT | `{{baseUrl}}/api/attendance/1` | `{"status":"late","remarks":"Updated from Thunder Client"}` | 200 |
| 37 | Delete attendance | DELETE | `{{baseUrl}}/api/attendance/<id>` | – | 200 (404 for unknown id) |
| 38 | Stats today | GET | `{{baseUrl}}/api/dashboard/stats` | – | 200 |
| 39 | Stats for date | GET | `{{baseUrl}}/api/dashboard/stats?date=2026-11-27` | – | 200 |
| 40 | Trend 7 days | GET | `{{baseUrl}}/api/dashboard/trend` | – | 200 |
| 41 | Trend 10 days | GET | `{{baseUrl}}/api/dashboard/trend?days=10&end_date=2026-11-28` | – | 200 |
| 42 | Trend out of range | GET | `{{baseUrl}}/api/dashboard/trend?days=40` | – | 400 |
| 43 | Unknown route | GET | `{{baseUrl}}/api/nope` | – | 404 |
| 44 | Garbage token | GET | `{{baseUrl}}/api/students` with `Authorization: Bearer not-a-real-token` | – | 401 |

All requests except 1–8, 10 and 43 need the header `Authorization: Bearer {{token}}`.

## Deploy

1. **Push to GitHub.** Before committing, check that `.env` is NOT listed:
   ```bash
   git status        # .env must not appear (it is in .gitignore)
   ```
2. **Vercel** → *Add New Project* → import the GitHub repo.
   - **Root Directory**: `attendease_api`
   - **Environment Variables**: `DATABASE_URL`, `TOKEN_SECRET` (and optionally `APP_TIMEZONE`)
3. Deploy, then open `https://<project>.vercel.app/api/health`.
   The Flutter app uses `https://<project>.vercel.app/api` as its base URL.

`vercel.json` routes every request to `index.js`, which exports the Express app (`module.exports = app`).
Locally the same file calls `app.listen(...)` (only when run directly with `node index.js`).

## Security notes (for the presentation)

- **Passwords** are never stored. `scrypt` (slow, salted hash) with a random 16-byte salt per user,
  stored as `scrypt$<salt>$<hash>`. Login compares with `crypto.timingSafeEqual`.
- **Tokens** are standard JWTs (HS256) built with `crypto.createHmac`: `header.payload.signature`.
  The payload has `id, email, name, iat, exp` and expires after 7 days. Changing any character
  breaks the signature → 401.
- **SQL injection**: every query uses `?` placeholders; user input is never put into the SQL text.
- Login returns the same message for a wrong email or a wrong password.
- Unexpected errors return `{"message":"Internal server error"}`; the details are only logged on the server.
