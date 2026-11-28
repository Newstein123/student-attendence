// routes/attendance.js - mounted at /api/attendance (all routes need a Bearer token)
//
// GET    /api/attendance?date=&from=&to=&status=&class_name=&student_id=  -> 200 AttendanceRecord[]
// GET    /api/attendance/sheet?date=YYYY-MM-DD&class_name=                -> 200 one row per student
// POST   /api/attendance/bulk  { attendance_date, records: [...] }        -> 200 { message, saved }
// GET    /api/attendance/:id                                              -> 200 AttendanceRecord | 404
// POST   /api/attendance  { student_id, attendance_date, status, remarks? } -> 201 | 400 | 404 | 409
// PUT    /api/attendance/:id  { status, remarks? }                        -> 200 | 400 | 404
// DELETE /api/attendance/:id                                              -> 200 { message, id } | 404
//
// NOTE: /sheet and /bulk are defined BEFORE /:id so they are not treated as ids.
const express = require('express');
const db = require('../db');
const requireAuth = require('../middleware/auth');
const { clean, cleanOptional, parseId, isValidDate, normalizeStatus } = require('../utils/validate');

const router = express.Router();
router.use(requireAuth);

const MAX_BULK_RECORDS = 500;

// The SELECT that produces an AttendanceRecord (attendance + student + teacher).
const RECORD_SELECT =
  'SELECT a.id, a.student_id, s.student_no, s.full_name, s.class_name, ' +
  'a.teacher_id, t.name AS teacher_name, a.attendance_date, a.status, a.remarks, ' +
  'a.created_at, a.updated_at ' +
  'FROM attendance a ' +
  'JOIN students s ON s.id = a.student_id ' +
  'JOIN teachers t ON t.id = a.teacher_id';

async function findRecord(id) {
  const [rows] = await db.query(RECORD_SELECT + ' WHERE a.id = ?', [id]);
  return rows[0] || null;
}

// remarks: optional, '' -> NULL, max 255 chars. Returns { error } or { value }.
function checkRemarks(value) {
  const remarks = cleanOptional(value);
  if (remarks !== null && remarks.length > 255) return { error: 'remarks must be at most 255 characters' };
  return { value: remarks };
}

// ---- GET /api/attendance (all filters optional) ----
router.get('/', async (req, res) => {
  const q = req.query;
  const conditions = [];
  const params = [];

  const date = clean(q.date);
  if (date) {
    if (!isValidDate(date)) return res.status(400).json({ message: 'date must be a valid date (YYYY-MM-DD)' });
    conditions.push('a.attendance_date = ?');
    params.push(date);
  }
  const from = clean(q.from);
  if (from) {
    if (!isValidDate(from)) return res.status(400).json({ message: 'from must be a valid date (YYYY-MM-DD)' });
    conditions.push('a.attendance_date >= ?');
    params.push(from);
  }
  const to = clean(q.to);
  if (to) {
    if (!isValidDate(to)) return res.status(400).json({ message: 'to must be a valid date (YYYY-MM-DD)' });
    conditions.push('a.attendance_date <= ?');
    params.push(to);
  }
  if (clean(q.status)) {
    const status = normalizeStatus(q.status);
    if (!status) return res.status(400).json({ message: 'status must be present, absent or late' });
    conditions.push('a.status = ?');
    params.push(status);
  }
  const className = clean(q.class_name);
  if (className) {
    conditions.push('s.class_name = ?');
    params.push(className);
  }
  if (clean(q.student_id)) {
    const studentId = parseId(q.student_id);
    if (!studentId) return res.status(400).json({ message: 'student_id must be a positive integer' });
    conditions.push('a.student_id = ?');
    params.push(studentId);
  }

  let sql = RECORD_SELECT;
  if (conditions.length > 0) sql += ' WHERE ' + conditions.join(' AND ');
  sql += ' ORDER BY a.attendance_date DESC, s.full_name ASC';

  const [rows] = await db.query(sql, params);
  res.json(rows);
});

// ---- GET /api/attendance/sheet?date=&class_name= ----
// One row per student; attendance columns are null when not marked yet that day.
router.get('/sheet', async (req, res) => {
  const date = clean(req.query.date);
  if (!isValidDate(date)) return res.status(400).json({ message: 'date is required (YYYY-MM-DD)' });
  const className = clean(req.query.class_name);

  let sql =
    'SELECT s.id AS student_id, s.student_no, s.full_name, s.class_name, ' +
    'a.id AS attendance_id, a.status, a.remarks ' +
    'FROM students s ' +
    'LEFT JOIN attendance a ON a.student_id = s.id AND a.attendance_date = ?';
  const params = [date];
  if (className) {
    sql += ' WHERE s.class_name = ?';
    params.push(className);
  }
  sql += ' ORDER BY s.full_name';

  const [rows] = await db.query(sql, params);
  res.json(rows);
});

// ---- POST /api/attendance/bulk ----
// Saves a whole class at once. Existing rows (same student + date) are updated.
router.post('/bulk', async (req, res) => {
  const body = req.body || {};
  const date = clean(body.attendance_date);
  if (!isValidDate(date)) return res.status(400).json({ message: 'attendance_date is required (YYYY-MM-DD)' });

  const records = body.records;
  if (!Array.isArray(records) || records.length === 0) {
    return res.status(400).json({ message: 'records must be a non-empty array' });
  }
  if (records.length > MAX_BULK_RECORDS) {
    return res.status(400).json({ message: `records can contain at most ${MAX_BULK_RECORDS} items` });
  }

  // 1) Validate every record before touching the database.
  const rows = [];
  const seen = new Set();
  for (let i = 0; i < records.length; i++) {
    const r = records[i] || {};
    const studentId = parseId(r.student_id);
    if (!studentId) return res.status(400).json({ message: `records[${i}].student_id must be a positive integer` });
    if (seen.has(studentId)) return res.status(400).json({ message: `records[${i}].student_id ${studentId} is duplicated` });
    seen.add(studentId);

    const status = normalizeStatus(r.status);
    if (!status) return res.status(400).json({ message: `records[${i}].status must be present, absent or late` });

    const remarks = checkRemarks(r.remarks);
    if (remarks.error) return res.status(400).json({ message: `records[${i}].${remarks.error}` });

    rows.push([studentId, req.teacher.id, date, status, remarks.value]);
  }

  // 2) Check that all students exist (one query).
  const ids = [...seen];
  const [found] = await db.query('SELECT id FROM students WHERE id IN (?)', [ids]);
  if (found.length !== ids.length) {
    const existing = new Set(found.map((s) => s.id));
    const missing = ids.filter((id) => !existing.has(id));
    return res.status(404).json({ message: `Student not found: ${missing.join(', ')}` });
  }

  // 3) Upsert everything inside one transaction.
  const conn = await db.getConnection();
  try {
    await conn.beginTransaction();
    // "VALUES ?" with an array of arrays becomes (..), (..), (..) - still fully parameterized.
    await conn.query(
      'INSERT INTO attendance (student_id, teacher_id, attendance_date, status, remarks) VALUES ? ' +
        'ON DUPLICATE KEY UPDATE status = VALUES(status), remarks = VALUES(remarks), teacher_id = VALUES(teacher_id)',
      [rows]
    );
    await conn.commit();
  } catch (err) {
    await conn.rollback().catch(() => {}); // undo everything; ignore a failing rollback
    throw err; // central error handler
  } finally {
    conn.release();
  }

  res.json({ message: 'Attendance saved', saved: rows.length });
});

// ---- GET /api/attendance/:id ----
router.get('/:id', async (req, res) => {
  const id = parseId(req.params.id);
  if (!id) return res.status(400).json({ message: 'Invalid attendance id' });

  const record = await findRecord(id);
  if (!record) return res.status(404).json({ message: 'Attendance record not found' });
  res.json(record);
});

// ---- POST /api/attendance ----
router.post('/', async (req, res) => {
  const body = req.body || {};
  const studentId = parseId(body.student_id);
  if (!studentId) return res.status(400).json({ message: 'student_id must be a positive integer' });

  const date = clean(body.attendance_date);
  if (!isValidDate(date)) return res.status(400).json({ message: 'attendance_date is required (YYYY-MM-DD)' });

  const status = normalizeStatus(body.status);
  if (!status) return res.status(400).json({ message: 'status must be present, absent or late' });

  const remarks = checkRemarks(body.remarks);
  if (remarks.error) return res.status(400).json({ message: remarks.error });

  const [students] = await db.query('SELECT id FROM students WHERE id = ?', [studentId]);
  if (students.length === 0) return res.status(404).json({ message: 'Student not found' });

  // Same student + same date already marked -> ER_DUP_ENTRY -> 409 (central error handler)
  const [result] = await db.query(
    'INSERT INTO attendance (student_id, teacher_id, attendance_date, status, remarks) VALUES (?, ?, ?, ?, ?)',
    [studentId, req.teacher.id, date, status, remarks.value]
  );
  res.status(201).json(await findRecord(result.insertId));
});

// ---- PUT /api/attendance/:id ----
// If "remarks" is left out of the body the old remarks are kept; send null or "" to clear them.
router.put('/:id', async (req, res) => {
  const id = parseId(req.params.id);
  if (!id) return res.status(400).json({ message: 'Invalid attendance id' });

  const body = req.body || {};
  const status = normalizeStatus(body.status);
  if (!status) return res.status(400).json({ message: 'status must be present, absent or late' });

  const existing = await findRecord(id);
  if (!existing) return res.status(404).json({ message: 'Attendance record not found' });

  let remarksValue = existing.remarks;
  if (Object.prototype.hasOwnProperty.call(body, 'remarks')) {
    const remarks = checkRemarks(body.remarks);
    if (remarks.error) return res.status(400).json({ message: remarks.error });
    remarksValue = remarks.value;
  }

  await db.query(
    'UPDATE attendance SET status = ?, remarks = ?, teacher_id = ? WHERE id = ?',
    [status, remarksValue, req.teacher.id, id]
  );
  res.json(await findRecord(id));
});

// ---- DELETE /api/attendance/:id ----
router.delete('/:id', async (req, res) => {
  const id = parseId(req.params.id);
  if (!id) return res.status(400).json({ message: 'Invalid attendance id' });

  const [result] = await db.query('DELETE FROM attendance WHERE id = ?', [id]);
  if (result.affectedRows === 0) return res.status(404).json({ message: 'Attendance record not found' });
  res.json({ message: 'Attendance deleted', id });
});

module.exports = router;
