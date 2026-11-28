// index.js - AttendEase API entry point.
// Works locally (`npm run dev`) and on Vercel (which imports the exported app).
require('dotenv').config({ quiet: true }); // load .env (quiet = no startup banner)

const express = require('express');
const cors = require('cors');

const healthRoutes = require('./routes/health');
const authRoutes = require('./routes/auth');
const studentRoutes = require('./routes/students');
const attendanceRoutes = require('./routes/attendance');
const dashboardRoutes = require('./routes/dashboard');

const app = express();

app.use(cors());
app.use(express.json());

// Simple text response so you can see the server is alive.
app.get('/', (req, res) => {
  res.type('text/plain').send('AttendEase API is running');
});

// API routes (Express 5 passes errors from async handlers to the error handler automatically).
app.use('/api/health', healthRoutes);
app.use('/api/auth', authRoutes);
app.use('/api/students', studentRoutes);
app.use('/api/attendance', attendanceRoutes);
app.use('/api/dashboard', dashboardRoutes);

// 404 for any route that does not exist
app.use((req, res) => {
  res.status(404).json({ message: 'Route not found' });
});

// Central error handler (must have 4 arguments).
// Known errors get a friendly status; everything else is a 500 without leaking details.
app.use((err, req, res, next) => {
  if (err.type === 'entity.parse.failed') {
    return res.status(400).json({ message: 'Request body is not valid JSON' });
  }
  if (err.type === 'entity.too.large') {
    return res.status(400).json({ message: 'Request body is too large' });
  }

  if (err.code === 'ER_DUP_ENTRY') {
    // The MySQL message names the unique key that was violated.
    const text = String(err.message);
    let message = 'Duplicate entry';
    if (text.includes('uq_student_date')) message = 'Attendance already marked for this student on this date';
    else if (text.includes('student_no')) message = 'Student number already exists';
    else if (text.includes('email')) message = 'Email is already registered';
    return res.status(409).json({ message });
  }
  if (err.code === 'ER_NO_REFERENCED_ROW_2' || err.code === 'ER_NO_REFERENCED_ROW') {
    return res.status(404).json({ message: 'Related record not found' });
  }

  // Other client errors raised by express.json() (e.g. unsupported charset)
  if (err.expose && err.status >= 400 && err.status < 500) {
    return res.status(400).json({ message: 'Invalid request body' });
  }

  console.error(err); // real error goes to the server log only
  res.status(500).json({ message: 'Internal server error' });
});

// Start the server only when run directly (node index.js).
// On Vercel the exported app is used instead.
if (require.main === module) {
  const PORT = process.env.PORT || 3000;
  app.listen(PORT, () => {
    console.log(`AttendEase API listening on http://localhost:${PORT}`);
  });
}

module.exports = app;
