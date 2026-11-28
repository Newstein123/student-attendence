# AttendEase – API Contract (source of truth)

Backend: `attendease_api/` (Express + mysql2 + dotenv + cors only). Frontend: `attendease_app/` (Flutter, `http` only).

- Base URL: `https://<project>.vercel.app/api` (prod), `http://localhost:3000/api` (local).
- `GET /` (no prefix) returns plain text `AttendEase API is running`.
- All bodies are JSON (`Content-Type: application/json`).
- **Success responses return the data directly** (an object or an array) — no wrapper.
- **Error responses** always look like `{ "message": "Human readable reason" }`.
- Protected routes need header `Authorization: Bearer <token>`. Everything except `/api/health`, `/api/auth/register`, `/api/auth/login` is protected.
- Dates are always strings `YYYY-MM-DD`. Timestamps are strings `YYYY-MM-DD HH:MM:SS`.
- `status` is one of `present`, `absent`, `late` (lowercase).

## Status codes
| Code | When |
|---|---|
| 200 | OK (read, update, delete, bulk save, login) |
| 201 | Created (register, create student, create attendance) |
| 400 | Validation error (missing field, bad date, bad status, bad id) |
| 401 | Missing/invalid/expired token, or wrong email/password on login |
| 404 | Resource or route not found |
| 409 | Duplicate (email taken, student_no taken, attendance already marked for that student+date) |
| 500 | Unexpected server error |
| 503 | `/api/health` cannot reach the database |

## Database schema

```sql
CREATE TABLE teachers (
  id            INT AUTO_INCREMENT PRIMARY KEY,
  name          VARCHAR(100) NOT NULL,
  email         VARCHAR(150) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,
  created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE students (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  student_no  VARCHAR(20)  NOT NULL UNIQUE,
  full_name   VARCHAR(100) NOT NULL,
  email       VARCHAR(150) NULL,
  class_name  VARCHAR(50)  NOT NULL,
  created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

CREATE TABLE attendance (
  id              INT AUTO_INCREMENT PRIMARY KEY,
  student_id      INT  NOT NULL,
  teacher_id      INT  NOT NULL,
  attendance_date DATE NOT NULL,
  status          ENUM('present','absent','late') NOT NULL,
  remarks         VARCHAR(255) NULL,
  created_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_student_date (student_id, attendance_date),
  INDEX idx_date (attendance_date),
  FOREIGN KEY (student_id) REFERENCES students(id) ON DELETE CASCADE,
  FOREIGN KEY (teacher_id) REFERENCES teachers(id)
);
```

## Object shapes

**Teacher**: `{ "id": 1, "name": "Aye Aye", "email": "teacher@attendease.com", "created_at": "2026-11-28 10:00:00" }` (never includes password_hash)

**Student**: `{ "id": 1, "student_no": "CSC2024001", "full_name": "Min Thant", "email": "min@uni.ac.th" | null, "class_name": "CSC452-A", "created_at": "...", "updated_at": "..." }`

**AttendanceRecord**:
```json
{ "id": 10, "student_id": 1, "student_no": "CSC2024001", "full_name": "Min Thant", "class_name": "CSC452-A",
  "teacher_id": 1, "teacher_name": "Aye Aye", "attendance_date": "2026-11-28",
  "status": "present", "remarks": null, "created_at": "...", "updated_at": "..." }
```

## Endpoints

### Health
- `GET /api/health` → 200 `{ "status": "ok", "database": "connected" }` | 503 `{ "message": "Database unavailable" }`

### Auth
- `POST /api/auth/register` body `{ name, email, password }` (password ≥ 6 chars, email contains `@`) → 201 Teacher | 400 | 409
- `POST /api/auth/login` body `{ email, password }` → 200 `{ "token": "...", "teacher": Teacher }` | 400 | 401
- `GET /api/auth/me` → 200 Teacher | 401

### Students
- `GET /api/students?search=&class_name=` → 200 `Student[]` ordered by class_name, full_name. `search` matches full_name OR student_no (LIKE `%x%`).
- `GET /api/students/classes` → 200 `string[]` distinct class names, sorted.
- `GET /api/students/:id` → 200 Student | 400 | 404
- `POST /api/students` body `{ student_no, full_name, email?, class_name }` → 201 Student | 400 | 409
- `PUT /api/students/:id` body `{ student_no, full_name, email?, class_name }` → 200 Student | 400 | 404 | 409
- `DELETE /api/students/:id` → 200 `{ "message": "Student deleted", "id": 1 }` | 404 (attendance cascades)
- `GET /api/students/:id/attendance?from=&to=` → 200
  ```json
  { "student": Student,
    "summary": { "present": 10, "absent": 2, "late": 1, "total": 13, "attendance_rate": 84.6 },
    "records": [ { "id": 10, "attendance_date": "2026-11-28", "status": "present", "remarks": null } ] }
  ```
  records ordered by attendance_date DESC. `attendance_rate` = (present + late) / total * 100, 1 decimal, 0 when total = 0.

### Attendance
- `GET /api/attendance?date=&from=&to=&status=&class_name=&student_id=` → 200 `AttendanceRecord[]` ordered by attendance_date DESC, full_name ASC. All filters optional.
- `GET /api/attendance/sheet?date=YYYY-MM-DD&class_name=` (date required, class optional) → 200 one row per student (LEFT JOIN on that date), ordered by full_name:
  ```json
  [ { "student_id": 1, "student_no": "CSC2024001", "full_name": "Min Thant", "class_name": "CSC452-A",
      "attendance_id": 10 | null, "status": "present" | null, "remarks": null } ]
  ```
- `GET /api/attendance/:id` → 200 AttendanceRecord | 404
- `POST /api/attendance` body `{ student_id, attendance_date, status, remarks? }` → 201 AttendanceRecord | 400 | 404 (student) | 409 (already marked)
- `POST /api/attendance/bulk` body `{ attendance_date, records: [ { student_id, status, remarks? } ] }` → 200 `{ "message": "Attendance saved", "saved": 25 }` | 400 | 404 (any unknown student_id). Upsert (`INSERT ... ON DUPLICATE KEY UPDATE`) inside one transaction. teacher_id = logged-in teacher.
- `PUT /api/attendance/:id` body `{ status, remarks? }` → 200 AttendanceRecord | 400 | 404
- `DELETE /api/attendance/:id` → 200 `{ "message": "Attendance deleted", "id": 10 }` | 404

### Dashboard
- `GET /api/dashboard/stats?date=YYYY-MM-DD` (default: today in APP_TIMEZONE, default `Asia/Bangkok`) → 200
  ```json
  { "date": "2026-11-28", "total_students": 30, "total_classes": 2, "present": 20, "absent": 4, "late": 3, "unmarked": 3, "attendance_rate": 85.2 }
  ```
  `attendance_rate` = (present + late) / (present + absent + late) * 100, 1 decimal, 0 when nothing marked.
- `GET /api/dashboard/trend?days=7&end_date=YYYY-MM-DD` (days 1–31, default 7; end_date default today) → 200 one entry per day, oldest first, days with no records filled with zeros:
  ```json
  [ { "date": "2026-11-22", "present": 18, "absent": 5, "late": 2 } ]
  ```
