// routes/dashboard.js - mounted at /api/dashboard (all routes need a Bearer token)
//
// GET /api/dashboard/stats?date=YYYY-MM-DD          (default: today in APP_TIMEZONE)
//   -> { date, total_students, total_classes, present, absent, late, unmarked, attendance_rate }
// GET /api/dashboard/trend?days=7&end_date=YYYY-MM-DD (days 1-31, default 7; end_date default today)
//   -> [ { date, present, absent, late } ]  oldest first, missing days filled with zeros
const express = require('express');
const db = require('../db');
const requireAuth = require('../middleware/auth');
const { clean, isValidDate, todayInTz, addDays } = require('../utils/validate');

const router = express.Router();
router.use(requireAuth);

// ---- GET /api/dashboard/stats ----
router.get('/stats', async (req, res) => {
  const date = clean(req.query.date) || todayInTz();
  if (!isValidDate(date)) return res.status(400).json({ message: 'date must be a valid date (YYYY-MM-DD)' });

  const [totals] = await db.query(
    'SELECT COUNT(*) AS total_students, COUNT(DISTINCT class_name) AS total_classes FROM students'
  );
  const [counts] = await db.query(
    'SELECT status, COUNT(*) AS count FROM attendance WHERE attendance_date = ? GROUP BY status',
    [date]
  );

  // mysql2 may return COUNT/SUM as strings, so always convert with Number().
  const stats = {
    date,
    total_students: Number(totals[0].total_students),
    total_classes: Number(totals[0].total_classes),
    present: 0,
    absent: 0,
    late: 0,
    unmarked: 0,
    attendance_rate: 0,
  };
  for (const row of counts) stats[row.status] = Number(row.count);

  const marked = stats.present + stats.absent + stats.late;
  stats.unmarked = Math.max(stats.total_students - marked, 0);
  stats.attendance_rate = marked === 0 ? 0 : Math.round(((stats.present + stats.late) / marked) * 1000) / 10;

  res.json(stats);
});

// ---- GET /api/dashboard/trend ----
router.get('/trend', async (req, res) => {
  let days = 7;
  if (clean(req.query.days)) {
    days = Number(req.query.days);
    if (!Number.isInteger(days) || days < 1 || days > 31) {
      return res.status(400).json({ message: 'days must be an integer between 1 and 31' });
    }
  }
  const endDate = clean(req.query.end_date) || todayInTz();
  if (!isValidDate(endDate)) return res.status(400).json({ message: 'end_date must be a valid date (YYYY-MM-DD)' });

  const startDate = addDays(endDate, -(days - 1));

  // Build the list of dates (oldest first) with zero counts.
  const trend = [];
  const byDate = {};
  for (let i = 0; i < days; i++) {
    const entry = { date: addDays(startDate, i), present: 0, absent: 0, late: 0 };
    trend.push(entry);
    byDate[entry.date] = entry;
  }

  const [rows] = await db.query(
    'SELECT attendance_date, status, COUNT(*) AS count FROM attendance ' +
      'WHERE attendance_date BETWEEN ? AND ? GROUP BY attendance_date, status',
    [startDate, endDate]
  );
  for (const row of rows) {
    const entry = byDate[row.attendance_date]; // dateStrings: true -> 'YYYY-MM-DD'
    if (entry) entry[row.status] = Number(row.count);
  }

  res.json(trend);
});

module.exports = router;
