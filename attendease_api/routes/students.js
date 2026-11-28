// routes/students.js - mounted at /api/students (all routes need a Bearer token)
//
// GET    /api/students?search=&class_name=      -> 200 Student[] (ordered by class_name, full_name)
// GET    /api/students/classes                  -> 200 string[] distinct class names
// GET    /api/students/:id                      -> 200 Student | 400 | 404
// POST   /api/students                          -> 201 Student | 400 | 409
// PUT    /api/students/:id                      -> 200 Student | 400 | 404 | 409
// DELETE /api/students/:id                      -> 200 { message, id } | 404 (attendance cascades)
// GET    /api/students/:id/attendance?from=&to= -> 200 { student, summary, records }
//
// NOTE: /classes is defined BEFORE /:id, otherwise Express would treat "classes" as an id.
const express = require('express');
const db = require('../db');
const requireAuth = require('../middleware/auth');
const { clean, cleanOptional, parseId, isValidDate } = require('../utils/validate');

const router = express.Router();
router.use(requireAuth);

// Validates the body for POST and PUT. Returns { error } or { student }.
function validateStudentBody(body) {
  body = body || {};
  const student = {
    student_no: clean(body.student_no),
    full_name: clean(body.full_name),
    email: cleanOptional(body.email),
    class_name: clean(body.class_name),
  };

  if (!student.student_no || !student.full_name || !student.class_name) {
    return { error: 'student_no, full_name and class_name are required' };
  }
  if (student.student_no.length > 20) return { error: 'student_no must be at most 20 characters' };
  if (student.full_name.length > 100) return { error: 'full_name must be at most 100 characters' };
  if (student.class_name.length > 50) return { error: 'class_name must be at most 50 characters' };
  if (student.email !== null && (!student.email.includes('@') || student.email.length > 150)) {
    return { error: 'email must be a valid email address (max 150 characters)' };
  }
  return { student };
}

async function findStudent(id) {
  const [rows] = await db.query('SELECT * FROM students WHERE id = ?', [id]);
  return rows[0] || null;
}

// Rounds to 1 decimal place; 0 when there is nothing to divide by.
function rate(part, total) {
  return total === 0 ? 0 : Math.round((part / total) * 1000) / 10;
}

// ---- GET /api/students?search=&class_name= ----
router.get('/', async (req, res) => {
  const search = clean(req.query.search);
  const className = clean(req.query.class_name);

  // Build the WHERE clause from fixed pieces; user values only go into params.
  const conditions = [];
  const params = [];
  if (search) {
    // LOWER() on both sides = case-insensitive search on every collation
    // (TiDB's default utf8mb4_bin collation would otherwise make LIKE case-sensitive).
    conditions.push('(LOWER(full_name) LIKE ? OR LOWER(student_no) LIKE ?)');
    const like = '%' + search.toLowerCase().replace(/[\\%_]/g, '\\$&') + '%'; // escape LIKE wildcards
    params.push(like, like);
  }
  if (className) {
    conditions.push('class_name = ?');
    params.push(className);
  }

  let sql = 'SELECT * FROM students';
  if (conditions.length > 0) sql += ' WHERE ' + conditions.join(' AND ');
  sql += ' ORDER BY class_name, full_name';

  const [rows] = await db.query(sql, params);
  res.json(rows);
});

// ---- GET /api/students/classes ----
router.get('/classes', async (req, res) => {
  const [rows] = await db.query('SELECT DISTINCT class_name FROM students ORDER BY class_name');
  res.json(rows.map((row) => row.class_name));
});

// ---- GET /api/students/:id ----
router.get('/:id', async (req, res) => {
  const id = parseId(req.params.id);
  if (!id) return res.status(400).json({ message: 'Invalid student id' });

  const student = await findStudent(id);
  if (!student) return res.status(404).json({ message: 'Student not found' });
  res.json(student);
});

// ---- POST /api/students ----
router.post('/', async (req, res) => {
  const { error, student } = validateStudentBody(req.body);
  if (error) return res.status(400).json({ message: error });

  // Duplicate student_no -> ER_DUP_ENTRY -> 409 (central error handler)
  const [result] = await db.query(
    'INSERT INTO students (student_no, full_name, email, class_name) VALUES (?, ?, ?, ?)',
    [student.student_no, student.full_name, student.email, student.class_name]
  );
  res.status(201).json(await findStudent(result.insertId));
});

// ---- PUT /api/students/:id ----
router.put('/:id', async (req, res) => {
  const id = parseId(req.params.id);
  if (!id) return res.status(400).json({ message: 'Invalid student id' });

  const { error, student } = validateStudentBody(req.body);
  if (error) return res.status(400).json({ message: error });

  // Check existence first, so an update that changes nothing still returns 200.
  if (!(await findStudent(id))) return res.status(404).json({ message: 'Student not found' });

  await db.query(
    'UPDATE students SET student_no = ?, full_name = ?, email = ?, class_name = ? WHERE id = ?',
    [student.student_no, student.full_name, student.email, student.class_name, id]
  );
  res.json(await findStudent(id));
});

// ---- DELETE /api/students/:id ----
router.delete('/:id', async (req, res) => {
  const id = parseId(req.params.id);
  if (!id) return res.status(400).json({ message: 'Invalid student id' });

  // ON DELETE CASCADE should remove this student's attendance rows, but we also delete them
  // explicitly (in one transaction) so it works even where foreign keys are not enforced
  // (e.g. older TiDB versions). Otherwise orphan rows would still be counted on the dashboard.
  const conn = await db.getConnection();
  let deleted = 0;
  try {
    await conn.beginTransaction();
    await conn.query('DELETE FROM attendance WHERE student_id = ?', [id]);
    const [result] = await conn.query('DELETE FROM students WHERE id = ?', [id]);
    deleted = result.affectedRows;
    await conn.commit();
  } catch (err) {
    await conn.rollback().catch(() => {});
    throw err;
  } finally {
    conn.release();
  }

  if (deleted === 0) return res.status(404).json({ message: 'Student not found' });
  res.json({ message: 'Student deleted', id });
});

// ---- GET /api/students/:id/attendance?from=&to= ----
router.get('/:id/attendance', async (req, res) => {
  const id = parseId(req.params.id);
  if (!id) return res.status(400).json({ message: 'Invalid student id' });

  const from = clean(req.query.from);
  const to = clean(req.query.to);
  if (from && !isValidDate(from)) return res.status(400).json({ message: 'from must be a valid date (YYYY-MM-DD)' });
  if (to && !isValidDate(to)) return res.status(400).json({ message: 'to must be a valid date (YYYY-MM-DD)' });

  const student = await findStudent(id);
  if (!student) return res.status(404).json({ message: 'Student not found' });

  let sql = 'SELECT id, attendance_date, status, remarks FROM attendance WHERE student_id = ?';
  const params = [id];
  if (from) {
    sql += ' AND attendance_date >= ?';
    params.push(from);
  }
  if (to) {
    sql += ' AND attendance_date <= ?';
    params.push(to);
  }
  sql += ' ORDER BY attendance_date DESC';

  const [records] = await db.query(sql, params);

  const summary = { present: 0, absent: 0, late: 0, total: records.length, attendance_rate: 0 };
  for (const record of records) summary[record.status] += 1;
  summary.attendance_rate = rate(summary.present + summary.late, summary.total);

  res.json({ student, summary, records });
});

module.exports = router;
